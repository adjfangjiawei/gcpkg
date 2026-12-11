#define STB_DS_IMPLEMENTATION
#include <stb_ds.h>
#include <stdio.h>

int main(void) {
    int* arr = NULL;
    arrput(arr, 10);
    arrput(arr, 20);
    arrput(arr, 30);
    int sum = arr[0] + arr[1] + arr[2];
    printf("stb-ds len=%td sum=%d\n", arrlen(arr), sum);
    arrfree(arr);
    return sum == 60 ? 0 : 1;
}
