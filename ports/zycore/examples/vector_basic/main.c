#include <Zycore/Vector.h>
#include <stdio.h>

int main(void) {
    ZyanVector vec;
    if (!ZYAN_SUCCESS(ZyanVectorInit(&vec, sizeof(int), 4, ZYAN_NULL))) return 1;
    int v1 = 10, v2 = 32;
    ZyanVectorPushBack(&vec, &v1);
    ZyanVectorPushBack(&vec, &v2);
    int *p1 = (int *)ZyanVectorGet(&vec, 0);
    int *p2 = (int *)ZyanVectorGet(&vec, 1);
    int sum = (*p1) + (*p2);
    printf("zycore vector size=%zu sum=%d\n", (size_t)vec.size, sum);
    ZyanVectorDestroy(&vec);
    return sum == 42 ? 0 : 2;
}
