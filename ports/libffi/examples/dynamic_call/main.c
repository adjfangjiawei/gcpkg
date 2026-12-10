#include <ffi.h>
#include <stdio.h>

static int add_mul(int a, int b) { return a * 10 + b; }

int main(void) {
    ffi_cif cif;
    ffi_type *args[2] = { &ffi_type_sint, &ffi_type_sint };
    if (ffi_prep_cif(&cif, FFI_DEFAULT_ABI, 2, &ffi_type_sint, args) != FFI_OK) return 1;
    int a = 4, b = 2, rc = 0;
    void *vals[2] = { &a, &b };
    ffi_call(&cif, FFI_FN(add_mul), &rc, vals);
    printf("ffi_call result=%d\n", rc);
    return rc == 42 ? 0 : 2;
}
