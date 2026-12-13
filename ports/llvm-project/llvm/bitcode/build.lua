-- Atomic build for `ports/llvm-project/llvm/bitcode` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "LLVMBitReader",
    cmake_package = "LLVMBitReader",
    cmake_target = "LLVM::BitReader",
    pc_name = "llvmbitreader",
    src_dir = "llvm/lib/Bitcode/Reader",
    extra_src_dirs = { "llvm/lib/Bitcode/Writer" },
    include_dirs = { "llvm/include" },
    install_headers = {
        { src = "llvm/include/llvm/Bitcode", dst = "llvm/Bitcode" },
    },
}
