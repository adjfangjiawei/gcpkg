-- Atomic build for `ports/llvm-project/llvm/codegen` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "LLVMCodeGen",
    cmake_package = "LLVMCodeGen",
    cmake_target = "LLVM::CodeGen",
    pc_name = "llvmcodegen",
    src_dir = "llvm/lib/CodeGen",
    tablegen_key = "llvm/codegen",
    include_dirs = { "llvm/include" },
    install_headers = {
        { src = "llvm/include/llvm/CodeGen", dst = "llvm/CodeGen" },
    },
}
