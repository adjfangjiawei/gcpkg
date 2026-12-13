-- Atomic build for `ports/llvm-project/llvm/debuginfo/symbolize` (Section 7 — ZERO monolith configure).
local common = load_local("../../../_common.lua")

return common.component {
    lib_name = "LLVMSymbolize",
    cmake_package = "LLVMSymbolize",
    cmake_target = "LLVM::Symbolize",
    pc_name = "llvmsymbolize",
    src_dir = "llvm/lib/DebugInfo/Symbolize",
    include_dirs = { "llvm/include" },
    install_headers = {
        { src = "llvm/include/llvm/DebugInfo/Symbolize", dst = "llvm/DebugInfo/Symbolize" },
    },
}
