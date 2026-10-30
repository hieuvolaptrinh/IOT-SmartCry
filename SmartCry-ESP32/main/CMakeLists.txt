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

    INCLUDE_DIRS "."
    PRIV_REQUIRES esp_driver_i2s esp_adc esp_timer esp_psram

    EMBED_FILES "smartcry_model.tflite"
)
