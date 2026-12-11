#include <monocypher.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    uint8_t key[32] = {1}, nonce[24] = {2}, mac[16], ct[16], pt[16];
    const uint8_t msg[16] = "hello-monocyph!";
    crypto_aead_lock(ct, mac, key, nonce, NULL, 0, msg, 16);
    int rc = crypto_aead_unlock(pt, mac, key, nonce, NULL, 0, ct, 16);
    printf("monocypher aead unlock=%d msg=%s\n", rc, (const char *)pt);
    return (rc == 0 && memcmp(msg, pt, 16) == 0) ? 0 : 1;
}
