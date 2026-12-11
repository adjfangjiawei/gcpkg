#include <gif_lib.h>
#include <stdio.h>

int main(void) {
    int err = 0;
    const char *path = "tiny.gif";
    GifColorType colors[2] = {{255, 0, 0}, {0, 255, 0}};
    ColorMapObject *cmap = GifMakeMapObject(2, colors);
    GifFileType *out = EGifOpenFileName(path, false, &err);
    if (!out) return 1;
    EGifPutScreenDesc(out, 2, 2, 1, 0, cmap);
    EGifPutImageDesc(out, 0, 0, 2, 2, false, NULL);
    GifPixelType row0[2] = {0, 1};
    GifPixelType row1[2] = {1, 0};
    EGifPutLine(out, row0, 2);
    EGifPutLine(out, row1, 2);
    EGifCloseFile(out, &err);
    GifFreeMapObject(cmap);

    GifFileType *in = DGifOpenFileName(path, &err);
    if (!in || DGifSlurp(in) != GIF_OK) return 2;
    int w = in->SWidth, h = in->SHeight;
    GifByteType p01 = in->SavedImages[0].RasterBits[1];
    DGifCloseFile(in, &err);
    remove(path);
    if (w != 2 || h != 2 || p01 != 1) return 3;
    printf("libgif encode+decode OK: %dx%d pixel[0,1]=%u\n", w, h, p01);
    return 0;
}
