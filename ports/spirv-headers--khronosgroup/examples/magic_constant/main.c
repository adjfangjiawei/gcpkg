#include <spirv/unified1/spirv.h>
#include <stdio.h>

int main(void) {
    printf("spirv-headers magic=0x%x version=0x%x\n", SpvMagicNumber, SpvVersion);
    return SpvMagicNumber == 0x07230203u ? 0 : 1;
}
