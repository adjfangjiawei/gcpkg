#include <libevdev/libevdev.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    struct libevdev *dev = libevdev_new();
    if (!dev) return 1;
    libevdev_set_name(dev, "gcpkg-virtual-kbd");
    libevdev_enable_event_type(dev, EV_KEY);
    libevdev_enable_event_code(dev, EV_KEY, KEY_ENTER, NULL);
    int has = libevdev_has_event_code(dev, EV_KEY, KEY_ENTER);
    const char *tn = libevdev_event_type_get_name(EV_KEY);
    const char *cn = libevdev_event_code_get_name(EV_KEY, KEY_ENTER);
    printf("dev=%s type=%s code=%s has=%d\n", libevdev_get_name(dev), tn, cn, has);
    libevdev_free(dev);
    return (has == 1 && strcmp(cn, "KEY_ENTER") == 0) ? 0 : 2;
}
