#include <sys/capability.h>
#include <stdio.h>

int main(void) {
    cap_t cur = cap_get_proc();
    if (!cur) return 1;
    char *txt = cap_to_text(cur, NULL);
    printf("proc caps: %s\n", txt ? txt : "(none)");
    cap_free(txt);
    cap_free(cur);
    return 0;
}
