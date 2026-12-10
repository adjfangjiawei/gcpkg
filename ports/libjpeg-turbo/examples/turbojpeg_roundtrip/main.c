#include <turbojpeg.h>
#include <stdio.h>

int main(void) {
    unsigned char img[32 * 32 * 3];
    for (int i = 0; i < 32 * 32 * 3; ++i) img[i] = (unsigned char)((i * 7) & 0xff);
    tjhandle comp = tjInitCompress();
    unsigned char *jpeg = NULL;
    unsigned long jpeg_sz = 0;
    if (tjCompress2(comp, img, 32, 0, 32, TJPF_RGB, &jpeg, &jpeg_sz, TJSAMP_444, 85, 0) != 0) return 1;
    tjhandle dec = tjInitDecompress();
    int w = 0, h = 0, subsamp = 0, cs = 0;
    if (tjDecompressHeader3(dec, jpeg, jpeg_sz, &w, &h, &subsamp, &cs) != 0) return 2;
    printf("turbojpeg %dx%d size=%lu\n", w, h, jpeg_sz);
    tjFree(jpeg);
    tjDestroy(comp);
    tjDestroy(dec);
    return (w == 32 && h == 32 && jpeg_sz > 100) ? 0 : 3;
}
