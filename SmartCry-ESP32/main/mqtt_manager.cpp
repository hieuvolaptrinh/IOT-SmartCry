/**
 * @file mqtt_manager.cpp
 * @brief Hiện thực module MQTT Client truyền dữ liệu cảnh báo khóc cho SmartCry.
 */

#include "mqtt_manager.h"
#include "wifi_manager.h"

#include <string.h>
#include <stdio.h>
#include <time.h>
#include "esp_log.h"
#include "mqtt_client.h"
#include "cJSON.h"

static const char *TAG = "MQTT_MGR";

static esp_mqtt_client_handle_t s_mqtt_client = NULL;
static bool s_is_connected = false;
static char s_device_id[64] = "SmartCry-01";
static mqtt_wifi_config_callback_t s_wifi_config_cb = NULL;
static int s_msg_id_counter = 0;

void mqtt_manager_set_wifi_config_callback(mqtt_wifi_config_callback_t cb)
{
    s_wifi_config_cb = cb;
}

void mqtt_manager_publish_wifi_result(const char *request_id, const char *ip,
                                      const char *error)
{
    if (!s_mqtt_client || !request_id || !*request_id) return;

    cJSON *result = cJSON_CreateObject();
    if (!result) return;
    cJSON_AddStringToObject(result, "request_id", request_id);
    cJSON_AddBoolToObject(result, "success", error == nullptr);
    cJSON_AddStringToObject(result, error ? "error" : "ip", error ? error : ip);
    char *payload = cJSON_PrintUnformatted(result);
    cJSON_Delete(result);
    if (!payload) return;

    char topic[128];
    snprintf(topic, sizeof(topic), "smartcry/%s/config/result", s_device_id);
    if (esp_mqtt_client_enqueue(s_mqtt_client, topic, payload, 0, 1, 0, true) < 0)
    {
        ESP_LOGW(TAG, "Không thể đưa phản hồi cấu hình Wi-Fi vào hàng đợi MQTT");
    }
    free(payload);
}

/**
 * @brief Xử lý các sự kiện MQTT từ ESP-IDF.
 */
static void mqtt_event_handler(void *handler_args, esp_event_base_t base,
                               int32_t event_id, void *event_data)
{
    esp_mqtt_event_handle_t event = (esp_mqtt_event_handle_t)event_data;

    switch ((esp_mqtt_event_id_t)event_id)
    {
    case MQTT_EVENT_CONNECTED:
    {
        s_is_connected = true;
        ESP_LOGI(TAG, "==========================================");
        ESP_LOGI(TAG, " Đã kết nối MQTT Broker Cloud thành công!");
        ESP_LOGI(TAG, " Thiết bị: %s", s_device_id);
        ESP_LOGI(TAG, "==========================================");

        // Lắng nghe lệnh cấu hình Wi-Fi từ xa từ Mobile App
        char config_topic[128];
        snprintf(config_topic, sizeof(config_topic), "smartcry/%s/config", s_device_id);
        esp_mqtt_client_subscribe(s_mqtt_client, config_topic, 1);
        ESP_LOGI(TAG, "Đã đăng ký nhận lệnh cấu hình tại: %s", config_topic);
        wifi_manager_on_mqtt_connected();

        // Gửi bản tin trạng thái online ngay lập tức lên Cloud
        mqtt_manager_publish_status(0, 0);
        break;
    }

    case MQTT_EVENT_DATA:
    {
        char topic[128];
        snprintf(topic, sizeof(topic), "smartcry/%s/config", s_device_id);
        if (event->retain || !event->topic || event->topic_len != strlen(topic) ||
            memcmp(event->topic, topic, event->topic_len) != 0 ||
            event->data_len <= 0 || event->data_len != event->total_data_len) break;

        cJSON *root = cJSON_ParseWithLength(event->data, event->data_len);
        if (!root) break;
        const char *request_id = cJSON_GetStringValue(cJSON_GetObjectItemCaseSensitive(root, "request_id"));
        const char *ssid = cJSON_GetStringValue(cJSON_GetObjectItemCaseSensitive(root, "ssid"));
        const char *password = cJSON_GetStringValue(cJSON_GetObjectItemCaseSensitive(root, "pass"));
        if (s_wifi_config_cb) s_wifi_config_cb(ssid, password, request_id);
        cJSON_Delete(root);
        break;
    }

    case MQTT_EVENT_DISCONNECTED:
        s_is_connected = false;
        ESP_LOGW(TAG, "Mất kết nối MQTT Broker, hệ thống sẽ tự động kết nối lại...");
        break;

    case MQTT_EVENT_PUBLISHED:
        ESP_LOGD(TAG, "Gói tin MQTT msg_id=%d đã gửi thành công", event->msg_id);
        break;

    case MQTT_EVENT_ERROR:
        ESP_LOGE(TAG, "Lỗi kết nối MQTT");
        break;

    default:
        break;
    }
}

bool mqtt_manager_init(const char *device_id, const char *broker_uri)
{
    if (s_mqtt_client) return true;

    if (device_id && strlen(device_id) > 0)
    {
        strncpy(s_device_id, device_id, sizeof(s_device_id) - 1);
    }

    const char *uri = (broker_uri && strlen(broker_uri) > 0) ? broker_uri : DEFAULT_MQTT_BROKER_URI;

    esp_mqtt_client_config_t mqtt_cfg = {};
    mqtt_cfg.broker.address.uri = uri;
    mqtt_cfg.credentials.client_id = s_device_id;

    ESP_LOGI(TAG, "Đang khởi tạo MQTT Client tới: %s (Client ID: %s)...", uri, s_device_id);

    s_mqtt_client = esp_mqtt_client_init(&mqtt_cfg);
    if (!s_mqtt_client)
    {
        ESP_LOGE(TAG, "Lỗi khởi tạo esp_mqtt_client_init");
        return false;
    }

    esp_mqtt_client_register_event(s_mqtt_client, (esp_mqtt_event_id_t)ESP_EVENT_ANY_ID,
                                   mqtt_event_handler, NULL);

    esp_err_t err = esp_mqtt_client_start(s_mqtt_client);
    if (err != ESP_OK)
    {
        ESP_LOGE(TAG, "Lỗi khởi động esp_mqtt_client_start: %s", esp_err_to_name(err));
        esp_mqtt_client_destroy(s_mqtt_client);
        s_mqtt_client = NULL;
        return false;
    }

    return true;
}

bool mqtt_manager_is_connected(void)
{
    return s_is_connected;
}

bool mqtt_manager_publish_cry_event(const char *reason, float confidence,
                                    uint32_t battery_mv, uint8_t battery_pct)
{
    if (!s_mqtt_client || !s_is_connected)
    {
        ESP_LOGW(TAG, "Chưa kết nối MQTT, bỏ qua gói tin cảnh báo");
        return false;
    }

    char topic[128];
    snprintf(topic, sizeof(topic), "smartcry/%s/events", s_device_id);

    // Đóng gói JSON
    cJSON *root = cJSON_CreateObject();
    if (!root) return false;

    char event_id_str[64];
    snprintf(event_id_str, sizeof(event_id_str), "cry-%ld-%d", (long)time(NULL), ++s_msg_id_counter);

    cJSON_AddStringToObject(root, "source_event_id", event_id_str);
    cJSON_AddStringToObject(root, "device_id", s_device_id);
    cJSON_AddBoolToObject(root, "is_cry", true);
    cJSON_AddStringToObject(root, "reason", reason ? reason : "other");
    cJSON_AddNumberToObject(root, "confidence", (double)confidence);
    cJSON_AddNumberToObject(root, "battery_mv", battery_mv);
    cJSON_AddNumberToObject(root, "battery_pct", battery_pct);
    cJSON_AddNumberToObject(root, "timestamp", (double)time(NULL));

    char *json_str = cJSON_PrintUnformatted(root);
    cJSON_Delete(root);

    if (!json_str) return false;

    int msg_id = esp_mqtt_client_publish(s_mqtt_client, topic, json_str, 0, 1, 0);
    ESP_LOGI(TAG, "-> [MQTT BẮN TIN] Topic: '%s' | Lý do: '%s' (%.1f%%) | msg_id=%d",
             topic, reason, confidence * 100.0f, msg_id);

    free(json_str);
    return (msg_id >= 0);
}

bool mqtt_manager_publish_status(uint32_t battery_mv, uint8_t battery_pct)
{
    if (!s_mqtt_client || !s_is_connected)
    {
        return false;
    }

    char topic[128];
    snprintf(topic, sizeof(topic), "smartcry/%s/status", s_device_id);

    cJSON *root = cJSON_CreateObject();
    if (!root) return false;

    cJSON_AddStringToObject(root, "device_id", s_device_id);
    cJSON_AddBoolToObject(root, "online", true);
    cJSON_AddStringToObject(root, "ip", wifi_manager_get_ip());
    cJSON_AddNumberToObject(root, "battery_mv", battery_mv);
    cJSON_AddNumberToObject(root, "battery_pct", battery_pct);
    cJSON_AddNumberToObject(root, "timestamp", (double)time(NULL));

    char *json_str = cJSON_PrintUnformatted(root);
    cJSON_Delete(root);

    if (!json_str) return false;

    int msg_id = esp_mqtt_client_publish(s_mqtt_client, topic, json_str, 0, 0, 0);
    free(json_str);
    return (msg_id >= 0);
}

void mqtt_manager_stop(void)
{
    if (s_mqtt_client)
    {
        esp_mqtt_client_stop(s_mqtt_client);
        esp_mqtt_client_destroy(s_mqtt_client);
        s_mqtt_client = NULL;
        s_is_connected = false;
    }
}
