/**
 * @file ble_manager.h
 * @brief Quản lý BLE Server cho SmartCry - Kết nối trực tiếp với App qua Bluetooth
 * 
 * Module này thay thế WiFi/MQTT bằng Bluetooth Low Energy để:
 * - Kết nối nhanh hơn (5 giây vs 30-40 giây)
 * - Tiết kiệm pin hơn (giảm 60-70% tiêu thụ)
 * - Đơn giản hơn (không cần nhập mật khẩu WiFi)
 * - Hoạt động offline hoàn toàn
 */

#pragma once

#include <stdbool.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/**
 * @brief Khởi tạo BLE Server cho SmartCry
 * @return true nếu khởi tạo thành công
 */
bool ble_manager_init(void);

/**
 * @brief Gửi thông báo tiếng khóc qua BLE Notify
 * @param reason Lý do khóc ("hungry", "belly_pain", "tired_discomfort", "lonely_scared")
 * @param confidence Độ tin cậy AI (0.0 - 1.0)
 * @param battery_mv Điện áp pin (mV)
 * @param battery_pct % pin (0-100)
 * @return true nếu gửi thành công
 */
bool ble_manager_notify_cry_event(
    const char *reason,
    float confidence,
    uint32_t battery_mv,
    uint8_t battery_pct
);

/**
 * @brief Gửi trạng thái thiết bị (pin, uptime, RSSI) qua BLE
 * @param battery_mv Điện áp pin (mV)
 * @param battery_pct % pin (0-100)
 * @return true nếu gửi thành công
 */
bool ble_manager_notify_status(
    uint32_t battery_mv,
    uint8_t battery_pct
);

/**
 * @brief Kiểm tra có App nào đang kết nối không
 * @return true nếu có client connected
 */
bool ble_manager_is_connected(void);

/**
 * @brief Dừng BLE Server và giải phóng tài nguyên
 */
void ble_manager_stop(void);

#ifdef __cplusplus
}
#endif
