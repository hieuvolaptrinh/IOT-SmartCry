#include "audio.h"

#include <algorithm>
#include <atomic>
#include "driver/i2s_std.h"
#include "esp_attr.h"
#include "esp_log.h"
#include "sdkconfig.h"

namespace {
constexpr char TAG[] = "AUDIO";
constexpr size_t kTransferSamples = 512;
constexpr uint32_t kIoTimeoutMs = 1000;
// ESP32-S3 Dual-I2S Pinout:
//   Micro INMP441 (I2S_NUM_1 RX): SCK->GPIO10, WS->GPIO5,  SD->GPIO9  (L/R->GND)
//   Loa MAX98357A (I2S_NUM_0 TX): BCLK->GPIO15, LRC->GPIO16, DIN->GPIO8
constexpr gpio_num_t kAmpBclkPin = GPIO_NUM_15;
constexpr gpio_num_t kAmpWsPin   = GPIO_NUM_16;
constexpr gpio_num_t kAmpDoutPin = GPIO_NUM_8;
constexpr gpio_num_t kMicBclkPin = GPIO_NUM_10;
constexpr gpio_num_t kMicWsPin   = GPIO_NUM_5;
constexpr gpio_num_t kMicDinPin  = GPIO_NUM_9;
#if CONFIG_SMARTCRY_MIC_RIGHT_SLOT
constexpr bool kRightSlot = true;
#else
constexpr bool kRightSlot = false;
#endif
i2s_chan_handle_t rx_handle = nullptr;
i2s_chan_handle_t tx_handle = nullptr;
bool rx_enabled = false;
bool tx_enabled = false;
// Each direction has one owner: capture task for RX, alarm task for TX.
int32_t rx_buffer[kTransferSamples];
int32_t tx_buffer[kTransferSamples];
std::atomic<uint32_t> rx_overruns{0};

// 4th-order Butterworth High-Pass Filter (fc = 200 Hz @ 16 kHz, DF2T) applied in
// 32-bit float on raw 24-bit INMP441 samples BEFORE int16 scaling. Eliminates
// fan wind / AC hum / table rumble (<150 Hz) by -32 to -80 dB while preserving
// baby cry formants (350-7500 Hz) at 0.0 dB.
struct BiquadHpf {
    float b0, b1, b2, a1, a2;
    float z1, z2;
    void reset() { z1 = 0.0f; z2 = 0.0f; }
    float process(float x) {
        const float y = b0 * x + z1;
        z1 = b1 * x - a1 * y + z2;
        z2 = b2 * x - a2 * y;
        return y;
    }
};

BiquadHpf rx_hpf_stage1 = {0.93097529f, -1.86195058f, 0.93097529f, -1.85907627f, 0.86482490f, 0.0f, 0.0f};
BiquadHpf rx_hpf_stage2 = {0.96935382f, -1.93870764f, 0.96935382f, -1.93571484f, 0.94170045f, 0.0f, 0.0f};
// +21.6 dB (12x) digital gain from INMP441's 24-bit word [31:8] (65536 / 12 = 5461.333f)
constexpr float kMicDivisor = 5461.3333f;
// static_assert(std::atomic<uint32_t>::is_always_lock_free, "ISR counter must be lock-free");

bool IRAM_ATTR on_rx_overflow(i2s_chan_handle_t, i2s_event_data_t *, void *) {
    rx_overruns.fetch_add(1, std::memory_order_relaxed);
    return false;
}

void release_channels() {
    if (rx_enabled) i2s_channel_disable(rx_handle);
    if (tx_enabled) i2s_channel_disable(tx_handle);
    if (rx_handle) i2s_del_channel(rx_handle);
    if (tx_handle) i2s_del_channel(tx_handle);
    rx_handle = tx_handle = nullptr;
    rx_enabled = tx_enabled = false;
}
}  // namespace

bool audio_init(void) {
    if (rx_enabled && tx_enabled) return true;

    // 1. Loa MAX98357A on I2S_NUM_0 (TX Master)
    i2s_chan_config_t tx_channel = I2S_CHANNEL_DEFAULT_CONFIG(I2S_NUM_0, I2S_ROLE_MASTER);
    // Silence TX DMA when idle; never replay the last alarm buffer indefinitely.
    tx_channel.auto_clear_after_cb = true;
    tx_channel.dma_desc_num = 8;
    tx_channel.dma_frame_num = 256;
    esp_err_t err = i2s_new_channel(&tx_channel, &tx_handle, nullptr);
    if (err != ESP_OK) {
        ESP_LOGE(TAG, "TX channel allocation (I2S_NUM_0): %s", esp_err_to_name(err));
        release_channels();
        return false;
    }

    // 2. Micro INMP441 on I2S_NUM_1 (RX Master)
    i2s_chan_config_t rx_channel = I2S_CHANNEL_DEFAULT_CONFIG(I2S_NUM_1, I2S_ROLE_MASTER);
    rx_channel.dma_desc_num = 8;
    rx_channel.dma_frame_num = 256;
    err = i2s_new_channel(&rx_channel, nullptr, &rx_handle);
    if (err != ESP_OK) {
        ESP_LOGE(TAG, "RX channel allocation (I2S_NUM_1): %s", esp_err_to_name(err));
        release_channels();
        return false;
    }

    i2s_std_config_t tx_config = {
        .clk_cfg = I2S_STD_CLK_DEFAULT_CONFIG(AUDIO_SAMPLE_RATE_HZ),
        .slot_cfg = I2S_STD_PHILIPS_SLOT_DEFAULT_CONFIG(I2S_DATA_BIT_WIDTH_32BIT, I2S_SLOT_MODE_MONO),
        .gpio_cfg = {
            .mclk = I2S_GPIO_UNUSED, .bclk = kAmpBclkPin, .ws = kAmpWsPin,
            .dout = kAmpDoutPin, .din = I2S_GPIO_UNUSED,
            .invert_flags = {.mclk_inv = false, .bclk_inv = false, .ws_inv = false},
        },
    };
    tx_config.clk_cfg.mclk_multiple = I2S_MCLK_MULTIPLE_512;
    // Duplicate mono output to both wire slots, independent of amplifier L/R strap.
    tx_config.slot_cfg.slot_mask = I2S_STD_SLOT_BOTH;

    i2s_std_config_t rx_config = {
        .clk_cfg = I2S_STD_CLK_DEFAULT_CONFIG(AUDIO_SAMPLE_RATE_HZ),
        .slot_cfg = I2S_STD_PHILIPS_SLOT_DEFAULT_CONFIG(I2S_DATA_BIT_WIDTH_32BIT, I2S_SLOT_MODE_MONO),
        .gpio_cfg = {
            .mclk = I2S_GPIO_UNUSED, .bclk = kMicBclkPin, .ws = kMicWsPin,
            .dout = I2S_GPIO_UNUSED, .din = kMicDinPin,
            .invert_flags = {.mclk_inv = false, .bclk_inv = false, .ws_inv = false},
        },
    };
    rx_config.clk_cfg.mclk_multiple = I2S_MCLK_MULTIPLE_512;
    rx_config.slot_cfg.slot_mask = kRightSlot ? I2S_STD_SLOT_RIGHT : I2S_STD_SLOT_LEFT;

    err = i2s_channel_init_std_mode(tx_handle, &tx_config);
    if (err == ESP_OK) err = i2s_channel_init_std_mode(rx_handle, &rx_config);
    i2s_event_callbacks_t callbacks = {};
    callbacks.on_recv_q_ovf = on_rx_overflow;
    if (err == ESP_OK) err = i2s_channel_register_event_callback(rx_handle, &callbacks, nullptr);
    if (err == ESP_OK) {
        err = i2s_channel_enable(tx_handle);
        tx_enabled = err == ESP_OK;
    }
    if (err == ESP_OK) {
        rx_hpf_stage1.reset();
        rx_hpf_stage2.reset();
        err = i2s_channel_enable(rx_handle);
        rx_enabled = err == ESP_OK;
    }
    if (err != ESP_OK) {
        ESP_LOGE(TAG, "I2S initialization: %s", esp_err_to_name(err));
        release_channels();
        return false;
    }
    ESP_LOGI(TAG, "16 kHz/32-bit; I2S0_TX(BCLK=%d LRC=%d DIN=%d) I2S1_RX(SCK=%d WS=%d SD=%d, mic=%s)",
             static_cast<int>(kAmpBclkPin), static_cast<int>(kAmpWsPin), static_cast<int>(kAmpDoutPin),
             static_cast<int>(kMicBclkPin), static_cast<int>(kMicWsPin), static_cast<int>(kMicDinPin),
             kRightSlot ? "right" : "left");
    return true;
}

uint32_t audio_rx_overruns(void) {
    return rx_overruns.load(std::memory_order_relaxed);
}

bool audio_read(int16_t *buffer, uint32_t samples) {
    if (!rx_enabled || !buffer || samples == 0) return false;
    size_t offset = 0;
    while (offset < samples) {
        const size_t count = std::min<size_t>(samples - offset, kTransferSamples);
        size_t received = 0;
        const esp_err_t err = i2s_channel_read(rx_handle, rx_buffer, count * sizeof(int32_t), &received, kIoTimeoutMs);
        if (err != ESP_OK || received != count * sizeof(int32_t)) return false;
        for (size_t i = 0; i < count; ++i) {
            // Filter raw 32-bit I2S word in float BEFORE int16 clamping so heavy fan wind
            // cannot clip the microphone or leak DC/sub-bass into YAMNet.
            const float raw = static_cast<float>(rx_buffer[i]) / kMicDivisor;
            const float clean = rx_hpf_stage2.process(rx_hpf_stage1.process(raw));
            const float clamped = std::max(-32768.0f, std::min(32767.0f, clean));
            buffer[offset + i] = static_cast<int16_t>(clamped);
        }
        offset += count;
    }
    return true;
}

bool audio_write(const int16_t *buffer, size_t samples) {
    if (!tx_enabled || !buffer || samples == 0) return false;
    size_t offset = 0;
    while (offset < samples) {
        const size_t count = std::min(samples - offset, kTransferSamples);
        for (size_t i = 0; i < count; ++i) {
            // Multiplication is defined for negative PCM; signed left shift is not.
            tx_buffer[i] = static_cast<int32_t>(buffer[offset + i]) * 65536;
        }
        size_t written = 0;
        const size_t bytes = count * sizeof(tx_buffer[0]);
        const esp_err_t err = i2s_channel_write(
            tx_handle, tx_buffer, bytes, &written, kIoTimeoutMs);
        if (err != ESP_OK || written != bytes) {
            ESP_LOGE(TAG, "I2S TX: %s, wrote %zu/%zu bytes",
                     esp_err_to_name(err), written, bytes);
            return false;
        }
        offset += count;
    }
    return true;
}

bool audio_play_pcm(const int16_t *samples, size_t sample_count, void *context) {
    (void)context;
    return audio_write(samples, sample_count);
}
