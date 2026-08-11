#include <stdio.h>

extern "C"
{
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "audio.h"
}

#include "inference.h"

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

    printf("Audio Init Success!\n");
    printf("Inference Init Success!\n");

    int16_t audio_buffer[512];

    while(1)
    {
        bool result = audio_read(audio_buffer, 512);

        if (result)
        {
            inference_run(audio_buffer, 512);
        }
        else
        {
            printf("Audio read failed\n");
        }

        // audio_read() already blocks until a DMA buffer is available.
        // An extra delay here would discard/fragment the 16 kHz audio stream.
    }
}
