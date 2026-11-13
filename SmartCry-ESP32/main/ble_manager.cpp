/**
 * @file ble_manager.cpp
 * @brief Hiện thực BLE GATT Server cho SmartCry
 */

#include "ble_manager.h"
#include <string.h>
#include <stdio.h>
#include <time.h>
#include "esp_log.h"
#include "esp_bt.h"
#include "esp_gap_ble_api.h"
#include "esp_gatts_api.h"
#include "esp_bt_main.h"
#include "esp_gatt_common_api.h"
#include "esp_timer.h"
#include "nvs_flash.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "cJSON.h"
#include "alarm.h"

static const char *TAG = "BLE_MGR";

// ============================================================================
// BLE Service & Characteristic UUIDs
// ============================================================================
// Service: Environmental Sensing (0x181A)
#define SMARTCRY_SERVICE_UUID        0x181A

// Characteristics
#define CRY_EVENT_CHAR_UUID          0x2A6E  // Temperature (repurposed for cry events)
#define DEVICE_STATUS_CHAR_UUID      0x2A19  // Battery Level
#define DEVICE_CONTROL_CHAR_UUID     0x2A3D  // String (repurposed for control commands)

// Device name visible when scanning
#define DEVICE_NAME                  "SmartCry-01"

// GATT
#define GATTS_NUM_HANDLES            15
#define PROFILE_APP_IDX              0

// ============================================================================
// Global state
// ============================================================================
static bool s_is_connected = false;
static uint16_t s_conn_id = 0;
static esp_gatt_if_t s_gatts_if = ESP_GATT_IF_NONE;
static uint16_t s_service_handle = 0;
static uint16_t s_cry_event_handle = 0;
static uint16_t s_status_handle = 0;
static uint16_t s_control_handle = 0;
static bool s_cry_notify_enabled = false;
static bool s_status_notify_enabled = false;
static int s_event_counter = 0;
static esp_bd_addr_t s_remote_bda;

// ============================================================================
// BLE Advertising Configuration
// ============================================================================
static uint8_t s_adv_config_done = 0;
#define ADV_CONFIG_FLAG      (1 << 0)
#define SCAN_RSP_CONFIG_FLAG (1 << 1)

// 128-bit UUID cho Service 0x181A (Environmental Sensing)
static uint8_t s_service_uuid128[16] = {
    0xfb, 0x34, 0x9b, 0x5f, 0x80, 0x00, 0x00, 0x80,
    0x00, 0x10, 0x00, 0x00, 0x1a, 0x18, 0x00, 0x00
};

// Gói Advertising chính: chứa Cờ và Tên thiết bị (luôn phát ra đầu tiên)
static esp_ble_adv_data_t s_adv_data = {
    .set_scan_rsp = false,
    .include_name = true,
    .include_txpower = false,
    .min_interval = 0,
    .max_interval = 0,
    .appearance = 0x00,
    .manufacturer_len = 0,
    .p_manufacturer_data = NULL,
    .service_data_len = 0,
    .p_service_data = NULL,
    .service_uuid_len = 0,
    .p_service_uuid = NULL,
    .flag = (ESP_BLE_ADV_FLAG_GEN_DISC | ESP_BLE_ADV_FLAG_BREDR_NOT_SPT),
};

// Gói Scan Response: chứa Tên và Service UUID 128-bit
static esp_ble_adv_data_t s_scan_rsp_data = {
    .set_scan_rsp = true,
    .include_name = true,
    .include_txpower = true,
    .min_interval = 0,
    .max_interval = 0,
    .appearance = 0x00,
    .manufacturer_len = 0,
    .p_manufacturer_data = NULL,
    .service_data_len = 0,
    .p_service_data = NULL,
    .service_uuid_len = sizeof(s_service_uuid128),
    .p_service_uuid = s_service_uuid128,
    .flag = (ESP_BLE_ADV_FLAG_GEN_DISC | ESP_BLE_ADV_FLAG_BREDR_NOT_SPT),
};

static esp_ble_adv_params_t s_adv_params = {
    .adv_int_min = 0x20,  // 20ms
    .adv_int_max = 0x40,  // 40ms
    .adv_type = ADV_TYPE_IND,
    .own_addr_type = BLE_ADDR_TYPE_PUBLIC,
    .peer_addr = {0, 0, 0, 0, 0, 0},
    .peer_addr_type = BLE_ADDR_TYPE_PUBLIC,
    .channel_map = ADV_CHNL_ALL,
    .adv_filter_policy = ADV_FILTER_ALLOW_SCAN_ANY_CON_ANY,
};

// ============================================================================
// Helper: Handle Control Commands from App
// ============================================================================
static void handle_control_command(const uint8_t *data, uint16_t len)
{
    if (!data || len == 0) return;
    
    char *cmd_str = (char *)malloc(len + 1);
    if (!cmd_str) return;
    
    memcpy(cmd_str, data, len);
    cmd_str[len] = '\0';
    
    cJSON *root = cJSON_Parse(cmd_str);
    free(cmd_str);
    
    if (!root) return;
    
    const char *cmd = cJSON_GetStringValue(cJSON_GetObjectItem(root, "cmd"));
    if (cmd) {
        if (strcmp(cmd, "test_speaker") == 0 || strcmp(cmd, "test_cry") == 0) {
            ESP_LOGI(TAG, "📱 Nhận lệnh TEST LOA từ App -> Phát chuông qua loa MAX98357A");
            alarm_set_volume(100);
            bool ok = alarm_trigger(ALARM_CRY_DETECTED);
            ESP_LOGI(TAG, "🔊 alarm_trigger result: %s", ok ? "OK" : "FAILED");
            ble_manager_notify_cry_event("cry", 0.95f, 4000, 95);
        } else if (strcmp(cmd, "get_status") == 0) {
            ESP_LOGI(TAG, "📱 Nhận lệnh GET STATUS từ App");
            ble_manager_notify_status(4000, 95);
        } else if (strcmp(cmd, "reboot") == 0) {
            ESP_LOGI(TAG, "📱 Nhận lệnh REBOOT từ App - Khởi động lại sau 2 giây...");
            vTaskDelay(pdMS_TO_TICKS(2000));
            esp_restart();
        }
    }
    
    cJSON_Delete(root);
}

// ============================================================================
// GAP Event Handler
// ============================================================================
static void gap_event_handler(esp_gap_ble_cb_event_t event, esp_ble_gap_cb_param_t *param)
{
    ESP_LOGI(TAG, "GAP Event: %d", event);
    switch (event) {
    case ESP_GAP_BLE_ADV_DATA_SET_COMPLETE_EVT:
        s_adv_config_done &= (~ADV_CONFIG_FLAG);
        if (s_adv_config_done == 0) {
            ESP_LOGI(TAG, "Bắt đầu BLE advertising...");
            esp_ble_gap_start_advertising(&s_adv_params);
        }
        break;

    case ESP_GAP_BLE_SCAN_RSP_DATA_SET_COMPLETE_EVT:
        s_adv_config_done &= (~SCAN_RSP_CONFIG_FLAG);
        if (s_adv_config_done == 0) {
            ESP_LOGI(TAG, "Bắt đầu BLE advertising (từ scan_rsp)...");
            esp_ble_gap_start_advertising(&s_adv_params);
        }
        break;
        
    case ESP_GAP_BLE_ADV_START_COMPLETE_EVT:
        if (param->adv_start_cmpl.status == ESP_BT_STATUS_SUCCESS) {
            ESP_LOGI(TAG, "==================================================");
            ESP_LOGI(TAG, " ✅ BLE Advertising started!");
            ESP_LOGI(TAG, " Thiết bị: %s", DEVICE_NAME);
            ESP_LOGI(TAG, " Mở App và quét Bluetooth để kết nối");
            ESP_LOGI(TAG, "==================================================");
        } else {
            ESP_LOGE(TAG, "Lỗi bắt đầu advertising, status=%d", param->adv_start_cmpl.status);
        }
        break;
        
    case ESP_GAP_BLE_UPDATE_CONN_PARAMS_EVT:
        ESP_LOGI(TAG, "Connection params updated: interval=%d, latency=%d, timeout=%d",
                param->update_conn_params.conn_int,
                param->update_conn_params.latency,
                param->update_conn_params.timeout);
        break;
        
    default:
        break;
    }
}

// ============================================================================
// GATTS Event Handler
// ============================================================================
static void gatts_event_handler(esp_gatts_cb_event_t event, esp_gatt_if_t gatts_if,
                               esp_ble_gatts_cb_param_t *param)
{
    ESP_LOGI(TAG, "GATTS Event: %d, gatts_if=%d", event, gatts_if);

    if (event == ESP_GATTS_REG_EVT) {
        if (param->reg.status == ESP_GATT_OK && param->reg.app_id == PROFILE_APP_IDX) {
            s_gatts_if = gatts_if;
        } else {
            return;
        }
    }
    
    switch (event) {
    case ESP_GATTS_REG_EVT: {
        ESP_LOGI(TAG, "GATT Server đã đăng ký, app_id=%d", param->reg.app_id);
        
        // Set device name
        esp_ble_gap_set_device_name(DEVICE_NAME);
        
        // Config advertising data (chứa Name)
        s_adv_config_done |= ADV_CONFIG_FLAG;
        esp_err_t adv_ret = esp_ble_gap_config_adv_data(&s_adv_data);
        if (adv_ret != ESP_OK) {
            ESP_LOGE(TAG, "esp_ble_gap_config_adv_data failed: %s", esp_err_to_name(adv_ret));
        }

        // Config scan response data (chứa 128-bit Service UUID)
        s_adv_config_done |= SCAN_RSP_CONFIG_FLAG;
        adv_ret = esp_ble_gap_config_adv_data(&s_scan_rsp_data);
        if (adv_ret != ESP_OK) {
            ESP_LOGE(TAG, "esp_ble_gap_config_scan_rsp_data failed: %s", esp_err_to_name(adv_ret));
        }
        
        // Create service
        esp_gatt_srvc_id_t service_id;
        memset(&service_id, 0, sizeof(service_id));
        service_id.is_primary = true;
        service_id.id.inst_id = 0;
        service_id.id.uuid.len = ESP_UUID_LEN_16;
        service_id.id.uuid.uuid.uuid16 = SMARTCRY_SERVICE_UUID;
        esp_ble_gatts_create_service(gatts_if, &service_id, GATTS_NUM_HANDLES);
        break;
    }
        
    case ESP_GATTS_CREATE_EVT: {
        s_service_handle = param->create.service_handle;
        ESP_LOGI(TAG, "Service created, handle=%d", s_service_handle);
        
        // Start service
        esp_ble_gatts_start_service(s_service_handle);
        
        // Add Cry Event Characteristic (Read + Notify)
        esp_bt_uuid_t cry_uuid = {
            .len = ESP_UUID_LEN_16,
            .uuid = {.uuid16 = CRY_EVENT_CHAR_UUID}
        };
        esp_ble_gatts_add_char(s_service_handle, &cry_uuid,
                              ESP_GATT_PERM_READ,
                              ESP_GATT_CHAR_PROP_BIT_READ | ESP_GATT_CHAR_PROP_BIT_NOTIFY,
                              NULL, NULL);
        break;
    }
        
    case ESP_GATTS_ADD_CHAR_EVT: {
        if (param->add_char.status == ESP_GATT_OK) {
            if (param->add_char.char_uuid.uuid.uuid16 == CRY_EVENT_CHAR_UUID) {
                s_cry_event_handle = param->add_char.attr_handle;
                ESP_LOGI(TAG, "✅ Cry Event Characteristic added, handle=%d", s_cry_event_handle);
                
                // Thêm CCCD Descriptor (0x2902) cho Cry Event
                esp_bt_uuid_t descr_uuid = {
                    .len = ESP_UUID_LEN_16,
                    .uuid = {.uuid16 = ESP_GATT_UUID_CHAR_CLIENT_CONFIG}
                };
                esp_ble_gatts_add_char_descr(s_service_handle, &descr_uuid,
                                            ESP_GATT_PERM_READ | ESP_GATT_PERM_WRITE,
                                            NULL, NULL);
                
            } else if (param->add_char.char_uuid.uuid.uuid16 == DEVICE_STATUS_CHAR_UUID) {
                s_status_handle = param->add_char.attr_handle;
                ESP_LOGI(TAG, "✅ Status Characteristic added, handle=%d", s_status_handle);
                
                // Thêm CCCD Descriptor (0x2902) cho Status
                esp_bt_uuid_t descr_uuid = {
                    .len = ESP_UUID_LEN_16,
                    .uuid = {.uuid16 = ESP_GATT_UUID_CHAR_CLIENT_CONFIG}
                };
                esp_ble_gatts_add_char_descr(s_service_handle, &descr_uuid,
                                            ESP_GATT_PERM_READ | ESP_GATT_PERM_WRITE,
                                            NULL, NULL);
                
            } else if (param->add_char.char_uuid.uuid.uuid16 == DEVICE_CONTROL_CHAR_UUID) {
                s_control_handle = param->add_char.attr_handle;
                ESP_LOGI(TAG, "✅ Control Characteristic added, handle=%d", s_control_handle);
            }
        }
        break;
    }

    case ESP_GATTS_ADD_CHAR_DESCR_EVT: {
        ESP_LOGI(TAG, "✅ CCCD Descriptor added, handle=%d", param->add_char_descr.attr_handle);
        if (s_status_handle == 0) {
            esp_bt_uuid_t status_uuid = {
                .len = ESP_UUID_LEN_16,
                .uuid = {.uuid16 = DEVICE_STATUS_CHAR_UUID}
            };
            esp_ble_gatts_add_char(s_service_handle, &status_uuid,
                                  ESP_GATT_PERM_READ,
                                  ESP_GATT_CHAR_PROP_BIT_READ | ESP_GATT_CHAR_PROP_BIT_NOTIFY,
                                  NULL, NULL);
        } else if (s_control_handle == 0) {
            esp_bt_uuid_t control_uuid = {
                .len = ESP_UUID_LEN_16,
                .uuid = {.uuid16 = DEVICE_CONTROL_CHAR_UUID}
            };
            esp_ble_gatts_add_char(s_service_handle, &control_uuid,
                                  ESP_GATT_PERM_WRITE,
                                  ESP_GATT_CHAR_PROP_BIT_WRITE,
                                  NULL, NULL);
        }
        break;
    }
        
    case ESP_GATTS_CONNECT_EVT: {
        s_is_connected = true;
        s_cry_notify_enabled = true;
        s_status_notify_enabled = true;
        s_conn_id = param->connect.conn_id;
        s_gatts_if = gatts_if;
        memcpy(s_remote_bda, param->connect.remote_bda, sizeof(esp_bd_addr_t));
        
        ESP_LOGI(TAG, "==================================================");
        ESP_LOGI(TAG, " 📱 App đã kết nối BLE!");
        ESP_LOGI(TAG, " Connection ID: %d", s_conn_id);
        ESP_LOGI(TAG, " MAC: %02x:%02x:%02x:%02x:%02x:%02x",
                s_remote_bda[0], s_remote_bda[1], s_remote_bda[2],
                s_remote_bda[3], s_remote_bda[4], s_remote_bda[5]);
        ESP_LOGI(TAG, "==================================================");
        
        // Request larger MTU for JSON payloads
        esp_ble_gatt_set_local_mtu(512);
        break;
    }
        
    case ESP_GATTS_DISCONNECT_EVT: {
        s_is_connected = false;
        s_cry_notify_enabled = false;
        s_status_notify_enabled = false;
        
        ESP_LOGI(TAG, "📱 App đã ngắt kết nối, lý do=%d", param->disconnect.reason);
        ESP_LOGI(TAG, "Tiếp tục advertising để chờ kết nối mới...");
        
        // Restart advertising
        esp_ble_gap_start_advertising(&s_adv_params);
        break;
    }
        
    case ESP_GATTS_WRITE_EVT: {
        if (!param->write.is_prep) {
            // Client enable/disable notification
            if (param->write.len == 2 && param->write.value[0] == 0x01 && param->write.value[1] == 0x00) {
                // Notification enabled
                if (param->write.handle == s_cry_event_handle + 1) {
                    s_cry_notify_enabled = true;
                    ESP_LOGI(TAG, "✅ App BẬT notification cho Cry Events");
                } else if (param->write.handle == s_status_handle + 1) {
                    s_status_notify_enabled = true;
                    ESP_LOGI(TAG, "✅ App BẬT notification cho Status");
                }
            } else if (param->write.len == 2 && param->write.value[0] == 0x00 && param->write.value[1] == 0x00) {
                // Notification disabled
                if (param->write.handle == s_cry_event_handle + 1) {
                    s_cry_notify_enabled = false;
                    ESP_LOGI(TAG, "⚠️  App TẮT notification cho Cry Events");
                } else if (param->write.handle == s_status_handle + 1) {
                    s_status_notify_enabled = false;
                    ESP_LOGI(TAG, "⚠️  App TẮT notification cho Status");
                }
            } else if (param->write.handle == s_control_handle) {
                // Control command from app
                handle_control_command(param->write.value, param->write.len);
            }
            
            // Send response
            if (param->write.need_rsp) {
                esp_ble_gatts_send_response(gatts_if, param->write.conn_id,
                                          param->write.trans_id, ESP_GATT_OK, NULL);
            }
        }
        break;
    }
        
    case ESP_GATTS_MTU_EVT: {
        ESP_LOGI(TAG, "MTU exchange, size=%d", param->mtu.mtu);
        break;
    }
        
    default:
        break;
    }
}

// ============================================================================
// Public API Implementation
// ============================================================================

bool ble_manager_init(void)
{
    ESP_LOGI(TAG, "Khởi tạo Bluetooth Low Energy (BLE) Server...");
    
    // 1. Release Classic BT memory (we only need BLE)
    esp_err_t ret = esp_bt_controller_mem_release(ESP_BT_MODE_CLASSIC_BT);
    if (ret != ESP_OK) {
        ESP_LOGW(TAG, "Không thể giải phóng Classic BT memory: %s", esp_err_to_name(ret));
    }
    
    // 2. Initialize BT controller
    esp_bt_controller_config_t bt_cfg = BT_CONTROLLER_INIT_CONFIG_DEFAULT();
    ret = esp_bt_controller_init(&bt_cfg);
    if (ret != ESP_OK) {
        ESP_LOGE(TAG, "Lỗi khởi tạo BT controller: %s", esp_err_to_name(ret));
        return false;
    }
    
    // 3. Enable BLE mode
    ret = esp_bt_controller_enable(ESP_BT_MODE_BLE);
    if (ret != ESP_OK) {
        ESP_LOGE(TAG, "Lỗi enable BLE mode: %s", esp_err_to_name(ret));
        return false;
    }
    
    // 4. Initialize Bluedroid stack
    ret = esp_bluedroid_init();
    if (ret != ESP_OK) {
        ESP_LOGE(TAG, "Lỗi khởi tạo Bluedroid: %s", esp_err_to_name(ret));
        return false;
    }
    
    ret = esp_bluedroid_enable();
    if (ret != ESP_OK) {
        ESP_LOGE(TAG, "Lỗi enable Bluedroid: %s", esp_err_to_name(ret));
        return false;
    }
    
    // 5. Register callbacks
    ret = esp_ble_gatts_register_callback(gatts_event_handler);
    if (ret != ESP_OK) {
        ESP_LOGE(TAG, "Lỗi register GATTS callback: %s", esp_err_to_name(ret));
        return false;
    }
    
    ret = esp_ble_gap_register_callback(gap_event_handler);
    if (ret != ESP_OK) {
        ESP_LOGE(TAG, "Lỗi register GAP callback: %s", esp_err_to_name(ret));
        return false;
    }
    
    // 6. Register GATT application
    ret = esp_ble_gatts_app_register(PROFILE_APP_IDX);
    if (ret != ESP_OK) {
        ESP_LOGE(TAG, "Lỗi register GATT app: %s", esp_err_to_name(ret));
        return false;
    }
    
    // 7. Set max MTU
    ret = esp_ble_gatt_set_local_mtu(512);
    if (ret != ESP_OK) {
        ESP_LOGW(TAG, "Lỗi set MTU: %s", esp_err_to_name(ret));
    }
    
    ESP_LOGI(TAG, "✅ BLE Manager khởi tạo thành công!");
    return true;
}

bool ble_manager_notify_cry_event(const char *reason, float confidence,
                                  uint32_t battery_mv, uint8_t battery_pct)
{
    if (!s_is_connected) {
        ESP_LOGW(TAG, "Không thể gửi cry event: App chưa kết nối qua BLE");
        return false;
    }
    
    // Create JSON payload
    cJSON *root = cJSON_CreateObject();
    if (!root) {
        ESP_LOGE(TAG, "Lỗi tạo JSON object");
        return false;
    }
    
    char event_id[64];
    snprintf(event_id, sizeof(event_id), "cry-%ld-%d", 
             (long)time(NULL), ++s_event_counter);
    
    cJSON_AddStringToObject(root, "event_id", event_id);
    cJSON_AddStringToObject(root, "device_id", DEVICE_NAME);
    cJSON_AddBoolToObject(root, "is_cry", true);
    cJSON_AddStringToObject(root, "reason", reason ? reason : "cry");
    cJSON_AddNumberToObject(root, "confidence", (double)confidence);
    cJSON_AddNumberToObject(root, "battery_mv", battery_mv);
    cJSON_AddNumberToObject(root, "battery_pct", battery_pct);
    cJSON_AddNumberToObject(root, "timestamp", (double)time(NULL));
    
    char *json_str = cJSON_PrintUnformatted(root);
    cJSON_Delete(root);
    
    if (!json_str) {
        ESP_LOGE(TAG, "Lỗi serialize JSON");
        return false;
    }
    
    // Send via BLE Notification
    esp_err_t ret = esp_ble_gatts_send_indicate(
        s_gatts_if, s_conn_id, s_cry_event_handle,
        strlen(json_str), (uint8_t*)json_str, false
    );
    
    if (ret == ESP_OK) {
        ESP_LOGI(TAG, "📡 [BLE NOTIFY] Cry Event → App: reason='%s' confidence=%.0f%%",
                reason, confidence * 100.0f);
    } else {
        ESP_LOGE(TAG, "Lỗi gửi BLE notification: %s", esp_err_to_name(ret));
    }
    
    free(json_str);
    return (ret == ESP_OK);
}

bool ble_manager_notify_status(uint32_t battery_mv, uint8_t battery_pct)
{
    if (!s_is_connected || !s_status_notify_enabled) {
        return false;
    }
    
    cJSON *root = cJSON_CreateObject();
    if (!root) return false;
    
    cJSON_AddStringToObject(root, "device_id", DEVICE_NAME);
    cJSON_AddBoolToObject(root, "online", true);
    cJSON_AddNumberToObject(root, "battery_mv", battery_mv);
    cJSON_AddNumberToObject(root, "battery_pct", battery_pct);
    cJSON_AddNumberToObject(root, "uptime_sec", esp_timer_get_time() / 1000000);
    cJSON_AddNumberToObject(root, "rssi", -45); // TODO: Get real RSSI
    
    char *json_str = cJSON_PrintUnformatted(root);
    cJSON_Delete(root);
    
    if (!json_str) return false;
    
    esp_err_t ret = esp_ble_gatts_send_indicate(
        s_gatts_if, s_conn_id, s_status_handle,
        strlen(json_str), (uint8_t*)json_str, false
    );
    
    free(json_str);
    return (ret == ESP_OK);
}

bool ble_manager_is_connected(void)
{
    return s_is_connected;
}

void ble_manager_stop(void)
{
    if (s_is_connected) {
        esp_ble_gatts_close(s_gatts_if, s_conn_id);
    }
    
    esp_bluedroid_disable();
    esp_bluedroid_deinit();
    esp_bt_controller_disable();
    esp_bt_controller_deinit();
    
    ESP_LOGI(TAG, "BLE Manager đã dừng");
}
