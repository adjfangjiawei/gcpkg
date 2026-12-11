#include <wasmtime.h>
#include <stdio.h>

int main(void) {
    wasm_engine_t *engine = wasm_engine_new();
    if (!engine) return 1;
    wasmtime_store_t *store = wasmtime_store_new(engine, NULL, NULL);
    if (!store) { wasm_engine_delete(engine); return 2; }
    printf("wasmtime-c engine+store ok\n");
    wasmtime_store_delete(store);
    wasm_engine_delete(engine);
    return 0;
}
