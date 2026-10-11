idf_component_register(
    SRCS
        "main.cpp"
        "audio.cpp"
        "cry_features.cpp"
        "mfcc.cpp"
        "inference.cpp"
        "alarm.cpp"
        "battery.cpp"
        "wifi_manager.cpp"
        "mqtt_manager.cpp"

    INCLUDE_DIRS "."

    REQUIRES
        nvs_flash
        esp_wifi
        esp_netif
        esp_event
        esp_adc
        driver
        mqtt
        json

    EMBED_FILES "smartcry_model.tflite"
)
