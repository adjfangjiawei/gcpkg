-- Atomic build for `ports/llvm-project/llvm/lto` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "LLVMLTO",
    cmake_package = "LLVMLTO",
    cmake_target = "LLVM::LTO",
    pc_name = "llvmlto",
    src_dir = "llvm/lib/LTO",
    include_dirs = { "llvm/include" },
    install_headers = {
        { src = "llvm/include/llvm/LTO", dst = "llvm/LTO" },
    },
}
