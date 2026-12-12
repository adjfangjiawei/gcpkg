#include <systemd/sd-id128.h>
#include <stdio.h>

int main(void) {
    sd_id128_t id = SD_ID128_MAKE(01,02,03,04,05,06,07,08,09,0a,0b,0c,0d,0e,0f,10);
    char s[SD_ID128_STRING_MAX];
    sd_id128_to_string(id, s);
    printf("systemd sd_id128=%s\n", s);
    return s[0] == '0' ? 0 : 1;
}
