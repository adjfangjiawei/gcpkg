-- Atomic build for `ports/llvm-project/llvm/option` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "LLVMOption",
    cmake_package = "LLVMOption",
    cmake_target = "LLVM::Option",
    pc_name = "llvmoption",
    src_dir = "llvm/lib/Option",
    include_dirs = { "llvm/include" },
    install_headers = {
        { src = "llvm/include/llvm/Option", dst = "llvm/Option" },
    },
}
