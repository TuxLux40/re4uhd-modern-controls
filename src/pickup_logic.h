// Pure Quick Pickup helpers: item names and which pickups skip the original screen.
// Host unit tests compile this header without Windows or bio4.exe.
#pragma once
#include "item_names.h"
#include <stdint.h>
#include <string.h>

inline const char* ItemName(uint32_t id) {
    return id < sizeof(kItemNames) / sizeof(kItemNames[0]) ? kItemNames[id] : "Item";
}

// Item types (re4_tweaks ITEM_TYPE): 2 ammo, 3 grenade, 5 treasure, 6 consumable, 8 money, 12 gem.
// Of the treasures only Spinel and Velvet Blue go quietly; everything else keeps the pickup screen.
inline bool QuickPickupQuiet(uint8_t type, uint32_t id) {
    if (type == 5 || type == 12) {
        const char* n = ItemName(id);
        return strcmp(n, "Spinel") == 0 || strcmp(n, "Velvet Blue") == 0;
    }
    return type == 2 || type == 3 || type == 6 || type == 8;
}
