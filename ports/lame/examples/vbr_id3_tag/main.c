#include <lame/lame.h>
#include <stdio.h>

int main(void) {
    lame_global_flags *gfp = lame_init();
    if (!gfp) return 1;
    lame_set_VBR(gfp, vbr_default);
    lame_set_VBR_q(gfp, 4);
    id3tag_init(gfp);
    id3tag_v2_only(gfp);
    id3tag_set_title(gfp, "gcpkg tone");
    id3tag_set_artist(gfp, "gcpkg");
    if (lame_init_params(gfp) < 0) return 2;
    unsigned char tag[512];
    size_t sz = lame_get_id3v2_tag(gfp, tag, sizeof(tag));
    printf("VBR=%d id3v2_bytes=%zu\n", (int)lame_get_VBR(gfp), sz);
    lame_close(gfp);
    return sz > 10 ? 0 : 3;
}
