// Portable INI lookup used by host unit tests. Matches the mod's GetPrivateProfileString defaults:
// ';' comments, [section] headers, key=value, case-insensitive section and key names.
#pragma once
#include <ctype.h>
#include <stddef.h>
#include <stdlib.h>
#include <string.h>

inline void IniCopy(char* out, size_t n, const char* src) {
    if (!n) return;
    size_t i = 0;
    for (; src[i] && i + 1 < n; ++i) out[i] = src[i];
    out[i] = 0;
}

inline void IniTrim(char* s) {
    char* start = s;
    while (*start == ' ' || *start == '\t') ++start;
    if (start != s) memmove(s, start, strlen(start) + 1);
    size_t n = strlen(s);
    while (n && (s[n - 1] == ' ' || s[n - 1] == '\t' || s[n - 1] == '\r')) s[--n] = 0;
}

inline bool IniEq(const char* a, const char* b) {
    while (*a && *b) {
        const unsigned char ca = (unsigned char)*a++, cb = (unsigned char)*b++;
        if (tolower(ca) != tolower(cb)) return false;
    }
    return *a == *b;
}

// Returns true if the key was present (even if empty). Writes `def` when the key is missing.
inline bool IniGet(const char* text, const char* section, const char* key, const char* def, char* out, size_t n) {
    IniCopy(out, n, def ? def : "");
    if (!text || !section || !key) return false;
    char line[512], cur[64] = {};
    const char* p = text;
    while (*p) {
        size_t i = 0;
        while (*p && *p != '\n' && i + 1 < sizeof(line)) line[i++] = *p++;
        line[i] = 0;
        if (*p == '\n') ++p;
        IniTrim(line);
        if (!line[0] || line[0] == ';' || line[0] == '#') continue;
        if (line[0] == '[') {
            char* end = strchr(line, ']');
            if (!end) continue;
            *end = 0;
            IniCopy(cur, sizeof(cur), line + 1);
            IniTrim(cur);
            continue;
        }
        if (!IniEq(cur, section)) continue;
        char* eq = strchr(line, '=');
        if (!eq) continue;
        *eq = 0;
        IniTrim(line);
        if (!IniEq(line, key)) continue;
        char* val = eq + 1;
        IniTrim(val);
        IniCopy(out, n, val);
        return true;
    }
    return false;
}

inline float IniGetFloat(const char* text, const char* section, const char* key, float def) {
    char buf[64];
    if (!IniGet(text, section, key, "", buf, sizeof(buf)) || !buf[0]) return def;
    return (float)atof(buf);
}
