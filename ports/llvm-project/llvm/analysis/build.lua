-- Atomic build for `ports/llvm-project/llvm/analysis` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "LLVMAnalysis",
    cmake_package = "LLVMAnalysis",
    cmake_target = "LLVM::Analysis",
    pc_name = "llvmanalysis",
    src_dir = "llvm/lib/Analysis",
    include_dirs = { "llvm/include" },
    install_headers = {
        { src = "llvm/include/llvm/Analysis", dst = "llvm/Analysis" },
    },
}
