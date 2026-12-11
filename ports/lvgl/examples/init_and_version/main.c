#include <lvgl.h>
#include <stdio.h>

int main(void) {
    lv_init();
    printf("LVGL %d.%d.%d initialized=%d\n", lv_version_major(), lv_version_minor(), lv_version_patch(), (int)lv_is_initialized());
    int ok = lv_is_initialized() && lv_version_major() == 9;
    lv_deinit();
    return ok ? 0 : 1;
}
