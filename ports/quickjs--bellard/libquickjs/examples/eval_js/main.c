#include <quickjs.h>
#include <stdio.h>

int main(void) {
    JSRuntime *rt = JS_NewRuntime();
    JSContext *ctx = JS_NewContext(rt);
    const char *code = "[1,2,3,4,5].reduce((a,b) => a + b, 0)";
    JSValue val = JS_Eval(ctx, code, 37, "<eval>", JS_EVAL_TYPE_GLOBAL);
    int32_t res = 0;
    JS_ToInt32(ctx, &res, val);
    JS_FreeValue(ctx, val);
    JS_FreeContext(ctx);
    JS_FreeRuntime(rt);
    printf("libquickjs eval=%d ok\n", res);
    return (res == 15) ? 0 : 1;
}
