#include <ggml.h>
#include <ggml-cpu.h>
#include <cmath>
#include <iostream>

int main() {
    struct ggml_init_params params = { 2 * 1024 * 1024, nullptr, false };
    struct ggml_context *ctx = ggml_init(params);
    struct ggml_tensor *x = ggml_new_tensor_1d(ctx, GGML_TYPE_F32, 4);
    float *xd = (float *)x->data;
    xd[0] = -3.0f; xd[1] = 0.0f; xd[2] = 2.5f; xd[3] = -1.0f;
    struct ggml_tensor *y = ggml_relu(ctx, x);
    struct ggml_cgraph *gf = ggml_new_graph(ctx);
    ggml_build_forward_expand(gf, y);
    ggml_graph_compute_with_ctx(ctx, gf, 1);
    float *yd = (float *)y->data;
    if (yd[0] != 0.0f || std::fabs(yd[2] - 2.5f) > 1e-5f) { ggml_free(ctx); return 1; }
    std::cout << "ggml ReLU OK: [" << yd[0] << ", " << yd[1] << ", " << yd[2] << ", " << yd[3] << "]\n";
    ggml_free(ctx);
    return 0;
}
