// Host unit tests: config/INI defaults and overrides, item names, Quick Pickup classification, ticker text.
#include "ini_text.h"
#include "pickup_logic.h"
#include "ticker_logic.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int g_fails = 0;

static void Expect(bool ok, const char* what) {
    if (!ok) {
        fprintf(stderr, "FAIL %s\n", what);
        ++g_fails;
    }
}

static char* ReadFile(const char* path) {
    FILE* f = fopen(path, "rb");
    if (!f) {
        fprintf(stderr, "FAIL cannot read %s\n", path);
        exit(1);
    }
    fseek(f, 0, SEEK_END);
    const long n = ftell(f);
    fseek(f, 0, SEEK_SET);
    char* buf = (char*)malloc((size_t)n + 1);
    if (!buf || fread(buf, 1, (size_t)n, f) != (size_t)n) {
        fprintf(stderr, "FAIL read %s\n", path);
        exit(1);
    }
    buf[n] = 0;
    fclose(f);
    return buf;
}

int main() {
    Expect(strcmp(ItemName(4), "Handgun Ammo") == 0, "item 4 is Handgun Ammo");
    Expect(strcmp(ItemName(6), "Green Herb") == 0, "item 6 is Green Herb");
    Expect(strcmp(ItemName(86), "Velvet Blue") == 0, "item 86 is Velvet Blue");
    Expect(strcmp(ItemName(87), "Spinel") == 0, "item 87 is Spinel");
    Expect(strcmp(ItemName(999), "Item") == 0, "unknown item id falls back to Item");

    Expect(QuickPickupQuiet(2, 4), "ammo is a quiet pickup");
    Expect(QuickPickupQuiet(3, 1), "grenade is a quiet pickup");
    Expect(QuickPickupQuiet(6, 6), "herb is a quiet pickup");
    Expect(QuickPickupQuiet(8, 0x78), "money is a quiet pickup");
    Expect(QuickPickupQuiet(5, 87), "Spinel is a quiet pickup");
    Expect(QuickPickupQuiet(12, 86), "Velvet Blue is a quiet pickup");
    Expect(!QuickPickupQuiet(1, 35), "weapons keep the pickup screen");
    Expect(!QuickPickupQuiet(5, 113), "Gold Bar keeps the pickup screen");
    Expect(!QuickPickupQuiet(7, 59), "key items keep the pickup screen");

    char line[64], slug[48];
    TickerFormatLine(line, sizeof(line), 4, 30, 2, "Handgun Ammo");
    Expect(strcmp(line, "Handgun Ammo  x30") == 0, "ticker counts ammo");
    TickerFormatLine(line, sizeof(line), 6, 1, 6, "Green Herb");
    Expect(strcmp(line, "Green Herb") == 0, "ticker omits x1");
    TickerFormatLine(line, sizeof(line), 0x78, 300, 8, "Treasure Box S");
    Expect(strcmp(line, "300 PTAS") == 0, "ticker shows pesetas");
    TickerImageSlug(slug, sizeof(slug), 4, 2, "Handgun Ammo");
    Expect(strcmp(slug, "handgun-ammo") == 0, "ticker slug for Handgun Ammo");
    TickerImageSlug(slug, sizeof(slug), 0x71, 8, "Gold Bar");
    Expect(strcmp(slug, "pesetas-large") == 0, "gold bar uses the large pesetas picture");
    TickerImageSlug(slug, sizeof(slug), 0x79, 8, "Treasure Box L");
    Expect(strcmp(slug, "pesetas-medium") == 0, "treasure box L uses the medium pesetas picture");
    TickerImageSlug(slug, sizeof(slug), 0x78, 8, "Treasure Box S");
    Expect(strcmp(slug, "pesetas-small") == 0, "treasure box S uses the small pesetas picture");

    char* full = ReadFile("src/default.ini");
    char* qp = ReadFile("src/quick_pickup.ini");
    char buf[64];

    Expect(!IniGet(full, "Buttons", "QuickPickup", "1", buf, sizeof(buf)), "full default.ini leaves QuickPickup commented");
    Expect(strcmp(buf, "1") == 0, "commented QuickPickup keeps the default");
    Expect(IniGetFloat(full, "Buttons", "QuickPickup", 1.0f) == 1.0f, "full mod QuickPickup default is on");
    Expect(IniGetFloat(full, "Buttons", "PickupTicker", 1.0f) == 1.0f, "full mod PickupTicker default is on");
    Expect(IniGet(full, "Buttons", "HideActionPrompt", "0", buf, sizeof(buf)) && strcmp(buf, "1") == 0,
           "full default.ini sets HideActionPrompt=1");

    Expect(!IniGet(qp, "Buttons", "QuickPickup", "1", buf, sizeof(buf)), "quick_pickup.ini leaves QuickPickup commented");
    Expect(IniGetFloat(qp, "Buttons", "PickupTicker", 1.0f) == 1.0f, "standalone PickupTicker default is on");
    Expect(!IniGet(qp, "Movement", "Run", "", buf, sizeof(buf)), "standalone ini has no Movement section");
    Expect(!IniGet(qp, "Camera", "Shoulder", "", buf, sizeof(buf)), "standalone ini has no Camera section");
    Expect(!IniGet(qp, "Weapons", "DpadSelect", "", buf, sizeof(buf)), "standalone ini has no Weapons section");

    const char* over = "[Buttons]\nQuickPickup=0\nPickupTicker=0\n";
    Expect(IniGetFloat(over, "Buttons", "QuickPickup", 1.0f) == 0.0f, "override turns QuickPickup off");
    Expect(IniGetFloat(over, "Buttons", "PickupTicker", 1.0f) == 0.0f, "override turns PickupTicker off");
    Expect(IniGet(over, "buttons", "quickpickup", "1", buf, sizeof(buf)) && strcmp(buf, "0") == 0,
           "INI keys and sections are case-insensitive");

    const char* spaced = "[Buttons]\n  QuickPickup = 0  \n;PickupTicker=0\n";
    Expect(IniGetFloat(spaced, "Buttons", "QuickPickup", 1.0f) == 0.0f, "INI parser trims spaces");
    Expect(IniGetFloat(spaced, "Buttons", "PickupTicker", 1.0f) == 1.0f, "INI parser ignores comments");

    free(full);
    free(qp);
    if (g_fails) {
        fprintf(stderr, "%d test(s) failed\n", g_fails);
        return 1;
    }
    printf("host tests: all passed\n");
    return 0;
}
