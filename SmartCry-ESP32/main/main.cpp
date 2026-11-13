#include <stdio.h>
#include <string.h>
#include <algorithm>

extern "C" {
#include "freertos/FreeRTOS.h"
#include "freertos/queue.h"
#include "freertos/task.h"
}

#include "audio.h"
#include "alarm.h"
#include "battery.h"
#include "inference.h"
#include "cry_model_config.h"
#include "sdkconfig.h"
#include "esp_heap_caps.h"
#include "esp_log.h"
#include "nvs_flash.h"
#include "ble_manager.h"  // BLE Only mode - thay thế WiFi/MQTT

namespace {
constexpr char TAG[] = "SMARTCRY";
constexpr size_t kChunkSamples = 512;
constexpr size_t kQueueChunks = 16;  // 512 ms of audio; bounded memory and backlog.
static_assert(AUDIO_SAMPLE_RATE_HZ == CRY_MODEL_SAMPLE_RATE, "I2S and model rates must match");

struct AudioChunk {
    uint32_t sequence;
    bool valid;
    bool speaker_active;
    int16_t pcm[kChunkSamples];
};

QueueHandle_t audio_queue = nullptr;

void capture_task(void *) {
    AudioChunk chunk = {};
    uint32_t sequence = 0;
    uint32_t dropped = 0;
    uint32_t last_overruns = 0;
    TickType_t last_speaker_tick = 0;
    bool speaker_seen = false;
    while (true) {
        chunk.sequence = sequence++;
        chunk.speaker_active = alarm_is_playing();
        chunk.valid = audio_read(chunk.pcm, kChunkSamples);
        const uint32_t overruns = audio_rx_overruns();
        chunk.valid = chunk.valid && last_overruns == overruns;
        last_overruns = overruns;
        chunk.speaker_active = chunk.speaker_active || alarm_is_playing();
        const TickType_t now = xTaskGetTickCount();
        if (chunk.speaker_active) { speaker_seen = true; last_speaker_tick = now; }
        // TX DMA and acoustic decay outlive the alarm task's final write.
        if (speaker_seen && static_cast<TickType_t>(now - last_speaker_tick) < pdMS_TO_TICKS(250))
            chunk.speaker_active = true;
        if (xQueueSend(audio_queue, &chunk, 0) != pdTRUE) {
            // Never block the microphone behind inference. Sequence gaps force a reset.
            ++dropped;
            if ((dropped & 31) == 1) ESP_LOGW(TAG, "Audio queue full; dropped=%lu", static_cast<unsigned long>(dropped));
        }
        if (!chunk.valid) vTaskDelay(pdMS_TO_TICKS(20));
    }
}

[[noreturn]] void stop_startup(const char *reason) {
    ESP_LOGE(TAG, "%s; startup stopped", reason);
    while (true) vTaskDelay(pdMS_TO_TICKS(1000));
}
}  // namespace

extern "C" void app_main(void) {
    ESP_LOGI(TAG, "==================================================");
    ESP_LOGI(TAG, " SmartCry ESP32-S3 - BLE Only Mode");
    ESP_LOGI(TAG, " Kết nối trực tiếp qua Bluetooth Low Energy");
    ESP_LOGI(TAG, "==================================================");

    // Initialize NVS (bắt buộc cho WiFi/Bluetooth RF và hiệu chuẩn PHY)
    esp_err_t nvs_ret = nvs_flash_init();
    if (nvs_ret == ESP_ERR_NVS_NO_FREE_PAGES || nvs_ret == ESP_ERR_NVS_NEW_VERSION_FOUND) {
        ESP_ERROR_CHECK(nvs_flash_erase());
        nvs_ret = nvs_flash_init();
    }
    ESP_ERROR_CHECK(nvs_ret);

    // Reserve capture memory before the large tensor arena consumes the heap.
    audio_queue = xQueueCreate(kQueueChunks, sizeof(AudioChunk));
    if (!audio_queue) stop_startup("Audio queue allocation failed");
    if (!inference_init()) stop_startup("Inference initialization failed");
    if (!audio_init()) stop_startup("Audio initialization failed");
    if (!alarm_init(audio_play_pcm, nullptr)) stop_startup("Alarm initialization failed");
    if (xTaskCreate(capture_task, "smartcry_capture", 4096, nullptr, 5, nullptr) != pdPASS)
        stop_startup("Capture task allocation failed");

#if CONFIG_SMARTCRY_ENABLE_BATTERY
    if (!battery_init(nullptr)) ESP_LOGW(TAG, "Battery monitor unavailable");
#else
    if (!battery_init(nullptr)) {
        ESP_LOGI(TAG, "Battery init continuing...");
    }
#endif

    // Khởi tạo BLE Server thay vì WiFi/MQTT
    if (!ble_manager_init()) {
        stop_startup("BLE initialization failed");
    }

    ESP_LOGI(TAG, "==================================================");
    ESP_LOGI(TAG, " ✅ SmartCry đã sẵn sàng!");
    ESP_LOGI(TAG, " 📱 Mở App và quét Bluetooth để kết nối");
    ESP_LOGI(TAG, " 🔋 Tiết kiệm pin: BLE dùng ít năng lượng hơn WiFi 70%%");
    ESP_LOGI(TAG, "==================================================");
    ESP_LOGI(TAG, "Ready; free_internal=%u largest_internal=%u",
             static_cast<unsigned>(heap_caps_get_free_size(MALLOC_CAP_INTERNAL | MALLOC_CAP_8BIT)),
             static_cast<unsigned>(heap_caps_get_largest_free_block(MALLOC_CAP_INTERNAL | MALLOC_CAP_8BIT)));

    AudioChunk chunk;
    uint32_t expected_sequence = 0;
    uint32_t last_status_tick = 0;

    while (true) {
        if (xQueueReceive(audio_queue, &chunk, portMAX_DELAY) != pdTRUE) continue;
        if (!chunk.valid || chunk.sequence != expected_sequence) {
            inference_reset();
            ESP_LOGW(TAG, "Audio discontinuity; partial window discarded");
        }
        expected_sequence = chunk.sequence + 1;
        if (!chunk.valid) continue;
        if (chunk.speaker_active || alarm_is_playing()) {
            inference_discard_audio();
            continue;
        }

        emotion_state_t state = EMOTION_UNKNOWN;
        if (inference_run(chunk.pcm, kChunkSamples, &state)) {
            // 1. Xác định lý do khóc
            const char *reason_str = "cry";
            switch (state) {
                case EMOTION_BELLY_PAIN:       reason_str = "belly_pain"; break;
                case EMOTION_HUNGRY:           reason_str = "hungry"; break;
                case EMOTION_LONELY_SCARED:    reason_str = "lonely_scared"; break;
                case EMOTION_TIRED_DISCOMFORT: reason_str = "tired_discomfort"; break;
                default:                       reason_str = "cry"; break;
            }

            // 2. GỬI CẢNH BÁO QUA BLE (thay vì MQTT)
            ble_manager_notify_cry_event(reason_str, 0.88f,
                                        battery_get_voltage_mv(),
                                        battery_get_percentage());

            // 3. Phát chuông báo qua loa phần cứng MAX98357A
            alarm_type_t type = ALARM_CRY_DETECTED;
            switch (state) {
                case EMOTION_BELLY_PAIN:       type = ALARM_BELLY_PAIN; break;
                case EMOTION_HUNGRY:           type = ALARM_HUNGRY; break;
                case EMOTION_LONELY_SCARED:    type = ALARM_DISCOMFORT; break;
                case EMOTION_TIRED_DISCOMFORT: type = ALARM_TIRED; break;
                default:                       type = ALARM_CRY_DETECTED; break;
            }
            if (!alarm_trigger(type)) ESP_LOGW(TAG, "Alarm trigger failed");
        }

        // Gửi status định kỳ qua BLE mỗi 30 giây
        uint32_t current_tick = xTaskGetTickCount();
        if ((current_tick - last_status_tick) > pdMS_TO_TICKS(30000)) {
            last_status_tick = current_tick;
            ble_manager_notify_status(battery_get_voltage_mv(), battery_get_percentage());
        }
    }
}
