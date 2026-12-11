#include <keyutils.h>
#include <stdio.h>

int main(void) {
    /* Query session keyring ID (may fail in restricted containers, but verifies API+link) */
    key_serial_t sid = keyctl_get_keyring_ID(KEY_SPEC_SESSION_KEYRING, 0);
    printf("libkeyutils OK: version=%s session_keyring=%d\n", keyutils_version_string, (int)sid);
    return 0;
}
