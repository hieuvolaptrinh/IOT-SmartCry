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
#include "esp_timer.h"
#include "nvs_flash.h"
#include "nvs.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"

static const char *TAG = "WIFI_MGR";

// Tên namespace lưu trong NVS
static const char *NVS_NAMESPACE = "smartcry_wifi";
static const char *NVS_KEY_SSID = "ssid";
static const char *NVS_KEY_PASS = "pass";
static const char *NVS_KEY_CREDENTIALS = "credentials";

// Trạng thái cục bộ
static bool s_is_connected = false;
static bool s_is_connecting = false;
static char s_ip_address[32] = "0.0.0.0";
static wifi_status_callback_t s_status_callback = NULL;
static esp_netif_t *s_sta_netif = NULL;
static int s_retry_count = 0;
static const int MAX_RETRY_COUNT = 15;
static constexpr int64_t CONFIG_TIMEOUT_US = 35 * 1000 * 1000;
ESP_EVENT_DEFINE_BASE(SMARTCRY_WIFI_CONFIG);
enum { CONFIG_REQUEST, CONFIG_TIMEOUT, CONFIG_MQTT_CONNECTED };

struct WifiCredentials {
    char ssid[33];
    char password[65];
};

struct WifiRequest {
    WifiCredentials credentials;
    char id[65];
};

static wifi_config_result_callback_t s_result_callback = nullptr;
static esp_timer_handle_t s_config_timer = nullptr;
static WifiRequest s_request = {};
static wifi_config_t s_previous_config = {};
static bool s_request_active = false;
static bool s_waiting_for_start = false;
static bool s_target_associated = false;
static int64_t s_request_deadline = 0;
static char s_last_request_id[65] = {};
static char s_last_result_ip[32] = {};
static const char *s_last_result_error = nullptr;

static wifi_config_t station_config(const char *ssid, const char *password)
{
    wifi_config_t config = {};
    memcpy(config.sta.ssid, ssid, strnlen(ssid, sizeof(config.sta.ssid)));
    if (password)
    {
        memcpy(config.sta.password, password, strnlen(password, sizeof(config.sta.password)));
    }
    config.sta.threshold.authmode = WIFI_AUTH_OPEN;
    config.sta.pmf_cfg.capable = true;
    config.sta.scan_method = WIFI_FAST_SCAN;
    config.sta.sort_method = WIFI_CONNECT_AP_BY_SIGNAL;
    return config;
}

static bool restart_station(wifi_config_t &config)
{
    s_waiting_for_start = true;
    s_target_associated = false;
    s_is_connected = false;
    s_retry_count = 0;
    strcpy(s_ip_address, "0.0.0.0");

    esp_err_t err = esp_wifi_stop();
    if (err == ESP_OK) err = esp_wifi_set_config(WIFI_IF_STA, &config);
    if (err == ESP_OK) err = esp_wifi_start();
    if (err != ESP_OK)
    {
        s_waiting_for_start = false;
        ESP_LOGE(TAG, "Không thể đổi cấu hình Wi-Fi: %s", esp_err_to_name(err));
    }
    return err == ESP_OK;
}

static void finish_wifi_request(const char *error)
{
    esp_timer_stop(s_config_timer);
    s_request_active = false;
    if (s_request.id[0] && s_result_callback)
    {
        strcpy(s_last_request_id, s_request.id);
        strcpy(s_last_result_ip, error ? "" : s_ip_address);
        s_last_result_error = error;
        s_result_callback(s_last_request_id, s_last_result_ip, error);
    }
    s_request = {};
    if (error && s_previous_config.sta.ssid[0])
    {
        ESP_LOGW(TAG, "Đổi Wi-Fi thất bại (%s), đang khôi phục mạng trước", error);
        restart_station(s_previous_config);
    }
}

static void config_timeout_callback(void *)
{
    esp_event_post(SMARTCRY_WIFI_CONFIG, CONFIG_TIMEOUT, nullptr, 0, portMAX_DELAY);
}

static void config_event_handler(void *, esp_event_base_t, int32_t event_id, void *data)
{
    if (event_id == CONFIG_TIMEOUT)
    {
        if (s_request_active && esp_timer_get_time() >= s_request_deadline)
        {
            finish_wifi_request(s_is_connected ? "mqtt_unavailable" : "wifi_failed");
        }
        return;
    }
    if (event_id == CONFIG_MQTT_CONNECTED)
    {
        if (s_request_active && s_target_associated && s_is_connected)
        {
            const auto &credentials = s_request.credentials;
            const bool saved = wifi_manager_save_credentials(credentials.ssid, credentials.password);
            finish_wifi_request(saved ? nullptr : "save_failed");
        }
        return;
    }

    const auto &request = *static_cast<const WifiRequest *>(data);
    if (request.id[0] && strcmp(request.id, s_last_request_id) == 0)
    {
        if (s_result_callback)
        {
            s_result_callback(request.id, s_last_result_ip, s_last_result_error);
        }
        return;
    }
    if (s_request_active || s_waiting_for_start)
    {
        if (request.id[0] && strcmp(request.id, s_request.id) != 0 && s_result_callback)
        {
            s_result_callback(request.id, nullptr, "busy");
        }
        return;
    }
    s_request_deadline = esp_timer_get_time() + CONFIG_TIMEOUT_US;
    if (esp_wifi_get_config(WIFI_IF_STA, &s_previous_config) != ESP_OK ||
        esp_timer_start_once(s_config_timer, CONFIG_TIMEOUT_US) != ESP_OK)
    {
        if (request.id[0] && s_result_callback)
        {
            s_result_callback(request.id, nullptr, "invalid_or_unavailable");
        }
        return;
    }

    s_request = request;
    s_request_active = true;
    ESP_LOGI(TAG, "Đang thử kết nối Wi-Fi mới: '%s'", request.credentials.ssid);
    wifi_config_t candidate = station_config(request.credentials.ssid, request.credentials.password);
    if (!restart_station(candidate)) finish_wifi_request("wifi_failed");
}

/**
 * @brief Xử lý các sự kiện Wi-Fi và IP từ ESP-IDF event loop.
 */
static void wifi_event_handler(void *arg, esp_event_base_t event_base,
                               int32_t event_id, void *event_data)
{
    if (event_base == WIFI_EVENT && event_id == WIFI_EVENT_STA_START)
    {
        s_waiting_for_start = false;
        ESP_LOGI(TAG, "Wi-Fi Station sẵn sàng, đang bắt đầu kết nối...");
        s_is_connecting = true;
        if (esp_wifi_connect() != ESP_OK && s_request_active) finish_wifi_request("wifi_failed");
    }
    else if (event_base == WIFI_EVENT && event_id == WIFI_EVENT_STA_CONNECTED)
    {
        const auto *connected = static_cast<const wifi_event_sta_connected_t *>(event_data);
        if (s_request_active && !s_waiting_for_start && connected)
        {
            const char *target_ssid = s_request.credentials.ssid;
            s_target_associated = connected->ssid_len == strlen(target_ssid) &&
                                  memcmp(connected->ssid, target_ssid, connected->ssid_len) == 0;
        }
        ESP_LOGI(TAG, "Đã bắt được sóng Wi-Fi AP, đang xin cấp phát IP (DHCP)...");
    }
    else if (event_base == WIFI_EVENT && event_id == WIFI_EVENT_STA_DISCONNECTED)
    {
        if (s_waiting_for_start) return;
        s_target_associated = false;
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
            if (s_request_active) finish_wifi_request("wifi_failed");
        }
    }
    else if (event_base == IP_EVENT && event_id == IP_EVENT_STA_GOT_IP)
    {
        ip_event_got_ip_t *event = (ip_event_got_ip_t *)event_data;
        if (s_waiting_for_start || event->esp_netif != s_sta_netif ||
            event->ip_info.ip.addr == 0 || (s_request_active && !s_target_associated)) return;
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
    WifiCredentials credentials = {};
    if (!ssid || !*ssid || strlen(ssid) >= sizeof(credentials.ssid) ||
        (password && strlen(password) >= sizeof(credentials.password)))
    {
        return false;
    }

    nvs_handle_t handle;
    esp_err_t err = nvs_open(NVS_NAMESPACE, NVS_READWRITE, &handle);
    if (err != ESP_OK)
    {
        return false;
    }

    strcpy(credentials.ssid, ssid);
    if (password) strcpy(credentials.password, password);
    err = nvs_set_blob(handle, NVS_KEY_CREDENTIALS, &credentials, sizeof(credentials));
    if (err == ESP_OK)
    {
        err = nvs_commit(handle);
        if (err == ESP_OK) ESP_LOGI(TAG, "Đã lưu thông tin Wi-Fi vào NVS: SSID='%s'", ssid);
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

    WifiCredentials credentials = {};
    size_t stored_size = sizeof(credentials);
    err = nvs_get_blob(handle, NVS_KEY_CREDENTIALS, &credentials, &stored_size);
    if (err == ESP_OK && stored_size == sizeof(credentials) &&
        strnlen(credentials.ssid, sizeof(credentials.ssid)) < sizeof(credentials.ssid) &&
        strnlen(credentials.password, sizeof(credentials.password)) < sizeof(credentials.password) &&
        strlen(credentials.ssid) < ssid_len && strlen(credentials.password) < pass_len)
    {
        strcpy(ssid_out, credentials.ssid);
        strcpy(pass_out, credentials.password);
    }
    else
    {
        err = nvs_get_str(handle, NVS_KEY_SSID, ssid_out, &ssid_len);
        if (err == ESP_OK) err = nvs_get_str(handle, NVS_KEY_PASS, pass_out, &pass_len);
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

bool wifi_manager_connect(const char *ssid, const char *password, const char *request_id)
{
    WifiRequest request = {};
    if (!ssid || !*ssid || strlen(ssid) >= sizeof(request.credentials.ssid) ||
        (password && strlen(password) >= sizeof(request.credentials.password)) ||
        (request_id && strlen(request_id) >= sizeof(request.id))) return false;

    strcpy(request.credentials.ssid, ssid);
    if (password) strcpy(request.credentials.password, password);
    if (request_id) strcpy(request.id, request_id);
    return esp_event_post(SMARTCRY_WIFI_CONFIG, CONFIG_REQUEST, &request, sizeof(request), 0) == ESP_OK;
}

void wifi_manager_on_mqtt_connected(void)
{
    esp_event_post(SMARTCRY_WIFI_CONFIG, CONFIG_MQTT_CONNECTED, nullptr, 0, 0);
}

bool wifi_manager_init(wifi_status_callback_t callback, wifi_config_result_callback_t result_callback)
{
    s_status_callback = callback;
    s_result_callback = result_callback;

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
    if (esp_wifi_init(&cfg) != ESP_OK || esp_wifi_set_storage(WIFI_STORAGE_RAM) != ESP_OK)
    {
        return false;
    }

    esp_timer_create_args_t timer_args = {};
    timer_args.callback = config_timeout_callback;
    timer_args.name = "wifi_config";
    if (esp_timer_create(&timer_args, &s_config_timer) != ESP_OK ||
        esp_event_handler_register(SMARTCRY_WIFI_CONFIG, ESP_EVENT_ANY_ID, config_event_handler, nullptr) != ESP_OK)
    {
        return false;
    }

    // Đăng ký event handler cho Wi-Fi và IP
    esp_event_handler_instance_register(WIFI_EVENT, ESP_EVENT_ANY_ID, &wifi_event_handler, NULL, NULL);
    esp_event_handler_instance_register(IP_EVENT, IP_EVENT_STA_GOT_IP, &wifi_event_handler, NULL, NULL);

    esp_wifi_set_mode(WIFI_MODE_STA);

    // 4. Xác định thông tin Wi-Fi (Ưu tiên: 1. NVS Flash, 2. wifi_config.h)
    char target_ssid[64] = {0};
    char target_pass[65] = {0};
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
        wifi_config_t wifi_config = station_config(target_ssid, target_pass);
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
