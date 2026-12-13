-- Atomic build for `ports/llvm-project/llvm/target/arm` (Section 7 — ZERO monolith configure).
local common = load_local("../../../_common.lua")

return common.component {
    lib_name = "LLVMARMCodeGen",
    cmake_package = "LLVMARMCodeGen",
    cmake_target = "LLVM::ARMCodeGen",
    pc_name = "llvmarmcodegen",
    src_dir = "llvm/lib/Target/ARM",
    include_dirs = { "llvm/include" },
}
