#include <msgpack.h>
#include <stdio.h>

int main(void) {
    printf("msgpack umbrella -> %s\n", msgpack_version());
    return msgpack_version() != NULL ? 0 : 1;
}
