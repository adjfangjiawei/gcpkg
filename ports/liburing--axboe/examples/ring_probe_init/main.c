#include <liburing.h>
#include <stdio.h>

int main(void) {
    struct io_uring ring;
    int rc = io_uring_queue_init(8, &ring, 0);
    printf("liburing %d.%d queue_init rc=%d\n", io_uring_major_version(), io_uring_minor_version(), rc);
    if (rc == 0) io_uring_queue_exit(&ring);
    return io_uring_major_version() >= 2 ? 0 : 1;
}
