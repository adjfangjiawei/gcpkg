#include <xkbcommon/xkbcommon.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    xkb_keysym_t ks = xkb_keysym_from_name("Return", XKB_KEYSYM_NO_FLAGS);
    char name[64];
    xkb_keysym_get_name(ks, name, sizeof(name));
    uint32_t utf32 = xkb_keysym_to_utf32(xkb_keysym_from_name("a", XKB_KEYSYM_NO_FLAGS));
    printf("keysym=%s (0x%x) utf32(a)=%u\n", name, ks, utf32);
    return (strcmp(name, "Return") == 0 && utf32 == 'a') ? 0 : 1;
}
