#include <fribidi.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    /* Mix of Latin and Hebrew (U+05D0 Alef, U+05D1 Bet) */
    const FriBidiChar logical[] = { 'A', ' ', 0x05D0, 0x05D1, ' ', 'Z' };
    const FriBidiStrIndex len = 6;
    FriBidiChar visual[8] = {0};
    FriBidiParType base_dir = FRIBIDI_PAR_LTR;
    FriBidiLevel max_lvl = fribidi_log2vis(logical, len, &base_dir, visual, NULL, NULL, NULL);
    if (max_lvl == 0 || visual[2] != 0x05D1 || visual[3] != 0x05D0) return 1;
    printf("fribidi log2vis OK: max_level=%d version=%s\n", (int)max_lvl, fribidi_version_info);
    return 0;
}
