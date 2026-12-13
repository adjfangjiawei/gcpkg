-- Atomic build for `ports/llvm-project/llvm/transforms/ipo` (Section 7 — ZERO monolith configure).
local common = load_local("../../../_common.lua")

return common.component {
    lib_name = "LLVMipo",
    cmake_package = "LLVMipo",
    cmake_target = "LLVM::ipo",
    pc_name = "llvmipo",
    src_dir = "llvm/lib/Transforms/IPO",
    include_dirs = { "llvm/include" },
    install_headers = {
        { src = "llvm/include/llvm/Transforms/IPO", dst = "llvm/Transforms/IPO" },
    },
}
