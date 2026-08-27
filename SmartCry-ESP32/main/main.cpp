#include <stdio.h>

extern "C"
{
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "audio.h"
}

#include "inference.h"
#include "alarm.h"
#include "battery.h"

extern "C" void app_main(void)
{
    printf("\n");
    printf("=========================\n");
    printf(" SmartCry Starting...\n");
    printf("=========================\n");

    if (!audio_init())
    {
        printf("Audio Init Failed!\n");

        while(1)
        {
            vTaskDelay(pdMS_TO_TICKS(1000));
        }
    }

    if (!inference_init())
    {
        printf("Inference Init Failed!\n");

        while(1)
        {
            vTaskDelay(pdMS_TO_TICKS(1000));
        }
    }

    // Connect audio_play_pcm callback to MAX98357A I2S transmit channel
    if (!alarm_init(audio_play_pcm, nullptr))
    {
        printf("Alarm Init Failed!\n");

        while(1)
        {
            vTaskDelay(pdMS_TO_TICKS(1000));
        }
    }

    // Initialize battery monitoring (ADC1, auto low-battery speaker alarm)
    if (!battery_init(nullptr))
    {
        printf("Battery Init Failed! (Continuing without battery monitoring)\n");
    }

    printf("Audio Init Success!\n");
    printf("Inference Init Success!\n");
    printf("Alarm Init Success! (Hardware MAX98357A)\n");
    printf("Battery Monitor Active: %lu mV (%u%%)\n", battery_get_voltage_mv(), battery_get_percentage());

    int16_t audio_buffer[512];

    while(1)
    {
        bool result = audio_read(audio_buffer, 512);

        if (result)
        {
            emotion_state_t state = EMOTION_UNKNOWN;
            if (inference_run(audio_buffer, 512, &state))
            {
                const alarm_type_t state_alarm = static_cast<alarm_type_t>(
                    ALARM_BELLY_PAIN + static_cast<int>(state));
                alarm_trigger(state_alarm);
            }
        }
        else
        {
            printf("Audio read failed\n");
        }

        // audio_read() already blocks until a DMA buffer is available.
        // An extra delay here would discard/fragment the 16 kHz audio stream.
    }
}
