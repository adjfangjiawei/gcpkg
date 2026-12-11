#include <assert.h>
#include <capstone/capstone.h>
#include <stdint.h>
#include <stdio.h>

int main(void) {
    csh handle;
    assert(cs_open(CS_ARCH_X86, CS_MODE_64, &handle) == CS_ERR_OK);
    // push rbp; mov rbp, rsp; mov eax, 42; pop rbp; ret
    const uint8_t code[] = {0x55, 0x48, 0x89, 0xe5, 0xb8, 0x2a, 0x00, 0x00, 0x00, 0x5d, 0xc3};
    cs_insn *insn = NULL;
    size_t count = cs_disasm(handle, code, sizeof(code), 0x1000, 0, &insn);
    assert(count == 5);
    for (size_t i = 0; i < count; ++i) {
        printf("0x%lx: %s %s\n", (unsigned long)insn[i].address, insn[i].mnemonic, insn[i].op_str);
    }
    cs_free(insn, count);
    cs_close(&handle);
    return 0;
}
