-- Atomic build for `ports/llvm-project/llvm/debuginfo/btf` (Section 7 — ZERO monolith configure).
local common = load_local("../../../_common.lua")

return common.component {
    lib_name = "LLVMDebugInfoBTF",
    cmake_package = "LLVMDebugInfoBTF",
    cmake_target = "LLVM::DebugInfoBTF",
    pc_name = "llvmdebuginfobtf",
    src_dir = "llvm/lib/DebugInfo/BTF",
    include_dirs = { "llvm/include" },
    install_headers = {
        { src = "llvm/include/llvm/DebugInfo/BTF", dst = "llvm/DebugInfo/BTF" },
    },
}
