#include <dbus/dbus.h>
#include <stdio.h>

int main(void) {
    int major = 0, minor = 0, micro = 0;
    dbus_get_version(&major, &minor, &micro);
    DBusError err;
    dbus_error_init(&err);
    int is_set = dbus_error_is_set(&err);
    dbus_error_free(&err);
    printf("dbus %d.%d.%d err_set=%d\n", major, minor, micro, is_set);
    return (major >= 1 && is_set == 0) ? 0 : 1;
}
