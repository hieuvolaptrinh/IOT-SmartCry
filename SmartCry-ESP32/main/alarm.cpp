#include "alarm.h"

#include <algorithm>
#include <cstring>

#include "esp_log.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"

namespace {

constexpr size_t kChunkSamples = 512;  // 32 ms, matches audio.cpp kTransferSamples
constexpr size_t kToneRampSamples = ALARM_SAMPLE_RATE_HZ * 5 / 1000;  // 5 ms
constexpr uint8_t kDefaultVolume = 90;
constexpr uint32_t kTaskStackSize = 4096;
constexpr UBaseType_t kTaskPriority = 6;  // Higher than capture_task (5) to prevent TX DMA underruns

static const char *TAG = "ALARM";

struct ToneStep {
    uint16_t frequency_hz;
    uint16_t duration_ms;
};

// Short, distinct patterns. A zero frequency is a pause.
constexpr ToneStep kCryPattern[] = {
    {880, 300}, {0, 100}, {880, 300}, {0, 100}, {1175, 400},
    {0, 150},
    {880, 300}, {0, 100}, {880, 300}, {0, 100}, {1175, 400},
};
constexpr ToneStep kBellyPainPattern[] = {
    {1047, 180}, {0, 70}, {784, 260}, {0, 70}, {1047, 180},
};
constexpr ToneStep kBurpingPattern[] = {
    {523, 180}, {659, 180}, {784, 260},
};
constexpr ToneStep kColdHotPattern[] = {
    {392, 240}, {0, 70}, {523, 240},
};
constexpr ToneStep kDiscomfortPattern[] = {
    {880, 130}, {0, 60}, {698, 130}, {0, 60}, {587, 260},
};
constexpr ToneStep kHungryPattern[] = {
    {659, 180}, {784, 180}, {988, 300},
};
constexpr ToneStep kOtherPattern[] = {
    {440, 220}, {0, 80}, {554, 220},
};
constexpr ToneStep kTiredPattern[] = {
    {261, 500}, {329, 500}, {392, 700},
};
constexpr ToneStep kLowBatteryPattern[] = {
    {784, 140}, {0, 60}, {659, 140}, {0, 60}, {523, 220},
};
constexpr ToneStep kOfflinePattern[] = {
    {988, 120}, {0, 70}, {784, 120}, {0, 70}, {523, 300},
};

portMUX_TYPE g_lock = portMUX_INITIALIZER_UNLOCKED;
TaskHandle_t g_task = nullptr;
alarm_pcm_writer_t g_writer = nullptr;
void *g_writer_context = nullptr;
alarm_type_t g_pending = ALARM_NONE;
alarm_type_t g_current = ALARM_NONE;
uint8_t g_volume = kDefaultVolume;
bool g_stop_requested = false;
bool g_initialized = false;

extern const uint8_t prompt_belly_pain_start[]
    asm("_binary_prompt_belly_pain_wav_start");
extern const uint8_t prompt_belly_pain_end[]
    asm("_binary_prompt_belly_pain_wav_end");
extern const uint8_t prompt_hungry_start[]
    asm("_binary_prompt_hungry_wav_start");
extern const uint8_t prompt_hungry_end[]
    asm("_binary_prompt_hungry_wav_end");
extern const uint8_t prompt_lonely_scared_start[]
    asm("_binary_prompt_lonely_scared_wav_start");
extern const uint8_t prompt_lonely_scared_end[]
    asm("_binary_prompt_lonely_scared_wav_end");
extern const uint8_t prompt_tired_discomfort_start[]
    asm("_binary_prompt_tired_discomfort_wav_start");
extern const uint8_t prompt_tired_discomfort_end[]
    asm("_binary_prompt_tired_discomfort_wav_end");

struct PcmView {
    const uint8_t *bytes;
    size_t byte_count;
};

uint16_t read_le16(const uint8_t *p)
{
    return static_cast<uint16_t>(p[0]) |
           static_cast<uint16_t>(static_cast<uint16_t>(p[1]) << 8);
}

uint32_t read_le32(const uint8_t *p)
{
    return static_cast<uint32_t>(p[0]) |
           (static_cast<uint32_t>(p[1]) << 8) |
           (static_cast<uint32_t>(p[2]) << 16) |
           (static_cast<uint32_t>(p[3]) << 24);
}

bool chunk_is(const uint8_t *p, const char (&id)[5])
{
    return std::memcmp(p, id, 4) == 0;
}

bool parse_pcm_wav(const uint8_t *begin, const uint8_t *end, PcmView *view)
{
    if (!begin || !end || !view || end < begin ||
        static_cast<size_t>(end - begin) < 12 ||
        !chunk_is(begin, "RIFF") || !chunk_is(begin + 8, "WAVE")) {
        return false;
    }

    bool valid_format = false;
    const uint8_t *cursor = begin + 12;
    while (static_cast<size_t>(end - cursor) >= 8) {
        const uint32_t chunk_size = read_le32(cursor + 4);
        const uint8_t *chunk_data = cursor + 8;
        const size_t available = static_cast<size_t>(end - chunk_data);
        if (available < chunk_size) return false;

        if (chunk_is(cursor, "fmt ")) {
            if (chunk_size < 16) return false;
            valid_format = read_le16(chunk_data) == 1 &&
                           read_le16(chunk_data + 2) == 1 &&
                           read_le32(chunk_data + 4) == ALARM_SAMPLE_RATE_HZ &&
                           read_le16(chunk_data + 12) == 2 &&
                           read_le16(chunk_data + 14) == 16;
        } else if (chunk_is(cursor, "data")) {
            if (!valid_format || chunk_size == 0 || (chunk_size & 1U) != 0) {
                return false;
            }
            view->bytes = chunk_data;
            view->byte_count = chunk_size;
            return true;
        }

        const size_t padded_size = static_cast<size_t>(chunk_size) +
                                   static_cast<size_t>(chunk_size & 1U);
        if (available < padded_size) return false;
        cursor = chunk_data + padded_size;
    }
    return false;
}

const char *alarm_name(alarm_type_t type)
{
    switch (type) {
        case ALARM_CRY_DETECTED: return "cry_detected";
        case ALARM_BELLY_PAIN: return "belly_pain";
        case ALARM_BURPING: return "burping";
        case ALARM_COLD_HOT: return "cold_hot";
        case ALARM_DISCOMFORT: return "discomfort";
        case ALARM_HUNGRY: return "hungry";
        case ALARM_OTHER: return "other";
        case ALARM_TIRED: return "tired";
        case ALARM_LOW_BATTERY: return "low_battery";
        case ALARM_DEVICE_OFFLINE: return "device_offline";
        default: return "none";
    }
}

bool mock_writer(const int16_t *, size_t sample_count, void *)
{
    const uint32_t duration_ms = static_cast<uint32_t>(
        (sample_count * 1000U) / ALARM_SAMPLE_RATE_HZ);
    vTaskDelay(pdMS_TO_TICKS(std::max<uint32_t>(duration_ms, 1U)));
    return true;
}

bool should_interrupt()
{
    bool interrupted;
    taskENTER_CRITICAL(&g_lock);
    interrupted = g_stop_requested || g_pending != ALARM_NONE;
    taskEXIT_CRITICAL(&g_lock);
    return interrupted;
}

bool write_tone(uint16_t frequency_hz, uint16_t duration_ms)
{
    int16_t pcm[kChunkSamples];
    uint32_t phase = 0;
    const size_t total_samples =
        (static_cast<size_t>(duration_ms) * ALARM_SAMPLE_RATE_HZ) / 1000U;
    const size_t ramp_samples = std::min(kToneRampSamples, total_samples / 2);
    size_t remaining = total_samples;

    while (remaining > 0) {
        if (should_interrupt()) return false;

        const size_t count = std::min(remaining, kChunkSamples);
        uint8_t volume;
        taskENTER_CRITICAL(&g_lock);
        volume = g_volume;
        taskEXIT_CRITICAL(&g_lock);
        const int16_t amplitude = static_cast<int16_t>(volume * 120);

        for (size_t i = 0; i < count; ++i) {
            if (frequency_hz == 0 || volume == 0) {
                pcm[i] = 0;
            } else {
                // A triangle wave is cheap to generate and less harsh than a
                // square wave. Phase is expressed in one-second sample units.
                phase = (phase + frequency_hz) % ALARM_SAMPLE_RATE_HZ;
                const uint32_t half = ALARM_SAMPLE_RATE_HZ / 2;
                const int32_t triangle = phase < half
                    ? static_cast<int32_t>(phase * 2U)
                    : static_cast<int32_t>((ALARM_SAMPLE_RATE_HZ - phase) * 2U);
                int32_t sample =
                    ((triangle - static_cast<int32_t>(half)) * amplitude) /
                    static_cast<int32_t>(half);
                const size_t distance_to_edge = std::min(
                    total_samples - remaining + i, remaining - i - 1);
                if (distance_to_edge < ramp_samples) {
                    sample = sample * static_cast<int32_t>(distance_to_edge) /
                             static_cast<int32_t>(ramp_samples);
                }
                pcm[i] = static_cast<int16_t>(sample);
            }
        }

        if (!g_writer(pcm, count, g_writer_context)) {
            ESP_LOGE(TAG, "PCM writer failed");
            return false;
        }
        remaining -= count;
    }
    return true;
}

bool play_recording(const char *name, const uint8_t *begin, const uint8_t *end)
{
    PcmView pcm_view = {};
    if (!parse_pcm_wav(begin, end, &pcm_view)) {
        ESP_LOGE(TAG, "Invalid embedded WAV for %s; using tone fallback", name);
        return false;
    }

    ESP_LOGI(TAG, "Voice prompt %s: %u samples", name,
             static_cast<unsigned>(pcm_view.byte_count / 2));
    int16_t pcm[kChunkSamples];
    size_t offset = 0;
    while (offset < pcm_view.byte_count) {
        if (should_interrupt()) return true;

        const size_t count = std::min(
            (pcm_view.byte_count - offset) / 2, kChunkSamples);
        uint8_t volume;
        taskENTER_CRITICAL(&g_lock);
        volume = g_volume;
        taskEXIT_CRITICAL(&g_lock);

        for (size_t i = 0; i < count; ++i) {
            const uint16_t raw = read_le16(pcm_view.bytes + offset + i * 2);
            const int32_t sample = raw <= 0x7fffU
                ? static_cast<int32_t>(raw)
                : static_cast<int32_t>(raw) - 0x10000;
            pcm[i] = static_cast<int16_t>(sample);
        }
        if (volume != 100) {
            for (size_t i = 0; i < count; ++i) {
                pcm[i] = static_cast<int16_t>((static_cast<int32_t>(pcm[i]) * volume) / 100);
            }
        }

        if (!g_writer(pcm, count, g_writer_context)) {
            ESP_LOGE(TAG, "PCM writer failed while playing %s", name);
            return true;
        }
        offset += count * 2;
    }
    // Flush one silent block so TX DMA drains cleanly without end-of-clip click.
    std::memset(pcm, 0, sizeof(pcm));
    g_writer(pcm, kChunkSamples, g_writer_context);
    return true;
}

template <size_t N>
void play_steps(const ToneStep (&steps)[N])
{
    for (const ToneStep &step : steps) {
        if (!write_tone(step.frequency_hz, step.duration_ms)) break;
    }
}

void play_alarm(alarm_type_t type)
{
    switch (type) {
        case ALARM_CRY_DETECTED: play_steps(kCryPattern); break;
        case ALARM_BELLY_PAIN:
            if (!play_recording("belly_pain", prompt_belly_pain_start,
                                prompt_belly_pain_end)) {
                play_steps(kBellyPainPattern);
            }
            break;
        case ALARM_BURPING: play_steps(kBurpingPattern); break;
        case ALARM_COLD_HOT: play_steps(kColdHotPattern); break;
        case ALARM_DISCOMFORT:
            if (!play_recording("lonely_scared", prompt_lonely_scared_start,
                                prompt_lonely_scared_end)) {
                play_steps(kDiscomfortPattern);
            }
            break;
        case ALARM_HUNGRY:
            if (!play_recording("hungry", prompt_hungry_start,
                                prompt_hungry_end)) {
                play_steps(kHungryPattern);
            }
            break;
        case ALARM_OTHER: play_steps(kOtherPattern); break;
        case ALARM_TIRED:
            if (!play_recording("tired_discomfort",
                                prompt_tired_discomfort_start,
                                prompt_tired_discomfort_end)) {
                play_steps(kTiredPattern);
            }
            break;
        case ALARM_LOW_BATTERY: play_steps(kLowBatteryPattern); break;
        case ALARM_DEVICE_OFFLINE: play_steps(kOfflinePattern); break;
        default: break;
    }
}

void alarm_task(void *)
{
    while (true) {
        ulTaskNotifyTake(pdTRUE, portMAX_DELAY);

        while (true) {
            alarm_type_t next;
            taskENTER_CRITICAL(&g_lock);
            next = g_pending;
            g_pending = ALARM_NONE;
            g_stop_requested = false;
            g_current = next;
            taskEXIT_CRITICAL(&g_lock);

            if (next == ALARM_NONE) break;

            ESP_LOGI(TAG, "Playing %s", alarm_name(next));
            play_alarm(next);

            taskENTER_CRITICAL(&g_lock);
            g_current = ALARM_NONE;
            const bool has_pending = g_pending != ALARM_NONE;
            taskEXIT_CRITICAL(&g_lock);
            if (!has_pending) break;
        }
    }
}

bool valid_alarm(alarm_type_t type)
{
    return type >= ALARM_CRY_DETECTED && type <= ALARM_DEVICE_OFFLINE;
}

}  // namespace

bool alarm_init(alarm_pcm_writer_t writer, void *context)
{
    taskENTER_CRITICAL(&g_lock);
    if (g_initialized) {
        taskEXIT_CRITICAL(&g_lock);
        return true;
    }
    g_writer = writer != nullptr ? writer : mock_writer;
    g_writer_context = context;
    taskEXIT_CRITICAL(&g_lock);

    TaskHandle_t task = nullptr;
    // Pin alarm playback to Core 1 (away from BLE/WiFi on Core 0) to prevent I2S underrun crackles.
    if (xTaskCreatePinnedToCore(alarm_task, "smartcry_alarm", kTaskStackSize, nullptr,
                                kTaskPriority, &task, 1) != pdPASS) {
        ESP_LOGE(TAG, "Failed to create alarm task");
        taskENTER_CRITICAL(&g_lock);
        g_writer = nullptr;
        g_writer_context = nullptr;
        taskEXIT_CRITICAL(&g_lock);
        return false;
    }

    taskENTER_CRITICAL(&g_lock);
    g_task = task;
    g_initialized = true;
    taskEXIT_CRITICAL(&g_lock);
    ESP_LOGI(TAG, "Ready (%s output, volume=%u%%)",
             writer == nullptr ? "mock" : "PCM", g_volume);
    return true;
}

bool alarm_trigger(alarm_type_t type)
{
    if (!valid_alarm(type)) return false;

    TaskHandle_t task;
    taskENTER_CRITICAL(&g_lock);
    if (!g_initialized) {
        taskEXIT_CRITICAL(&g_lock);
        return false;
    }
    g_pending = type;
    g_stop_requested = false;
    task = g_task;
    taskEXIT_CRITICAL(&g_lock);

    xTaskNotifyGive(task);
    return true;
}

void alarm_stop(void)
{
    TaskHandle_t task;
    taskENTER_CRITICAL(&g_lock);
    if (!g_initialized) {
        taskEXIT_CRITICAL(&g_lock);
        return;
    }
    g_pending = ALARM_NONE;
    g_stop_requested = true;
    task = g_task;
    taskEXIT_CRITICAL(&g_lock);
    xTaskNotifyGive(task);
}

void alarm_set_volume(uint8_t percent)
{
    taskENTER_CRITICAL(&g_lock);
    g_volume = std::min<uint8_t>(percent, 100);
    taskEXIT_CRITICAL(&g_lock);
}

uint8_t alarm_get_volume(void)
{
    taskENTER_CRITICAL(&g_lock);
    const uint8_t volume = g_volume;
    taskEXIT_CRITICAL(&g_lock);
    return volume;
}

bool alarm_is_playing(void)
{
    return alarm_current() != ALARM_NONE;
}

alarm_type_t alarm_current(void)
{
    taskENTER_CRITICAL(&g_lock);
    const alarm_type_t current = g_current;
    taskEXIT_CRITICAL(&g_lock);
    return current;
}
