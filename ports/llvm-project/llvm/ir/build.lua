-- Atomic build for `ports/llvm-project/llvm/ir` (Section 7 — ZERO monolith configure, explicit @host TableGen).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "LLVMCore",
    cmake_package = "LLVMCore",
    cmake_target = "LLVM::Core",
    pc_name = "llvm_core",
    description = "LLVM Core Intermediate Representation library",
    src_dir = "llvm/lib/IR",
    tablegen_key = "llvm/ir",
    include_dirs = { "llvm/include" },
    install_headers = {
        { src = "llvm/include/llvm/IR", dst = "llvm/IR" },
    },
}
