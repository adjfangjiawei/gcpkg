#include <pcre2.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    int err = 0;
    PCRE2_SIZE erroff = 0;
    pcre2_code *re = pcre2_compile((PCRE2_SPTR)"([a-z]+)=([0-9]+)", PCRE2_ZERO_TERMINATED, 0, &err, &erroff, NULL);
    if (!re) return 1;
    pcre2_match_data *md = pcre2_match_data_create_from_pattern(re, NULL);
    const char *s = "port=8080";
    int rc = pcre2_match(re, (PCRE2_SPTR)s, strlen(s), 0, 0, md, NULL);
    printf("pcre2 rc=%d\n", rc);
    pcre2_match_data_free(md);
    pcre2_code_free(re);
    return rc == 3 ? 0 : 2;
}
