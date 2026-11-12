/**
 * @file mqtt_manager.h
 * @brief Quản lý kết nối MQTT và truyền phát dữ liệu cảnh báo tiếng khóc lên Cloud cho SmartCry.
 * 
 * Module này chịu trách nhiệm:
 * - Khởi tạo kết nối MQTT Client tới Broker (mặc định: broker.emqx.io hoặc broker.hivemq.com).
 * - Đóng gói dữ liệu cảnh báo thời gian thực (JSON) gồm: trạng thái khóc, nguyên nhân (đói, đau bụng...), 
 *   độ tin cậy %, mức pin và gửi lên topic của thiết bị.
 * - Tự động kết nối lại khi có mạng Wi-Fi.
 */

#pragma once

#include <stdbool.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

// Broker MQTT mặc định (Miễn phí, tốc độ cao, độ trễ thấp)
#define DEFAULT_MQTT_BROKER_URI "mqtt://broker.emqx.io:1883"

/**
 * @brief Khởi tạo MQTT client với ID thiết bị và địa chỉ Broker.
 * @param device_id Chuỗi định danh thiết bị (ví dụ: "SmartCry-01" hoặc địa chỉ MAC).
 * @param broker_uri Đường dẫn Broker (truyền NULL để dùng DEFAULT_MQTT_BROKER_URI).
 * @return true nếu khởi tạo thành công.
 */
bool mqtt_manager_init(const char *device_id, const char *broker_uri);

/**
 * @brief Kiểm tra xem MQTT Client đã kết nối thành công tới Broker hay chưa.
 * @return true nếu đã kết nối, false nếu chưa.
 */
bool mqtt_manager_is_connected(void);

/**
 * @brief Gửi gói tin cảnh báo tiếng khóc lên topic "smartcry/{device_id}/events".
 * @param reason Tên nguyên nhân (ví dụ: "hungry", "belly_pain", "tired"...).
 * @param confidence Độ tin cậy của mô hình AI (từ 0.0 đến 1.0).
 * @param battery_mv Điện áp pin hiện tại (mV).
 * @param battery_pct Phần trăm pin (0 - 100%).
 * @return true nếu gói tin được gửi thành công.
 */
bool mqtt_manager_publish_cry_event(const char *reason, float confidence,
                                    uint32_t battery_mv, uint8_t battery_pct);

/**
 * @brief Gửi thông tin trạng thái hoạt động và mức pin định kỳ lên "smartcry/{device_id}/status".
 * @param battery_mv Điện áp pin hiện tại (mV).
 * @param battery_pct Phần trăm pin (0 - 100%).
 * @return true nếu gửi thành công.
 */
bool mqtt_manager_publish_status(uint32_t battery_mv, uint8_t battery_pct);

/**
 * @brief Định nghĩa hàm callback khi nhận được lệnh cấu hình Wi-Fi mới từ App Mobile qua MQTT.
 * @param ssid Tên Wi-Fi mới.
 * @param password Mật khẩu Wi-Fi mới.
 */
typedef void (*mqtt_wifi_config_callback_t)(const char *ssid, const char *password,
                                           const char *request_id);

/**
 * @brief Đăng ký hàm nhận lệnh đổi Wi-Fi từ xa qua MQTT.
 */
void mqtt_manager_set_wifi_config_callback(mqtt_wifi_config_callback_t cb);

// Queue a provisioning result even while MQTT is reconnecting.
void mqtt_manager_publish_wifi_result(const char *request_id, const char *ip,
                                      const char *error);

/**
 * @brief Dừng MQTT Client và giải phóng tài nguyên.
 */
void mqtt_manager_stop(void);

#ifdef __cplusplus
}
#endif
