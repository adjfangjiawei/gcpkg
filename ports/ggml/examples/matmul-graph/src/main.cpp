#include <ggml.h>
#include <ggml-cpu.h>
#include <cmath>
#include <iostream>

int main() {
    struct ggml_init_params params = { 4 * 1024 * 1024, nullptr, false };
    struct ggml_context *ctx = ggml_init(params);
    struct ggml_tensor *a = ggml_new_tensor_2d(ctx, GGML_TYPE_F32, 2, 2);
    struct ggml_tensor *b = ggml_new_tensor_2d(ctx, GGML_TYPE_F32, 2, 2);
    float *ad = (float *)a->data;
    float *bd = (float *)b->data;
    ad[0]=1; ad[1]=2; ad[2]=3; ad[3]=4;
    bd[0]=5; bd[1]=6; bd[2]=7; bd[3]=8;

    struct ggml_tensor *c = ggml_mul_mat(ctx, a, b);
    struct ggml_cgraph *gf = ggml_new_graph(ctx);
    ggml_build_forward_expand(gf, c);
    ggml_graph_compute_with_ctx(ctx, gf, 1);

    float *cd = (float *)c->data;
    float expected0 = 1*5 + 2*6;
    if (std::fabs(cd[0] - expected0) > 1e-4f) { ggml_free(ctx); return 1; }
    std::cout << "ggml matmul OK: c[0]=" << cd[0] << " c[1]=" << cd[1] << "\n";
    ggml_free(ctx);
    return 0;
}
