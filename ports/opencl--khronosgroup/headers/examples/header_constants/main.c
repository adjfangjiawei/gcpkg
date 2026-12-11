#include <CL/cl.h>
#include <stdio.h>

int main(void) {
    printf("OpenCL header CL_SUCCESS=%d CL_DEVICE_TYPE_GPU=%d\n", CL_SUCCESS, (int)CL_DEVICE_TYPE_GPU);
    return CL_SUCCESS == 0 ? 0 : 1;
}
