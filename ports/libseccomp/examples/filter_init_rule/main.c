#include <seccomp.h>
#include <stdio.h>

int main(void) {
    const struct scmp_version *v = seccomp_version();
    scmp_filter_ctx ctx = seccomp_init(SCMP_ACT_ALLOW);
    if (!ctx) return 1;
    int nr = seccomp_syscall_resolve_name("read");
    int rc = seccomp_rule_add(ctx, SCMP_ACT_ERRNO(1), SCMP_SYS(reboot), 0);
    printf("libseccomp %u.%u.%u read=%d rule_rc=%d\n", v->major, v->minor, v->micro, nr, rc);
    seccomp_release(ctx);
    return (nr >= 0 && rc == 0) ? 0 : 2;
}
