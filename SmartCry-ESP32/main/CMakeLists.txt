set(smartcry_optional_sources "")
if(CONFIG_SMARTCRY_ENABLE_EMOTION)
    list(APPEND smartcry_optional_sources "emotion_classifier.cpp" "mfcc.cpp")
endif()
idf_component_register(
    SRCS
        "main.cpp"
        "audio.cpp"
        "cry_features.cpp"
        "inference.cpp"
        "alarm.cpp"
        "battery.cpp"
        ${smartcry_optional_sources}
        "ble_manager.cpp"
        # "wifi_manager.cpp"   # TẮT - không dùng WiFi
        # "mqtt_manager.cpp"   # TẮT - không dùng MQTT

    INCLUDE_DIRS "."

    REQUIRES
        nvs_flash
        bt                  # BLE Bluetooth
        esp_event           # Cần cho BLE event system
        esp_adc
        driver
        json

    PRIV_REQUIRES
        esp_driver_i2s
        esp_timer
        esp_psram

    EMBED_FILES "smartcry_model.tflite"
)

# Use ASCII filenames/symbols so ESP-IDF's Windows build output is independent
# of the active console code page.
target_add_binary_data(${COMPONENT_LIB}
    "${CMAKE_CURRENT_LIST_DIR}/../sound/belly_pain.wav"
    BINARY RENAME_TO "prompt_belly_pain_wav")
target_add_binary_data(${COMPONENT_LIB}
    "${CMAKE_CURRENT_LIST_DIR}/../sound/hungry.wav"
    BINARY RENAME_TO "prompt_hungry_wav")
target_add_binary_data(${COMPONENT_LIB}
    "${CMAKE_CURRENT_LIST_DIR}/../sound/lonely_scared.wav"
    BINARY RENAME_TO "prompt_lonely_scared_wav")
target_add_binary_data(${COMPONENT_LIB}
    "${CMAKE_CURRENT_LIST_DIR}/../sound/tired_discomfort.wav"
    BINARY RENAME_TO "prompt_tired_discomfort_wav")
