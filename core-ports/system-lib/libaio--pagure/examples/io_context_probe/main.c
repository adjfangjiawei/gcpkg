#include <libaio.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    struct iocb cb;
    char buf[64] = {0};
    io_prep_pread(&cb, 0, buf, sizeof(buf), 0);
    io_context_t ctx = 0;
    int rc = io_setup(8, &ctx);
    printf("io_setup rc=%d\n", rc);
    if (rc == 0) io_destroy(ctx);
    return (cb.aio_lio_opcode == IO_CMD_PREAD) ? 0 : 1;
}
