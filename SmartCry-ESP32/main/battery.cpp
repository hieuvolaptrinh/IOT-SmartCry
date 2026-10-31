#include "battery.h"
#include "alarm.h"

#include <algorithm>
#include <cmath>
#include "esp_log.h"
#include "esp_adc/adc_oneshot.h"
#include "esp_adc/adc_cali.h"
#include "esp_adc/adc_cali_scheme.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"

namespace {

static const char *TAG = "BATTERY";

constexpr size_t kMovingAverageSamples = 8;
constexpr uint32_t kTaskStackSize = 3072;
constexpr UBaseType_t kTaskPriority = 2;

struct BatteryCurvePoint {
    uint32_t voltage_mv;
    uint8_t percentage;
};

// Bảng tra đặc tính xả chuẩn của pin LiPo/Li-ion 1S
constexpr BatteryCurvePoint kDischargeCurve[] = {
    {4200, 100},
    {4100, 90},
    {3980, 80},
    {3880, 65},
    {3800, 50},
    {3720, 30},
    {3620, 15},
    {3450, 8},
    {3300, 2},
    {3200, 0},
};
constexpr size_t kCurveSize = sizeof(kDischargeCurve) / sizeof(kDischargeCurve[0]);

portMUX_TYPE g_battery_lock = portMUX_INITIALIZER_UNLOCKED;
battery_config_t g_config;
adc_oneshot_unit_handle_t g_adc_handle = nullptr;
adc_cali_handle_t g_cali_handle = nullptr;
bool g_cali_enabled = false;
TaskHandle_t g_task_handle = nullptr;
bool g_is_running = false;

uint32_t g_voltage_mv = 4000;
uint8_t g_percentage = 85;
bool g_is_low = false;
uint32_t g_last_alert_time_sec = 0;

uint32_t g_sample_history[kMovingAverageSamples] = {0};
size_t g_sample_index = 0;
bool g_history_filled = false;

uint8_t calculate_percentage(uint32_t mv)
{
    if (mv >= kDischargeCurve[0].voltage_mv) {
        return 100;
    }
    if (mv <= kDischargeCurve[kCurveSize - 1].voltage_mv) {
        return 0;
    }

    for (size_t i = 0; i < kCurveSize - 1; ++i) {
        if (mv <= kDischargeCurve[i].voltage_mv && mv >= kDischargeCurve[i + 1].voltage_mv) {
            uint32_t v_high = kDischargeCurve[i].voltage_mv;
            uint32_t v_low = kDischargeCurve[i + 1].voltage_mv;
            uint8_t p_high = kDischargeCurve[i].percentage;
            uint8_t p_low = kDischargeCurve[i + 1].percentage;

            // Nội suy tuyến tính
            return static_cast<uint8_t>(p_low + ((mv - v_low) * (p_high - p_low)) / (v_high - v_low));
        }
    }
    return 0;
}

bool init_adc_calibration(adc_unit_t unit, adc_channel_t channel, adc_atten_t atten, adc_cali_handle_t *out_handle)
{
    esp_err_t ret = ESP_FAIL;
    bool calibrated = false;

#if ADC_CALI_SCHEME_CURVE_FITTING_SUPPORTED
    if (!calibrated) {
        ESP_LOGD(TAG, "Calibration scheme: Curve Fitting");
        adc_cali_curve_fitting_config_t cali_config = {
            .unit_id = unit,
            .chan = channel,
            .atten = atten,
            .bitwidth = ADC_BITWIDTH_DEFAULT,
        };
        ret = adc_cali_create_scheme_curve_fitting(&cali_config, out_handle);
        if (ret == ESP_OK) {
            calibrated = true;
        }
    }
#endif

#if ADC_CALI_SCHEME_LINE_FITTING_SUPPORTED
    if (!calibrated) {
        ESP_LOGD(TAG, "Calibration scheme: Line Fitting");
        adc_cali_line_fitting_config_t cali_config = {
            .unit_id = unit,
            .atten = atten,
            .bitwidth = ADC_BITWIDTH_DEFAULT,
        };
        ret = adc_cali_create_scheme_line_fitting(&cali_config, out_handle);
        if (ret == ESP_OK) {
            calibrated = true;
        }
    }
#endif

    if (!calibrated) {
        ESP_LOGW(TAG, "eFuse calibration not supported or failed, using standard conversion");
    }

    return calibrated;
}

uint32_t read_single_voltage_mv()
{
    if (!g_adc_handle) {
        return 0;
    }

    int raw = 0;
    esp_err_t err = adc_oneshot_read(g_adc_handle, g_config.adc_channel, &raw);
    if (err != ESP_OK) {
        ESP_LOGE(TAG, "ADC read failed: %d", err);
        return 0;
    }

    int voltage_pin_mv = 0;
    if (g_cali_enabled && g_cali_handle) {
        adc_cali_raw_to_voltage(g_cali_handle, raw, &voltage_pin_mv);
    } else {
        // Dự phòng tính tuyến tính 0-3300mV cho ADC 12-bit (0-4095)
        voltage_pin_mv = (raw * 3300) / 4095;
    }

    // Nhân với tỉ lệ mạch phân áp (VD: R1=100k, R2=100k -> divider_ratio = 2.0)
    uint32_t battery_mv = static_cast<uint32_t>(voltage_pin_mv * g_config.divider_ratio);
    return battery_mv;
}

void battery_monitor_task(void *)
{
    ESP_LOGI(TAG, "Battery monitor task started (Interval: %lu ms, Alert Cooldown: %lu s)",
             g_config.check_interval_ms, g_config.alert_cooldown_sec);

    while (g_is_running) {
        // Lấy 4 mẫu nhanh rồi tính trung bình
        uint32_t sub_sum = 0;
        for (int i = 0; i < 4; ++i) {
            sub_sum += read_single_voltage_mv();
            vTaskDelay(pdMS_TO_TICKS(20));
        }
        uint32_t sample_mv = sub_sum / 4;

        if (sample_mv > 0) {
            // Cập nhật bộ lọc trung bình trượt
            g_sample_history[g_sample_index] = sample_mv;
            g_sample_index = (g_sample_index + 1) % kMovingAverageSamples;
            if (g_sample_index == 0) {
                g_history_filled = true;
            }

            size_t count = g_history_filled ? kMovingAverageSamples : g_sample_index;
            if (count == 0) count = 1;

            uint32_t total = 0;
            for (size_t i = 0; i < count; ++i) {
                total += g_sample_history[i];
            }
            uint32_t avg_mv = total / count;
            uint8_t pct = calculate_percentage(avg_mv);
            bool is_low = (avg_mv <= g_config.low_voltage_threshold_mv);

            taskENTER_CRITICAL(&g_battery_lock);
            g_voltage_mv = avg_mv;
            g_percentage = pct;
            g_is_low = is_low;
            taskEXIT_CRITICAL(&g_battery_lock);

            ESP_LOGD(TAG, "Battery: %lu mV (%u%%), Low: %s", avg_mv, pct, is_low ? "YES" : "NO");

            // Kiem tra va canh bao khi pin yeu (chi log, khong phat loa de tranh Wi-Fi drop)
            if (is_low && g_config.auto_alarm_enabled) {
                uint32_t now_sec = xTaskGetTickCount() * portTICK_PERIOD_MS / 1000U;
                if (g_last_alert_time_sec == 0 || (now_sec - g_last_alert_time_sec) >= g_config.alert_cooldown_sec) {
                    g_last_alert_time_sec = now_sec;
                    ESP_LOGW(TAG, "LOW BATTERY! Voltage: %lu mV (%u%%) - Please charge soon!", avg_mv, pct);
                    // NOTE: Khong phat loa o day vi loa keo dong qua lon luc pin thap
                    // se lam Wi-Fi mat buffer (wifi:m f null) va MQTT bi ngat ket noi.
                    // Canh bao pin duoc gui len App qua MQTT status heartbeat 30 giay.
                }
            }
        }

        vTaskDelay(pdMS_TO_TICKS(g_config.check_interval_ms));
    }

    vTaskDelete(nullptr);
}

}  // namespace

battery_config_t battery_get_default_config(void)
{
    battery_config_t cfg;
    cfg.adc_unit = ADC_UNIT_1;
    cfg.adc_channel = ADC_CHANNEL_0;          // GPIO 1 trên ESP32-S3
    cfg.adc_atten = ADC_ATTEN_DB_12;          // Đo được tới ~3.1V - 3.3V
    cfg.divider_ratio = 2.0f;                 // Mạch chia đôi R1=R2 (100k/100k)
    cfg.low_voltage_threshold_mv = 3450;      // < 3.45V là pin yếu (~15%)
    cfg.critical_voltage_threshold_mv = 3200; // < 3.20V là pin cạn
    cfg.check_interval_ms = 5000;             // Kiểm tra mỗi 5s
    cfg.alert_cooldown_sec = 60;              // Phát cảnh báo nhắc lại mỗi 60s
    cfg.auto_alarm_enabled = true;            // Bật tự động phát qua loa
    return cfg;
}

bool battery_init(const battery_config_t *config)
{
    if (g_is_running) {
        ESP_LOGW(TAG, "Battery monitor already running");
        return true;
    }

    if (config != nullptr) {
        g_config = *config;
    } else {
        g_config = battery_get_default_config();
    }

    // 1. Khởi tạo ADC Unit Oneshot
    adc_oneshot_unit_init_cfg_t init_config = {
        .unit_id = g_config.adc_unit,
        .clk_src = ADC_RTC_CLK_SRC_DEFAULT,
        .ulp_mode = ADC_ULP_MODE_DISABLE,
    };

    esp_err_t err = adc_oneshot_new_unit(&init_config, &g_adc_handle);
    if (err != ESP_OK) {
        ESP_LOGE(TAG, "Failed to initialize ADC unit: %d", err);
        return false;
    }

    // 2. Cấu hình Channel
    adc_oneshot_chan_cfg_t chan_config = {
        .atten = g_config.adc_atten,
        .bitwidth = ADC_BITWIDTH_DEFAULT,
    };
    err = adc_oneshot_config_channel(g_adc_handle, g_config.adc_channel, &chan_config);
    if (err != ESP_OK) {
        ESP_LOGE(TAG, "Failed to config ADC channel: %d", err);
        adc_oneshot_del_unit(g_adc_handle);
        g_adc_handle = nullptr;
        return false;
    }

    // 3. Khởi tạo Calibration (nếu eFuse hỗ trợ)
    g_cali_enabled = init_adc_calibration(g_config.adc_unit, g_config.adc_channel, g_config.adc_atten, &g_cali_handle);

    // Đọc khởi tạo ban đầu để lấp đầy bộ đệm
    uint32_t init_mv = read_single_voltage_mv();
    if (init_mv > 0) {
        for (size_t i = 0; i < kMovingAverageSamples; ++i) {
            g_sample_history[i] = init_mv;
        }
        g_history_filled = true;
        g_voltage_mv = init_mv;
        g_percentage = calculate_percentage(init_mv);
        g_is_low = (init_mv <= g_config.low_voltage_threshold_mv);
    }

    g_is_running = true;

    // 4. Tạo FreeRTOS task nền giám sát pin
    BaseType_t res = xTaskCreate(
        battery_monitor_task,
        "smartcry_battery",
        kTaskStackSize,
        nullptr,
        kTaskPriority,
        &g_task_handle
    );

    if (res != pdPASS) {
        ESP_LOGE(TAG, "Failed to create battery monitor task");
        battery_stop();
        return false;
    }

    ESP_LOGI(TAG, "Battery monitoring initialized! Initial: %lu mV (%u%%), Low threshold: %lu mV",
             g_voltage_mv, g_percentage, g_config.low_voltage_threshold_mv);
    return true;
}

uint32_t battery_get_voltage_mv(void)
{
    taskENTER_CRITICAL(&g_battery_lock);
    uint32_t mv = g_voltage_mv;
    taskEXIT_CRITICAL(&g_battery_lock);
    return mv;
}

uint8_t battery_get_percentage(void)
{
    taskENTER_CRITICAL(&g_battery_lock);
    uint8_t pct = g_percentage;
    taskEXIT_CRITICAL(&g_battery_lock);
    return pct;
}

bool battery_is_low(void)
{
    taskENTER_CRITICAL(&g_battery_lock);
    bool low = g_is_low;
    taskEXIT_CRITICAL(&g_battery_lock);
    return low;
}

void battery_trigger_alert_now(void)
{
    ESP_LOGI(TAG, "Manually triggering low battery alert tone...");
    alarm_trigger(ALARM_LOW_BATTERY);
}

void battery_stop(void)
{
    g_is_running = false;
    if (g_adc_handle) {
        adc_oneshot_del_unit(g_adc_handle);
        g_adc_handle = nullptr;
    }
    if (g_cali_enabled && g_cali_handle) {
#if ADC_CALI_SCHEME_CURVE_FITTING_SUPPORTED
        adc_cali_delete_scheme_curve_fitting(g_cali_handle);
#elif ADC_CALI_SCHEME_LINE_FITTING_SUPPORTED
        adc_cali_delete_scheme_line_fitting(g_cali_handle);
#endif
        g_cali_handle = nullptr;
        g_cali_enabled = false;
    }
}
