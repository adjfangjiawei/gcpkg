#define SOKOL_IMPL
#define SOKOL_DUMMY_BACKEND
#include <sokol_gfx.h>
#include <assert.h>
#include <stdio.h>

int main(void) {
    sg_desc desc = { 0 };
    sg_setup(&desc);
    assert(sg_isvalid());

    static const float verts[] = { 0.0f, 0.5f, 0.5f, -0.5f, -0.5f, -0.5f };
    sg_buffer_desc vbd = { 0 };
    vbd.data.ptr = verts;
    vbd.data.size = sizeof(verts);
    vbd.label = "triangle-vertices";
    sg_buffer vb = sg_make_buffer(&vbd);
    assert(sg_query_buffer_state(vb) == SG_RESOURCESTATE_VALID);

    sg_destroy_buffer(vb);
    sg_shutdown();
    assert(!sg_isvalid());
    printf("sokol_gfx dummy backend lifecycle verified (buffer created & destroyed)\n");
    return 0;
}
