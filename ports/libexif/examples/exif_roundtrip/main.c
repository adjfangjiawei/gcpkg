#include <libexif/exif-data.h>
#include <stdio.h>
#include <stdlib.h>

int main(void) {
    ExifData *ed = exif_data_new();
    if (!ed) return 1;
    exif_data_set_byte_order(ed, EXIF_BYTE_ORDER_INTEL);
    ExifEntry *e = exif_entry_new();
    exif_content_add_entry(ed->ifd[EXIF_IFD_0], e);
    exif_entry_initialize(e, EXIF_TAG_ORIENTATION);
    exif_entry_unref(e);
    unsigned char *raw = NULL;
    unsigned int sz = 0;
    exif_data_save_data(ed, &raw, &sz);
    ExifData *re = exif_data_new_from_data(raw, sz);
    printf("tag=%s saved=%u reloaded=%d\n", exif_tag_get_name(EXIF_TAG_ORIENTATION), sz, re != NULL);
    if (re) exif_data_unref(re);
    free(raw);
    exif_data_unref(ed);
    return (sz > 0 && re != NULL) ? 0 : 2;
}
