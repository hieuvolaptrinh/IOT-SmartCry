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
    i2s_chan_config_t channel = I2S_CHANNEL_DEFAULT_CONFIG(I2S_NUM_0, I2S_ROLE_MASTER);
    // Silence TX DMA when idle; never replay the last alarm buffer indefinitely.
    channel.auto_clear_after_cb = true;
    channel.dma_desc_num = 8;
    channel.dma_frame_num = 256;
    esp_err_t err = i2s_new_channel(&channel, &tx_handle, &rx_handle);
    if (err != ESP_OK) {
        ESP_LOGE(TAG, "Channel allocation: %s", esp_err_to_name(err));
        release_channels();
        return false;
    }
    // Shared BCLK/WS require identical slot and clock geometry in both directions.
    // Full-duplex TX slave on ESP32-S3 requires MCLK/BCLK >= 6 (32-bit x 2 slots = 64 BCLK/frame,
    // so 512x yields ratio 8 and eliminates TX sampling distortion on MAX98357A).
    i2s_std_config_t config = {
        .clk_cfg = I2S_STD_CLK_DEFAULT_CONFIG(AUDIO_SAMPLE_RATE_HZ),
        .slot_cfg = I2S_STD_PHILIPS_SLOT_DEFAULT_CONFIG(I2S_DATA_BIT_WIDTH_32BIT, I2S_SLOT_MODE_MONO),
        .gpio_cfg = {
            .mclk = I2S_GPIO_UNUSED, .bclk = GPIO_NUM_13, .ws = GPIO_NUM_12,
            .dout = GPIO_NUM_14, .din = GPIO_NUM_11,
            .invert_flags = {.mclk_inv = false, .bclk_inv = false, .ws_inv = false},
        },
    };
    config.clk_cfg.mclk_multiple = I2S_MCLK_MULTIPLE_512;
    config.slot_cfg.slot_mask = kRightSlot ? I2S_STD_SLOT_RIGHT : I2S_STD_SLOT_LEFT;
    err = i2s_channel_init_std_mode(rx_handle, &config);
    // Duplicate mono output to both wire slots, independent of amplifier L/R strap.
    config.slot_cfg.slot_mask = I2S_STD_SLOT_BOTH;
    if (err == ESP_OK) err = i2s_channel_init_std_mode(tx_handle, &config);
    i2s_event_callbacks_t callbacks = {};
    callbacks.on_recv_q_ovf = on_rx_overflow;
    if (err == ESP_OK) err = i2s_channel_register_event_callback(rx_handle, &callbacks, nullptr);
    if (err == ESP_OK) {
        err = i2s_channel_enable(tx_handle);
        tx_enabled = err == ESP_OK;
    }
    if (err == ESP_OK) {
        err = i2s_channel_enable(rx_handle);
        rx_enabled = err == ESP_OK;
    }
    if (err != ESP_OK) {
        ESP_LOGE(TAG, "I2S initialization: %s", esp_err_to_name(err));
        release_channels();
        return false;
    }
    ESP_LOGI(TAG, "16 kHz/32-bit slots; BCLK=13 WS=12 MIC=11 AMP=14; mic=%s",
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
        for (size_t i = 0; i < count; ++i) buffer[offset + i] = static_cast<int16_t>(rx_buffer[i] >> 16);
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
