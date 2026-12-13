#include <libusb-1.0/libusb.h>
#include <stdio.h>

int main(void) {
    const struct libusb_version *v = libusb_get_version();
    int cap = libusb_has_capability(LIBUSB_CAP_HAS_CAPABILITY);
    printf("libusb %u.%u.%u cap=%d\n", v->major, v->minor, v->micro, cap);
    return (v->major == 1 && cap == 1) ? 0 : 1;
}
