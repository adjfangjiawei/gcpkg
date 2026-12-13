-- Atomic build for `ports/llvm-project/clang/analysis` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "clangAnalysis",
    cmake_package = "clangAnalysis",
    cmake_target = "Clang::Analysis",
    pc_name = "clanganalysis",
    src_dir = "clang/lib/Analysis",
    include_dirs = { "clang/include", "llvm/include" },
    install_headers = {
        { src = "clang/include/clang/Analysis", dst = "clang/Analysis" },
    },
}
