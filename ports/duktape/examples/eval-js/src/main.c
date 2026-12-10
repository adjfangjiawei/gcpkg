#include <duktape.h>
#include <stdio.h>

int main(void) {
    duk_context *ctx = duk_create_heap_default();
    if (!ctx) return 1;
    duk_eval_string(ctx, "var a = [1,2,3,4,5]; a.reduce(function(x,y){return x+y;}, 0);");
    int sum = (int)duk_get_int(ctx, -1);
    duk_destroy_heap(ctx);
    if (sum != 15) return 2;
    printf("duktape eval OK: sum=%d\n", sum);
    return 0;
}
