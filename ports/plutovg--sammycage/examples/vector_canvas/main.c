#include <plutovg/plutovg.h>
#include <stdio.h>

int main(void) {
    plutovg_surface_t* surf = plutovg_surface_create(64, 64);
    if (!surf) return 1;
    plutovg_canvas_t* canvas = plutovg_canvas_create(surf);
    plutovg_canvas_set_rgb(canvas, 0.2f, 0.6f, 0.9f);
    plutovg_canvas_fill_rect(canvas, 8.0f, 8.0f, 48.0f, 48.0f);
    int w = plutovg_surface_get_width(surf);
    int h = plutovg_surface_get_height(surf);
    plutovg_canvas_destroy(canvas);
    plutovg_surface_destroy(surf);
    printf("plutovg surface=%dx%d ok\n", w, h);
    return (w == 64 && h == 64) ? 0 : 2;
}
