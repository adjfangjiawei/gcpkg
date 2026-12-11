#include <oniguruma.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    OnigEncoding enc = ONIG_ENCODING_UTF8;
    onig_initialize(&enc, 1);
    regex_t *reg = NULL;
    const UChar *pat = (const UChar *)"[a-z]+([0-9]+)";
    const UChar *str = (const UChar *)"gcpkg2026!";
    OnigErrorInfo einfo;
    if (onig_new(&reg, pat, pat + strlen((const char *)pat), ONIG_OPTION_DEFAULT, enc, ONIG_SYNTAX_DEFAULT, &einfo) != ONIG_NORMAL) return 1;
    OnigRegion *region = onig_region_new();
    int r = onig_search(reg, str, str + strlen((const char *)str), str, str + strlen((const char *)str), region, ONIG_OPTION_NONE);
    printf("oniguruma %s match_pos=%d group1=[%d,%d)\n", onig_version(), r, region->beg[1], region->end[1]);
    int ok = (r == 0 && region->beg[1] == 5 && region->end[1] == 9);
    onig_region_free(region, 1);
    onig_free(reg);
    onig_end();
    return ok ? 0 : 2;
}
