#include <dcgm_agent.h>
#include <dcgm_errors.h>
#include <stdio.h>

int main(void) {
    dcgmReturn_t ok = DCGM_ST_OK;
    printf("dcgm sdk header ok=%d struct_ver=%u\n", (int)ok, (unsigned)dcgmConnectV2Params_version);
    return (ok == DCGM_ST_OK) ? 0 : 1;
}
