-- Atomic build for `ports/llvm-project/llvm/mc` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "LLVMMC",
    cmake_package = "LLVMMC",
    cmake_target = "LLVM::MC",
    pc_name = "llvmmc",
    src_dir = "llvm/lib/MC",
    include_dirs = { "llvm/include" },
    install_headers = {
        { src = "llvm/include/llvm/MC", dst = "llvm/MC" },
    },
}
