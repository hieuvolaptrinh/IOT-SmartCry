#include <stdio.h>
#include <string.h>

extern "C"
{
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "audio.h"
}

#include "inference.h"
#include "alarm.h"
#include "battery.h"
#include "wifi_manager.h"
#include "mqtt_manager.h"
#include "wifi_config.h"

static void on_remote_wifi_config(const char *new_ssid, const char *new_pass)
{
    printf("\n>>> [NET] Nhận lệnh đổi Wi-Fi từ xa qua MQTT: SSID='%s'\n", new_ssid);
    wifi_manager_connect(new_ssid, new_pass);
}

static void on_wifi_status(bool connected, const char *ip_str)
{
    if (connected)
    {
        printf("\n>>> [NET] Wi-Fi da ket noi! IP: %s\n", ip_str);
        // Khoi tao ket noi MQTT Broker Cloud
        mqtt_manager_init("SmartCry-01", NULL);
    }
    else
    {
        printf("\n>>> [NET] Wi-Fi mat ket noi!\n");
    }
}

extern "C" void app_main(void)
{
    printf("\n");
    printf("=========================================\n");
    printf("  SmartCry Starting with IoT Cloud...\n");
    printf("=========================================\n");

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

    // Đăng ký callback nhận cấu hình Wi-Fi mới từ Cloud/App
    mqtt_manager_set_wifi_config_callback(on_remote_wifi_config);

    // Khoi tao mang Wi-Fi va luu tru NVS (tu dong ket noi neu da co cau hinh)
    wifi_manager_init(on_wifi_status);

    printf("Audio Init Success!\n");
    printf("Inference Init Success!\n");
    printf("Alarm Init Success! (Hardware MAX98357A)\n");
    printf("Battery Monitor Active: %lu mV (%u%%)\n", battery_get_voltage_mv(), battery_get_percentage());

    int16_t audio_buffer[512];
    uint32_t last_status_tick = 0;

    while(1)
    {
        bool result = audio_read(audio_buffer, 512);

        if (result)
        {
            emotion_state_t state = EMOTION_UNKNOWN;
            if (inference_run(audio_buffer, 512, &state))
            {
                // 1. Chuyen state thanh ma ly do de gui len App
                const char *reason_str = "other";
                switch (state)
                {
                    case EMOTION_BELLY_PAIN: reason_str = "belly_pain"; break;
                    case EMOTION_BURPING:    reason_str = "burping"; break;
                    case EMOTION_COLD_HOT:   reason_str = "cold_hot"; break;
                    case EMOTION_DISCOMFORT: reason_str = "discomfort"; break;
                    case EMOTION_HUNGRY:     reason_str = "hungry"; break;
                    case EMOTION_TIRED:      reason_str = "tired"; break;
                    default:                 reason_str = "other"; break;
                }

                // 2. GUI MQTT TRUOC KHI PHAT LOA
                // (Loa keo dong co the lam Wi-Fi mat buffer -> MQTT drop neu gui sau)
                mqtt_manager_publish_cry_event(reason_str, 0.88f,
                                               battery_get_voltage_mv(),
                                               battery_get_percentage());

                // 3. Phat chuong bao qua Loa phan cung MAX98357A (sau khi da gui Cloud)
                const alarm_type_t state_alarm = static_cast<alarm_type_t>(
                    ALARM_BELLY_PAIN + static_cast<int>(state));
                alarm_trigger(state_alarm);
            }
        }
        else
        {
            printf("Audio read failed\n");
        }

        // Gui heartbeat trang thai pin len Cloud moi 30 giay
        uint32_t current_tick = xTaskGetTickCount();
        if ((current_tick - last_status_tick) > pdMS_TO_TICKS(30000))
        {
            last_status_tick = current_tick;
            mqtt_manager_publish_status(battery_get_voltage_mv(), battery_get_percentage());
        }

        // audio_read() already blocks until a DMA buffer is available.
        // An extra delay here would discard/fragment the 16 kHz audio stream.
    }
}
