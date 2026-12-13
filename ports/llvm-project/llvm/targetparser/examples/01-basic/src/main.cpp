#include <llvm/TargetParser/Triple.h>
#include <cassert>
#include <cstdio>

int main() {
    llvm::Triple t("aarch64-unknown-linux-gnu");
    assert(t.getArch() == llvm::Triple::aarch64);
    assert(t.getOS() == llvm::Triple::Linux);
    assert(t.isArch64Bit());
    assert(t.isGNUEnvironment());
    std::printf("triple=%s arch=%s os=%s\n", t.str().c_str(), t.getArchName().str().c_str(), t.getOSName().str().c_str());
    return 0;
}
