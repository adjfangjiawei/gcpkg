-- Atomic build for `ports/llvm-project/llvm/transforms/instcombine` (Section 7 — ZERO monolith configure).
local common = load_local("../../../_common.lua")

return common.component {
    lib_name = "LLVMInstCombine",
    cmake_package = "LLVMInstCombine",
    cmake_target = "LLVM::InstCombine",
    pc_name = "llvminstcombine",
    src_dir = "llvm/lib/Transforms/InstCombine",
    include_dirs = { "llvm/include" },
    install_headers = {
        { src = "llvm/include/llvm/Transforms/InstCombine", dst = "llvm/Transforms/InstCombine" },
    },
}
