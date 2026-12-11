#include <msgpack.h>
#include <stdio.h>

int main(void) {
    msgpack_sbuffer sbuf;
    msgpack_sbuffer_init(&sbuf);
    msgpack_packer pk;
    msgpack_packer_init(&pk, &sbuf, msgpack_sbuffer_write);
    msgpack_pack_array(&pk, 2);
    msgpack_pack_int(&pk, 42);
    msgpack_pack_str(&pk, 5);
    msgpack_pack_str_body(&pk, "gcpkg", 5);

    msgpack_unpacked res;
    msgpack_unpacked_init(&res);
    msgpack_unpack_return rc = msgpack_unpack_next(&res, sbuf.data, sbuf.size, NULL);
    int ok = (rc == MSGPACK_UNPACK_SUCCESS && res.data.type == MSGPACK_OBJECT_ARRAY && res.data.via.array.size == 2);
    printf("msgpack-c %s bytes=%zu ok=%d\n", msgpack_version(), sbuf.size, ok);
    msgpack_unpacked_destroy(&res);
    msgpack_sbuffer_destroy(&sbuf);
    return ok ? 0 : 1;
}
