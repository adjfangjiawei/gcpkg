#include <assert.h>
#include <capstone/capstone.h>
#include <stdint.h>
#include <stdio.h>

int main(void) {
    csh handle;
    assert(cs_open(CS_ARCH_X86, CS_MODE_64, &handle) == CS_ERR_OK);
    cs_option(handle, CS_OPT_DETAIL, CS_OPT_ON);
    const uint8_t code[] = {0x01, 0xd8}; // add eax, ebx
    cs_insn *insn = NULL;
    size_t count = cs_disasm(handle, code, sizeof(code), 0x4000, 0, &insn);
    assert(count == 1 && insn[0].detail->x86.op_count == 2);
    printf("Capstone detail: %s %s (ops=%u)\n", insn[0].mnemonic, insn[0].op_str, insn[0].detail->x86.op_count);
    cs_free(insn, count);
    cs_close(&handle);
    return 0;
}
