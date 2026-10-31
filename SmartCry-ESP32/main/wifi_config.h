/**
 * @file wifi_config.h
 * @brief Cấu hình Wi-Fi mặc định cho SmartCry.
 *
 * Nếu bạn muốn thiết bị tự động kết nối ngay lần đầu bật nguồn:
 * Điền tên Wi-Fi và mật khẩu của bạn vào 2 dòng dưới đây.
 * ESP32 sẽ tự động lưu thông tin này vào NVS Flash vĩnh viễn.
 */

#pragma once

// Tên Wi-Fi nhà bạn (hoặc điểm phát sóng Hotspot từ điện thoại)
#define DEFAULT_WIFI_SSID "K64/126 TDT"

// Mật khẩu Wi-Fi (để trống nếu mạng không có mật khẩu)
#define DEFAULT_WIFI_PASSWORD "12345678@"
