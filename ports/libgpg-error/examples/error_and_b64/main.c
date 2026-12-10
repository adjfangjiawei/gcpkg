#include <gpg-error.h>
#include <stdio.h>

int main(void) {
    const char *ver = gpg_error_check_version(NULL);
    gpg_error_t err = gpg_err_make(GPG_ERR_SOURCE_USER_1, GPG_ERR_ENOMEM);
    printf("gpg-error %s src=%s msg=%s\n", ver, gpg_strsource(err), gpg_strerror(err));
    return (ver != NULL && gpg_err_code(err) == GPG_ERR_ENOMEM) ? 0 : 1;
}
