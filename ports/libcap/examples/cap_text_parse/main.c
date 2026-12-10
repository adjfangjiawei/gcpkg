#include <sys/capability.h>
#include <stdio.h>

int main(void) {
    cap_t c = cap_from_text("cap_net_bind_service+ep");
    if (!c) return 1;
    cap_flag_value_t val = CAP_CLEAR;
    if (cap_get_flag(c, CAP_NET_BIND_SERVICE, CAP_EFFECTIVE, &val) != 0) return 2;
    char *txt = cap_to_text(c, NULL);
    printf("cap=%s effective=%d\n", txt, (int)val);
    cap_free(txt);
    cap_free(c);
    return val == CAP_SET ? 0 : 3;
}
