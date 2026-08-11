#include "audio.h"

#include "driver/i2s_std.h"
#include "esp_log.h"

#include "freertos/FreeRTOS.h"

static const char *TAG = "AUDIO";

static i2s_chan_handle_t rx_handle = NULL;


bool audio_init(void)
{
    ESP_LOGI(TAG, "Initializing I2S...");


    i2s_chan_config_t chan_cfg =
        I2S_CHANNEL_DEFAULT_CONFIG(
            I2S_NUM_0,
            I2S_ROLE_MASTER
        );


    ESP_ERROR_CHECK(
        i2s_new_channel(
            &chan_cfg,
            NULL,
            &rx_handle
        )
    );


    i2s_std_config_t std_cfg =
    {
        .clk_cfg =
            I2S_STD_CLK_DEFAULT_CONFIG(16000),


        .slot_cfg =
            I2S_STD_PHILIPS_SLOT_DEFAULT_CONFIG(
                I2S_DATA_BIT_WIDTH_32BIT,
                I2S_SLOT_MODE_MONO
            ),


        .gpio_cfg =
        {
            .mclk = I2S_GPIO_UNUSED,
            .bclk = GPIO_NUM_13,
            .ws   = GPIO_NUM_14,
            .dout = I2S_GPIO_UNUSED,
            .din  = GPIO_NUM_12
        }
    };


    ESP_ERROR_CHECK(
        i2s_channel_init_std_mode(
            rx_handle,
            &std_cfg
        )
    );


    ESP_ERROR_CHECK(
        i2s_channel_enable(rx_handle)
    );


    ESP_LOGI(TAG, "I2S Init Done");

    return true;
}



bool audio_read(int16_t *buffer, uint32_t samples)
{
    int32_t raw_buffer[samples];

    size_t bytes_read = 0;


    esp_err_t ret =
        i2s_channel_read(
            rx_handle,
            raw_buffer,
            samples * sizeof(int32_t),
            &bytes_read,
            portMAX_DELAY
        );


    if(ret != ESP_OK)
    {
        return false;
    }


    uint32_t count = bytes_read / sizeof(int32_t);


    for(uint32_t i = 0; i < count; i++)
    {
        // INMP441 24bit data nằm trong 32bit
        buffer[i] = (int16_t)(raw_buffer[i] >> 16);// có thể thay đổi thành 14 nếu biên độ quá nhỏ 12
    }


    return true;
}