-- Atomic build for `ports/llvm-project/llvm/textapi` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "LLVMTextAPI",
    cmake_package = "LLVMTextAPI",
    cmake_target = "LLVM::TextAPI",
    pc_name = "llvmtextapi",
    src_dir = "llvm/lib/TextAPI",
    include_dirs = { "llvm/include" },
    install_headers = {
        { src = "llvm/include/llvm/TextAPI", dst = "llvm/TextAPI" },
    },
}
