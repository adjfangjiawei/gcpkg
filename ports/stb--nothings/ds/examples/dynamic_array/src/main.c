#define STB_DS_IMPLEMENTATION
#include <stb_ds.h>
#include <assert.h>
#include <stdio.h>

int main(void) {
    /* 1. Dynamic array */
    int *arr = NULL;
    arrput(arr, 10);
    arrput(arr, 20);
    arrput(arr, 30);
    assert(arrlen(arr) == 3 && arr[0] + arr[1] + arr[2] == 60);
    arrfree(arr);

    /* 2. String-keyed hash map */
    struct { char *key; int value; } *map = NULL;
    shput(map, "alpha", 1);
    shput(map, "beta", 2);
    assert(shlen(map) == 2 && shget(map, "alpha") == 1 && shget(map, "beta") == 2);
    shfree(map);

    printf("stb_ds dynamic array + string hash map OK\n");
    return 0;
}
