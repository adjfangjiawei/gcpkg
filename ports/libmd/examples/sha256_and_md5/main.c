#include <md5.h>
#include <sha256.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    char m[MD5_DIGEST_STRING_LENGTH];
    char s[SHA256_DIGEST_STRING_LENGTH];
    MD5Data((const uint8_t *)"abc", 3, m);
    SHA256Data((const uint8_t *)"abc", 3, s);
    printf("md5=%s sha256=%s\n", m, s);
    return (strcmp(m, "900150983cd24fb0d6963f7d28e17f72") == 0 &&
            strcmp(s, "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad") == 0) ? 0 : 1;
}
