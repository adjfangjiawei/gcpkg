#include <duktape.h>
#include <stdio.h>

static duk_ret_t native_mul(duk_context *ctx) {
    double a = duk_require_number(ctx, 0);
    double b = duk_require_number(ctx, 1);
    duk_push_number(ctx, a * b);
    return 1;
}

int main(void) {
    duk_context *ctx = duk_create_heap_default();
    duk_push_c_function(ctx, native_mul, 2);
    duk_put_global_string(ctx, "mul");
    duk_eval_string(ctx, "JSON.stringify({product: mul(6, 7)})");
    const char *s = duk_get_string(ctx, -1);
    printf("duktape native binding OK: %s\n", s);
    duk_destroy_heap(ctx);
    return 0;
}
