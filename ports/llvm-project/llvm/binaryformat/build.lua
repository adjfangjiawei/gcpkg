-- Atomic build for `ports/llvm-project/llvm/binaryformat` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "LLVMBinaryFormat",
    cmake_package = "LLVMBinaryFormat",
    cmake_target = "LLVM::BinaryFormat",
    pc_name = "llvmbinaryformat",
    src_dir = "llvm/lib/BinaryFormat",
    include_dirs = { "llvm/include" },
    install_headers = {
        { src = "llvm/include/llvm/BinaryFormat", dst = "llvm/BinaryFormat" },
    },
}
