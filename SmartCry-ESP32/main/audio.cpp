#include "audio.h"

#include "driver/i2s_std.h"
#include "esp_log.h"
#include "freertos/FreeRTOS.h"

static const char *TAG = "AUDIO";

static i2s_chan_handle_t rx_handle = NULL;
static i2s_chan_handle_t tx_handle = NULL;

bool audio_init(void)
{
    ESP_LOGI(TAG, "Initializing I2S Full Duplex (RX: INMP441, TX: MAX98357A)...");

    i2s_chan_config_t chan_cfg = I2S_CHANNEL_DEFAULT_CONFIG(
        I2S_NUM_0,
        I2S_ROLE_MASTER
    );

    ESP_ERROR_CHECK(
        i2s_new_channel(
            &chan_cfg,
            &tx_handle,
            &rx_handle
        )
    );

    // Cấu hình RX cho INMP441 (Microphone I2S)
    i2s_std_config_t rx_std_cfg = {
        .clk_cfg = I2S_STD_CLK_DEFAULT_CONFIG(16000),
        .slot_cfg = I2S_STD_PHILIPS_SLOT_DEFAULT_CONFIG(
            I2S_DATA_BIT_WIDTH_32BIT,
            I2S_SLOT_MODE_MONO
        ),
        .gpio_cfg = {
            .mclk = I2S_GPIO_UNUSED,
            .bclk = GPIO_NUM_13,
            .ws   = GPIO_NUM_12,
            .dout = I2S_GPIO_UNUSED,
            .din  = GPIO_NUM_11,
            .invert_flags = {
                .mclk_inv = false,
                .bclk_inv = false,
                .ws_inv = false,
            },
        },
    };

    ESP_ERROR_CHECK(
        i2s_channel_init_std_mode(
            rx_handle,
            &rx_std_cfg
        )
    );

    // Cấu hình TX cho MAX98357A (Amply I2S)
    i2s_std_config_t tx_std_cfg = {
        .clk_cfg = I2S_STD_CLK_DEFAULT_CONFIG(16000),
        .slot_cfg = I2S_STD_PHILIPS_SLOT_DEFAULT_CONFIG(
            I2S_DATA_BIT_WIDTH_16BIT,
            I2S_SLOT_MODE_MONO
        ),
        .gpio_cfg = {
            .mclk = I2S_GPIO_UNUSED,
            .bclk = GPIO_NUM_13,
            .ws   = GPIO_NUM_12,
            .dout = GPIO_NUM_14,
            .din  = I2S_GPIO_UNUSED,
            .invert_flags = {
                .mclk_inv = false,
                .bclk_inv = false,
                .ws_inv = false,
            },
        },
    };

    ESP_ERROR_CHECK(
        i2s_channel_init_std_mode(
            tx_handle,
            &tx_std_cfg
        )
    );

    ESP_ERROR_CHECK(
        i2s_channel_enable(rx_handle)
    );

    ESP_ERROR_CHECK(
        i2s_channel_enable(tx_handle)
    );

    ESP_LOGI(TAG, "I2S Init Done (SCK=GPIO13, WS=GPIO12, SD=GPIO11, DIN=GPIO14)");
    return true;
}

bool audio_read(int16_t *buffer, uint32_t samples)
{
    if (!rx_handle || !buffer || samples == 0)
    {
        return false;
    }

    int32_t raw_buffer[samples];
    size_t bytes_read = 0;

    esp_err_t ret = i2s_channel_read(
        rx_handle,
        raw_buffer,
        samples * sizeof(int32_t),
        &bytes_read,
        portMAX_DELAY
    );

    if (ret != ESP_OK)
    {
        return false;
    }

    uint32_t count = bytes_read / sizeof(int32_t);

    for (uint32_t i = 0; i < count; i++)
    {
        // INMP441 24bit data nằm trong 32bit slot
        buffer[i] = (int16_t)(raw_buffer[i] >> 16);
    }

    return true;
}

bool audio_write(const int16_t *buffer, size_t samples)
{
    if (!tx_handle || !buffer || samples == 0)
    {
        return false;
    }

    size_t bytes_written = 0;
    esp_err_t ret = i2s_channel_write(
        tx_handle,
        buffer,
        samples * sizeof(int16_t),
        &bytes_written,
        portMAX_DELAY
    );

    return (ret == ESP_OK);
}

bool audio_play_pcm(const int16_t *samples, size_t sample_count, void *context)
{
    (void)context;
    return audio_write(samples, sample_count);
}