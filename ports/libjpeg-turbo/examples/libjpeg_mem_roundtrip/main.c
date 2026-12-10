#include <stdio.h>
#include <stdlib.h>
#include <jpeglib.h>

int main(void) {
    unsigned char img[16 * 16 * 3];
    for (int i = 0; i < 16 * 16 * 3; ++i) img[i] = (unsigned char)(i % 256);

    struct jpeg_compress_struct cinfo;
    struct jpeg_error_mgr jerr;
    unsigned char *outbuf = NULL;
    unsigned long outsize = 0;
    cinfo.err = jpeg_std_error(&jerr);
    jpeg_create_compress(&cinfo);
    jpeg_mem_dest(&cinfo, &outbuf, &outsize);
    cinfo.image_width = 16;
    cinfo.image_height = 16;
    cinfo.input_components = 3;
    cinfo.in_color_space = JCS_RGB;
    jpeg_set_defaults(&cinfo);
    jpeg_start_compress(&cinfo, TRUE);
    while (cinfo.next_scanline < cinfo.image_height) {
        JSAMPROW row = &img[cinfo.next_scanline * 16 * 3];
        jpeg_write_scanlines(&cinfo, &row, 1);
    }
    jpeg_finish_compress(&cinfo);
    jpeg_destroy_compress(&cinfo);

    struct jpeg_decompress_struct dinfo;
    dinfo.err = jpeg_std_error(&jerr);
    jpeg_create_decompress(&dinfo);
    jpeg_mem_src(&dinfo, outbuf, outsize);
    jpeg_read_header(&dinfo, TRUE);
    printf("jpeg %ux%u compressed=%lu bytes\n", dinfo.image_width, dinfo.image_height, outsize);
    int ok = (dinfo.image_width == 16 && dinfo.image_height == 16 && outsize > 100);
    jpeg_destroy_decompress(&dinfo);
    free(outbuf);
    return ok ? 0 : 1;
}
