-- Atomic build for `ports/llvm-project/llvm/target/riscv` (Section 7 — ZERO monolith configure).
local common = load_local("../../../_common.lua")

return common.component {
    lib_name = "LLVMRISCVCodeGen",
    cmake_package = "LLVMRISCVCodeGen",
    cmake_target = "LLVM::RISCVCodeGen",
    pc_name = "llvmriscvcodegen",
    src_dir = "llvm/lib/Target/RISCV",
    include_dirs = { "llvm/include" },
}
