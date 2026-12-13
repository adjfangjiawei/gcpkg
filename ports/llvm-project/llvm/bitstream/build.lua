-- Atomic build for `ports/llvm-project/llvm/bitstream` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "LLVMBitstreamReader",
    cmake_package = "LLVMBitstreamReader",
    cmake_target = "LLVM::BitstreamReader",
    pc_name = "llvmbitstreamreader",
    src_dir = "llvm/lib/Bitstream/Reader",
    include_dirs = { "llvm/include" },
    install_headers = {
        { src = "llvm/include/llvm/Bitstream", dst = "llvm/Bitstream" },
    },
}
