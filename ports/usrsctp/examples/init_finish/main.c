#include <usrsctp.h>
#include <stdio.h>

int main(void) {
    usrsctp_init(0, NULL, NULL);
    int rc = usrsctp_finish();
    printf("usrsctp init/finish rc=%d\n", rc);
    return rc == 0 ? 0 : 1;
}
