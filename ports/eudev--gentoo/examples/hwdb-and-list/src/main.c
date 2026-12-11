#include <libudev.h>
#include <stdio.h>

int main(void) {
    struct udev *udev = udev_new();
    if (!udev) return 1;
    struct udev_device *dev = udev_device_new_from_subsystem_sysname(udev, "mem", "null");
    printf("eudev device lookup OK: /dev/null=%s\n",
           dev ? (udev_device_get_devnode(dev) ? udev_device_get_devnode(dev) : "sysfs") : "none");
    if (dev) udev_device_unref(dev);
    udev_unref(udev);
    return 0;
}
