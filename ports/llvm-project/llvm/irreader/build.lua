-- Atomic build for `ports/llvm-project/llvm/irreader` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "LLVMIRReader",
    cmake_package = "LLVMIRReader",
    cmake_target = "LLVM::IRReader",
    pc_name = "llvmirreader",
    src_dir = "llvm/lib/IRReader",
    include_dirs = { "llvm/include" },
    install_headers = {
        { src = "llvm/include/llvm/IRReader", dst = "llvm/IRReader" },
    },
}
