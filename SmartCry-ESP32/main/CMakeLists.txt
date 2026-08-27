idf_component_register(
    SRCS
        "main.cpp"
        "audio.cpp"
        "cry_features.cpp"
        "mfcc.cpp"
        "inference.cpp"
        "alarm.cpp"
        "battery.cpp"

    INCLUDE_DIRS "."

    EMBED_FILES "smartcry_model.tflite"
)
