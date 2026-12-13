-- Atomic build for `ports/llvm-project/llvm/lineeditor` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "LLVMLineEditor",
    cmake_package = "LLVMLineEditor",
    cmake_target = "LLVM::LineEditor",
    pc_name = "llvmlineeditor",
    src_dir = "llvm/lib/LineEditor",
    include_dirs = { "llvm/include" },
    install_headers = {
        { src = "llvm/include/llvm/LineEditor", dst = "llvm/LineEditor" },
    },
}
