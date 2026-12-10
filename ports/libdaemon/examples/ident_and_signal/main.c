#include <libdaemon/dlog.h>
#include <libdaemon/dsignal.h>
#include <signal.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    const char *id = daemon_ident_from_argv0("/usr/sbin/myservice");
    daemon_log_ident = id;
    int rc = daemon_signal_init(SIGUSR1, 0);
    int fd = daemon_signal_fd();
    printf("ident=%s sig_rc=%d fd=%d\n", id, rc, fd);
    daemon_signal_done();
    return (strcmp(id, "myservice") == 0 && rc == 0 && fd >= 0) ? 0 : 1;
}
