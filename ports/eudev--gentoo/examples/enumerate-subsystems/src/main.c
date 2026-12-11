#include <libudev.h>
#include <stdio.h>

int main(void) {
    struct udev *udev = udev_new();
    if (!udev) return 1;
    struct udev_enumerate *en = udev_enumerate_new(udev);
    if (!en) { udev_unref(udev); return 2; }
    udev_enumerate_add_match_subsystem(en, "mem");
    udev_enumerate_scan_devices(en);
    int count = 0;
    struct udev_list_entry *entry = NULL;
    udev_list_entry_foreach(entry, udev_enumerate_get_list_entry(en)) {
        ++count;
    }
    udev_enumerate_unref(en);
    udev_unref(udev);
    printf("eudev enumerate OK: mem_devices=%d\n", count);
    return 0;
}
