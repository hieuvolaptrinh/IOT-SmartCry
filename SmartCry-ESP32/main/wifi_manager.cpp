/**
 * @file wifi_manager.cpp
 * @brief Hiện thực module quản lý Wi-Fi và lưu cấu hình NVS cho SmartCry chuẩn ESP-IDF.
 */

#include "wifi_manager.h"
#include "wifi_config.h"

#include <string.h>
#include "esp_log.h"
#include "esp_wifi.h"
#include "esp_event.h"
#include "esp_netif.h"
#include "nvs_flash.h"
#include "nvs.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"

static const char *TAG = "WIFI_MGR";

// Tên namespace lưu trong NVS
static const char *NVS_NAMESPACE = "smartcry_wifi";
static const char *NVS_KEY_SSID = "ssid";
static const char *NVS_KEY_PASS = "pass";

// Trạng thái cục bộ
static bool s_is_connected = false;
static bool s_is_connecting = false;
static char s_ip_address[32] = "0.0.0.0";
static wifi_status_callback_t s_status_callback = NULL;
static esp_netif_t *s_sta_netif = NULL;
static int s_retry_count = 0;
static const int MAX_RETRY_COUNT = 15;

/**
 * @brief Xử lý các sự kiện Wi-Fi và IP từ ESP-IDF event loop.
 */
static void wifi_event_handler(void *arg, esp_event_base_t event_base,
                               int32_t event_id, void *event_data)
{
    if (event_base == WIFI_EVENT && event_id == WIFI_EVENT_STA_START)
    {
        ESP_LOGI(TAG, "Wi-Fi Station sẵn sàng, đang bắt đầu kết nối...");
        s_is_connecting = true;
        esp_wifi_connect();
    }
    else if (event_base == WIFI_EVENT && event_id == WIFI_EVENT_STA_CONNECTED)
    {
        ESP_LOGI(TAG, "Đã bắt được sóng Wi-Fi AP, đang xin cấp phát IP (DHCP)...");
    }
    else if (event_base == WIFI_EVENT && event_id == WIFI_EVENT_STA_DISCONNECTED)
    {
        wifi_event_sta_disconnected_t *disconn = (wifi_event_sta_disconnected_t *)event_data;
        s_is_connected = false;
        s_is_connecting = false;
        strncpy(s_ip_address, "0.0.0.0", sizeof(s_ip_address));

        if (s_status_callback)
        {
            s_status_callback(false, s_ip_address);
        }

        s_retry_count++;
        ESP_LOGW(TAG, "Wi-Fi ngắt kết nối (mã lý do: %d), đang thử kết nối lại lần %d/%d...",
                 disconn ? disconn->reason : 0, s_retry_count, MAX_RETRY_COUNT);

        if (s_retry_count <= MAX_RETRY_COUNT)
        {
            s_is_connecting = true;
            esp_wifi_connect();
        }
        else
        {
            ESP_LOGE(TAG, "Đã thử kết nối lại %d lần không thành công. Dừng thử lại.", MAX_RETRY_COUNT);
        }
    }
    else if (event_base == IP_EVENT && event_id == IP_EVENT_STA_GOT_IP)
    {
        ip_event_got_ip_t *event = (ip_event_got_ip_t *)event_data;
        snprintf(s_ip_address, sizeof(s_ip_address), IPSTR, IP2STR(&event->ip_info.ip));
        s_is_connected = true;
        s_is_connecting = false;
        s_retry_count = 0;

        ESP_LOGI(TAG, "==================================================");
        ESP_LOGI(TAG, " Wi-Fi kết nối thành công!");
        ESP_LOGI(TAG, " Địa chỉ IP của SmartCry: %s", s_ip_address);
        ESP_LOGI(TAG, "==================================================");

        if (s_status_callback)
        {
            s_status_callback(true, s_ip_address);
        }
    }
}

bool wifi_manager_save_credentials(const char *ssid, const char *password)
{
    if (!ssid || strlen(ssid) == 0)
    {
        return false;
    }

    nvs_handle_t handle;
    esp_err_t err = nvs_open(NVS_NAMESPACE, NVS_READWRITE, &handle);
    if (err != ESP_OK)
    {
        return false;
    }

    err = nvs_set_str(handle, NVS_KEY_SSID, ssid);
    if (err == ESP_OK)
    {
        err = nvs_set_str(handle, NVS_KEY_PASS, password ? password : "");
    }

    if (err == ESP_OK)
    {
        nvs_commit(handle);
        ESP_LOGI(TAG, "Đã lưu thông tin Wi-Fi vào NVS: SSID='%s'", ssid);
    }

    nvs_close(handle);
    return (err == ESP_OK);
}

bool wifi_manager_load_credentials(char *ssid_out, size_t ssid_len, char *pass_out, size_t pass_len)
{
    if (!ssid_out || !pass_out)
    {
        return false;
    }

    nvs_handle_t handle;
    esp_err_t err = nvs_open(NVS_NAMESPACE, NVS_READONLY, &handle);
    if (err != ESP_OK)
    {
        return false;
    }

    err = nvs_get_str(handle, NVS_KEY_SSID, ssid_out, &ssid_len);
    if (err == ESP_OK)
    {
        err = nvs_get_str(handle, NVS_KEY_PASS, pass_out, &pass_len);
    }

    nvs_close(handle);
    return (err == ESP_OK && strlen(ssid_out) > 0);
}

void wifi_manager_erase_credentials(void)
{
    nvs_handle_t handle;
    if (nvs_open(NVS_NAMESPACE, NVS_READWRITE, &handle) == ESP_OK)
    {
        nvs_erase_all(handle);
        nvs_commit(handle);
        nvs_close(handle);
        ESP_LOGI(TAG, "Đã xóa cấu hình Wi-Fi trong NVS");
    }
}

bool wifi_manager_connect(const char *ssid, const char *password)
{
    if (!ssid || strlen(ssid) == 0)
    {
        ESP_LOGE(TAG, "SSID trống, không thể kết nối!");
        return false;
    }

    wifi_config_t wifi_config = {};
    strncpy((char *)wifi_config.sta.ssid, ssid, sizeof(wifi_config.sta.ssid) - 1);
    if (password && strlen(password) > 0)
    {
        strncpy((char *)wifi_config.sta.password, password, sizeof(wifi_config.sta.password) - 1);
    }
    wifi_config.sta.threshold.authmode = WIFI_AUTH_OPEN;
    wifi_config.sta.pmf_cfg.capable = true;
    wifi_config.sta.pmf_cfg.required = false;
    wifi_config.sta.scan_method = WIFI_FAST_SCAN;
    wifi_config.sta.sort_method = WIFI_CONNECT_AP_BY_SIGNAL;

    ESP_LOGI(TAG, "Đang cấu hình Wi-Fi mới: '%s'...", ssid);
    s_retry_count = 0;
    s_is_connecting = true;

    esp_wifi_disconnect();
    esp_wifi_set_config(WIFI_IF_STA, &wifi_config);
    esp_err_t err = esp_wifi_connect();

    if (err == ESP_OK)
    {
        wifi_manager_save_credentials(ssid, password);
    }

    return (err == ESP_OK);
}

bool wifi_manager_init(wifi_status_callback_t callback)
{
    s_status_callback = callback;

    // 1. Khởi tạo NVS Flash
    esp_err_t ret = nvs_flash_init();
    if (ret == ESP_ERR_NVS_NO_FREE_PAGES || ret == ESP_ERR_NVS_NEW_VERSION_FOUND)
    {
        ESP_LOGW(TAG, "NVS phân vùng cần xóa và khởi tạo lại...");
        nvs_flash_erase();
        ret = nvs_flash_init();
    }
    if (ret != ESP_OK)
    {
        ESP_LOGE(TAG, "Lỗi khởi tạo NVS Flash: %s", esp_err_to_name(ret));
        return false;
    }

    // 2. Khởi tạo TCP/IP Stack & Event loop
    esp_netif_init();
    esp_event_loop_create_default();
    s_sta_netif = esp_netif_create_default_wifi_sta();

    // 3. Khởi tạo Wi-Fi Driver
    wifi_init_config_t cfg = WIFI_INIT_CONFIG_DEFAULT();
    esp_wifi_init(&cfg);

    // Đăng ký event handler cho Wi-Fi và IP
    esp_event_handler_instance_register(WIFI_EVENT, ESP_EVENT_ANY_ID, &wifi_event_handler, NULL, NULL);
    esp_event_handler_instance_register(IP_EVENT, IP_EVENT_STA_GOT_IP, &wifi_event_handler, NULL, NULL);

    esp_wifi_set_mode(WIFI_MODE_STA);

    // 4. Xác định thông tin Wi-Fi (Ưu tiên: 1. NVS Flash, 2. wifi_config.h)
    char target_ssid[64] = {0};
    char target_pass[64] = {0};
    bool has_config = false;

    if (wifi_manager_load_credentials(target_ssid, sizeof(target_ssid), target_pass, sizeof(target_pass)))
    {
        ESP_LOGI(TAG, "Nạp cấu hình Wi-Fi đã lưu từ NVS: SSID='%s'", target_ssid);
        has_config = true;
    }
    else if (strlen(DEFAULT_WIFI_SSID) > 0)
    {
        strncpy(target_ssid, DEFAULT_WIFI_SSID, sizeof(target_ssid) - 1);
        strncpy(target_pass, DEFAULT_WIFI_PASSWORD, sizeof(target_pass) - 1);
        ESP_LOGI(TAG, "Nạp cấu hình Wi-Fi mặc định từ wifi_config.h: SSID='%s'", target_ssid);
        wifi_manager_save_credentials(target_ssid, target_pass);
        has_config = true;
    }

    if (has_config)
    {
        wifi_config_t wifi_config = {};
        strncpy((char *)wifi_config.sta.ssid, target_ssid, sizeof(wifi_config.sta.ssid) - 1);
        if (strlen(target_pass) > 0)
        {
            strncpy((char *)wifi_config.sta.password, target_pass, sizeof(wifi_config.sta.password) - 1);
        }
        wifi_config.sta.threshold.authmode = WIFI_AUTH_OPEN;
        wifi_config.sta.pmf_cfg.capable = true;
        wifi_config.sta.pmf_cfg.required = false;
        wifi_config.sta.scan_method = WIFI_FAST_SCAN;
        wifi_config.sta.sort_method = WIFI_CONNECT_AP_BY_SIGNAL;

        esp_wifi_set_config(WIFI_IF_STA, &wifi_config);
    }

    // 5. Khởi động Wi-Fi (Sẽ tự động kết nối nếu đã có config ở bước trên)
    esp_wifi_start();

    ESP_LOGI(TAG, "Khởi tạo Wi-Fi Manager hoàn tất!");
    return true;
}

bool wifi_manager_is_connected(void)
{
    return s_is_connected;
}

const char* wifi_manager_get_ip(void)
{
    return s_ip_address;
}
