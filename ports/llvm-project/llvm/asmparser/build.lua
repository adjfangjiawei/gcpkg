-- Atomic build for `ports/llvm-project/llvm/asmparser` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "LLVMAsmParser",
    cmake_package = "LLVMAsmParser",
    cmake_target = "LLVM::AsmParser",
    pc_name = "llvmasmparser",
    src_dir = "llvm/lib/AsmParser",
    include_dirs = { "llvm/include" },
    install_headers = {
        { src = "llvm/include/llvm/AsmParser", dst = "llvm/AsmParser" },
    },
}
