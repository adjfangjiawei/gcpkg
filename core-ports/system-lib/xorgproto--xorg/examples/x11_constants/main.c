#include <X11/X.h>
#include <X11/Xproto.h>
#include <stdio.h>

int main(void) {
    printf("xorgproto X_PROTOCOL=%d.%d\n", X_PROTOCOL, X_PROTOCOL_REVISION);
    return X_PROTOCOL == 11 ? 0 : 1;
}
