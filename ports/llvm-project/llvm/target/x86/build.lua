-- Atomic build for `ports/llvm-project/llvm/target/x86` (Section 7 — ZERO monolith configure).
local common = load_local("../../../_common.lua")

return common.component {
    lib_name = "LLVMX86CodeGen",
    cmake_package = "LLVMX86CodeGen",
    cmake_target = "LLVM::X86CodeGen",
    pc_name = "llvmx86codegen",
    src_dir = "llvm/lib/Target/X86",
    include_dirs = { "llvm/include" },
}
