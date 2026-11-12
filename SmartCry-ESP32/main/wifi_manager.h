/**
 * @file wifi_manager.h
 * @brief Quản lý kết nối Wi-Fi và lưu trữ cấu hình mạng vào NVS Flash cho SmartCry.
 * 
 * Module này chịu trách nhiệm:
 * - Khởi tạo Netif và Wi-Fi Driver ở chế độ Station (STA).
 * - Lưu và đọc thông tin Wi-Fi (SSID, Password) từ NVS Flash để tự động kết nối lại khi bật nguồn.
 * - Quản lý sự kiện kết nối/ngắt kết nối và tự động thử lại (reconnect).
 * - Cung cấp trạng thái kết nối và địa chỉ IP cho các module khác (MQTT, BLE).
 */

#pragma once

#include <stdbool.h>
#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

/**
 * @brief Định nghĩa kiểu hàm callback khi Wi-Fi có sự thay đổi trạng thái (kết nối thành công / ngắt kết nối).
 * @param connected true nếu đã có IP, false nếu bị ngắt kết nối.
 * @param ip_str Chuỗi địa chỉ IP (hoặc "" nếu mất kết nối).
 */
typedef void (*wifi_status_callback_t)(bool connected, const char *ip_str);
typedef void (*wifi_config_result_callback_t)(const char *request_id,
                                              const char *ip, const char *error);

/**
 * @brief Khởi tạo hệ thống mạng Wi-Fi và nạp cấu hình từ NVS (nếu có).
 * @param callback Hàm callback nhận thông báo trạng thái mạng (có thể truyền NULL).
 * @return true nếu khởi tạo thành công, false nếu thất bại.
 */
bool wifi_manager_init(wifi_status_callback_t callback, wifi_config_result_callback_t result_callback);

/**
 * @brief Xếp hàng lệnh đổi Wi-Fi. Chỉ lưu cấu hình sau khi nhận được IP.
 * @param ssid Tên mạng Wi-Fi.
 * @param password Mật khẩu Wi-Fi (hoặc chuỗi rỗng nếu mạng mở).
 * @return true nếu lệnh kết nối được gửi thành công.
 */
bool wifi_manager_connect(const char *ssid, const char *password, const char *request_id);

// Called by MQTT after the broker connection is established.
void wifi_manager_on_mqtt_connected(void);

/**
 * @brief Kiểm tra xem ESP32 hiện đã kết nối và nhận được địa chỉ IP hay chưa.
 * @return true nếu đã có IP, false nếu chưa.
 */
bool wifi_manager_is_connected(void);

/**
 * @brief Lấy địa chỉ IP hiện tại dưới dạng chuỗi (ví dụ: "192.168.1.50").
 * @return Con trỏ chuỗi IP tĩnh (hoặc "0.0.0.0" nếu chưa kết nối).
 */
const char* wifi_manager_get_ip(void);

/**
 * @brief Lưu thông tin Wi-Fi vào NVS Flash.
 * @param ssid Tên Wi-Fi.
 * @param password Mật khẩu Wi-Fi.
 * @return true nếu lưu thành công.
 */
bool wifi_manager_save_credentials(const char *ssid, const char *password);

/**
 * @brief Đọc thông tin Wi-Fi đã lưu từ NVS Flash.
 * @param ssid_out Bộ đệm nhận SSID.
 * @param ssid_len Kích thước bộ đệm SSID.
 * @param pass_out Bộ đệm nhận Password.
 * @param pass_len Kích thước bộ đệm Password.
 * @return true nếu đã từng lưu thông tin hợp lệ, false nếu chưa lưu.
 */
bool wifi_manager_load_credentials(char *ssid_out, size_t ssid_len, char *pass_out, size_t pass_len);

/**
 * @brief Xóa thông tin Wi-Fi đã lưu trong NVS (dùng khi cần khôi phục cài đặt gốc).
 */
void wifi_manager_erase_credentials(void);

#ifdef __cplusplus
}
#endif
