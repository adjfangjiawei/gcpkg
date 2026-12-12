#include <ffi.h>
#include <stdio.h>

static void bind_cb(ffi_cif *cif, void *ret, void **args, void *user_data) {
    (void)cif;
    int x = *(int *)args[0];
    int factor = *(int *)user_data;
    *(ffi_arg *)ret = (ffi_arg)(x * factor);
}

int main(void) {
    ffi_cif cif;
    ffi_type *arg_types[1] = { &ffi_type_sint };
    void *code = NULL;
    ffi_closure *cl = (ffi_closure *)ffi_closure_alloc(sizeof(ffi_closure), &code);
    if (!cl) return 1;
    int factor = 7;
    if (ffi_prep_cif(&cif, FFI_DEFAULT_ABI, 1, &ffi_type_sint, arg_types) != FFI_OK) return 2;
    if (ffi_prep_closure_loc(cl, &cif, bind_cb, &factor, code) != FFI_OK) return 3;
    int (*fn)(int) = (int (*)(int))code;
    int res = fn(6);
    printf("closure(6) = %d\n", res);
    ffi_closure_free(cl);
    return res == 42 ? 0 : 4;
}
