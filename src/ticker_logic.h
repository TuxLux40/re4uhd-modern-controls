// Pickup ticker text helpers that host tests can compile without Direct3D.
#pragma once
#include <stdint.h>
#include <stdio.h>
#include <string.h>

inline bool TickerIsMoney(uint8_t type, uint32_t id) { return type == 8 && id != 0x73 && id != 0x75; }

inline void TickerFormatLine(char* out, size_t n, uint32_t id, uint32_t num, uint8_t type, const char* name) {
    if (TickerIsMoney(type, id))
        snprintf(out, n, "%u PTAS", num);
    else if (num > 1)
        snprintf(out, n, "%s  x%u", name, num);
    else
        snprintf(out, n, "%s", name);
}

// assets/icons name: lower case, '-' between words. Money uses the heap picture, not the item name.
inline void TickerImageSlug(char* out, size_t n, uint32_t id, uint8_t type, const char* name) {
    const bool money = TickerIsMoney(type, id);
    const char* src = !money ? name : id == 0x71 ? "pesetas-large" : id == 0x79 ? "pesetas-medium" : "pesetas-small";
    size_t k = 0;
    for (const char* c = src; *c && k + 1 < n; ++c) {
        const char ch = *c >= 'A' && *c <= 'Z' ? (char)(*c - 'A' + 'a') : *c;
        if ((ch >= 'a' && ch <= 'z') || (ch >= '0' && ch <= '9')) out[k++] = ch;
        else if (k && out[k - 1] != '-') out[k++] = '-';
    }
    while (k && out[k - 1] == '-') --k;
    out[k] = 0;
}
