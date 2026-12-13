-- Atomic build for `ports/llvm-project/llvm/target/aarch64` (Section 7 — ZERO monolith configure).
local common = load_local("../../../_common.lua")

return common.component {
    lib_name = "LLVMAArch64CodeGen",
    cmake_package = "LLVMAArch64CodeGen",
    cmake_target = "LLVM::AArch64CodeGen",
    pc_name = "llvmaarch64codegen",
    src_dir = "llvm/lib/Target/AArch64",
    include_dirs = { "llvm/include" },
    install_headers = {
        { src = "llvm/include/llvm/Target", dst = "llvm/Target" },
    },
}
