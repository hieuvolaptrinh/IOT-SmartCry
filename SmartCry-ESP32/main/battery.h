#pragma once

#include <stdbool.h>
#include <stdint.h>
#include "esp_adc/adc_oneshot.h"

#ifdef __cplusplus
extern "C" {
#endif

/**
 * Cấu hình hệ thống giám sát pin (Battery Monitor Configuration).
 */
typedef struct {
    adc_unit_t adc_unit;                    ///< ADC Unit (mặc định ADC_UNIT_1)
    adc_channel_t adc_channel;              ///< ADC Channel (mặc định ADC_CHANNEL_0 - GPIO 1 trên ESP32-S3)
    adc_atten_t adc_atten;                  ///< Suy hao ADC (mặc định ADC_ATTEN_DB_12 cho dải 0-3.3V)
    float divider_ratio;                    ///< Tỉ lệ phân áp (ví dụ 2.0 cho mạch 2 điện trở bằng nhau: R1=100k, R2=100k)
    uint32_t low_voltage_threshold_mv;      ///< Ngưỡng pin yếu cần cảnh báo (mV), mặc định 3450 mV (~15%)
    uint32_t critical_voltage_threshold_mv; ///< Ngưỡng cạn pin (mV), mặc định 3200 mV (0%)
    uint32_t check_interval_ms;             ///< Chu kỳ kiểm tra điện áp (ms), mặc định 5000 ms
    uint32_t alert_cooldown_sec;            ///< Thời gian giãn cách giữa các lần phát loa cảnh báo (giây), mặc định 60s
    bool auto_alarm_enabled;                ///< Tự động kích hoạt loa phát chuông báo khi pin yếu
} battery_config_t;

/**
 * Trả về cấu hình mặc định cho việc giám sát pin 1S LiPo/Li-ion.
 */
battery_config_t battery_get_default_config(void);

/**
 * Khởi tạo driver ADC và task giám sát pin tự động.
 * @param config Con trỏ tới struct cấu hình, truyền NULL để dùng cấu hình mặc định.
 * @return true nếu khởi tạo thành công, false nếu lỗi.
 */
bool battery_init(const battery_config_t *config);

/**
 * Lấy điện áp pin hiện tại (đã qua lọc nhiễu trung bình trượt).
 * @return Điện áp pin tính bằng mili-Volt (mV).
 */
uint32_t battery_get_voltage_mv(void);

/**
 * Lấy phần trăm pin còn lại (0 - 100%).
 * @return Phần trăm pin ước tính theo đường đặc tính xả pin LiPo/Li-ion.
 */
uint8_t battery_get_percentage(void);

/**
 * Kiểm tra trạng thái pin có đang ở mức yếu hay không.
 * @return true nếu pin < low_voltage_threshold_mv, false nếu pin bình thường.
 */
bool battery_is_low(void);

/**
 * Kích hoạt ngay lập tức âm thanh thông báo pin yếu qua loa (nếu hệ thống alarm sẵn sàng).
 */
void battery_trigger_alert_now(void);

/**
 * Dừng task giám sát pin và giải phóng tài nguyên ADC.
 */
void battery_stop(void);

#ifdef __cplusplus
}
#endif
