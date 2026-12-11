#include <stdio.h>
#include <hidapi/hidapi.h>

int main(void) {
    printf("hidapi version=%s\n", hid_version_str());
    return 0;
}
