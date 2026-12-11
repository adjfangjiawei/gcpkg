#include <libpsl.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    const psl_ctx_t *psl = psl_builtin();
    printf("libpsl %s builtin=%d\n", psl_get_version(), psl != NULL);
    if (psl) {
        const char *reg = psl_registrable_domain(psl, "www.example.co.uk");
        printf("registrable=%s\n", reg ? reg : "(null)");
    }
    return psl_get_version() != NULL ? 0 : 1;
}
