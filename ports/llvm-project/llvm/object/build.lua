-- Atomic build for `ports/llvm-project/llvm/object` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "LLVMObject",
    cmake_package = "LLVMObject",
    cmake_target = "LLVM::Object",
    pc_name = "llvmobject",
    src_dir = "llvm/lib/Object",
    include_dirs = { "llvm/include" },
    install_headers = {
        { src = "llvm/include/llvm/Object", dst = "llvm/Object" },
    },
}
