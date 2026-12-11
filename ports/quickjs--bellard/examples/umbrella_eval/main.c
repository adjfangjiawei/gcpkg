#include <quickjs.h>
#include <stdio.h>

int main(void) {
    JSRuntime *rt = JS_NewRuntime();
    JSContext *ctx = JS_NewContext(rt);
    JSValue val = JS_Eval(ctx, "6 * 7", 5, "<eval>", JS_EVAL_TYPE_GLOBAL);
    int32_t res = 0;
    JS_ToInt32(ctx, &res, val);
    JS_FreeValue(ctx, val);
    JS_FreeContext(ctx);
    JS_FreeRuntime(rt);
    printf("quickjs umbrella eval=%d ok\n", res);
    return (res == 42) ? 0 : 1;
}
