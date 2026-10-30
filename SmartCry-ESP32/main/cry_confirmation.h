#pragma once
#include <stdint.h>

// One update per complete detector window. Emit once after two hits in the
// latest three windows; require three quiet windows before another event.
struct CryConfirmation {
    uint8_t history = 0;
    uint8_t quiet = 0;
    bool latched = false;

    void reset() { history = 0; quiet = 0; latched = false; }
    void discard_audio() { history = 0; quiet = 0; }
    bool update(bool cry) {
        history = static_cast<uint8_t>(((history << 1) | (cry ? 1 : 0)) & 7);
        quiet = cry ? 0 : static_cast<uint8_t>(quiet < 3 ? quiet + 1 : 3);
        if (quiet == 3) latched = false;
        const unsigned hits = (history & 1) + ((history >> 1) & 1) + ((history >> 2) & 1);
        if (hits >= 2 && !latched) { latched = true; return true; }
        return false;
    }
};
