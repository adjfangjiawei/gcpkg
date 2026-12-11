#include <scsi/sg_lib.h>
#include <stdio.h>

int main(void) {
    char buf[128];
    sg_get_opcode_name(0x12, 0, 0, sizeof(buf), buf);
    printf("sg3_utils version=%s opcode(0x12)=%s\n", sg_lib_version(), buf);
    return buf[0] != '\0' ? 0 : 1;
}
