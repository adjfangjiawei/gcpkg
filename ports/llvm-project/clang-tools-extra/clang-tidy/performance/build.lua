-- Atomic build for `ports/llvm-project/clang-tools-extra/clang-tidy/performance` (Section 7 — ZERO monolith configure).
local common = load_local("../../../_common.lua")

return common.component {
    lib_name = "clangTidyPerformanceModule",
    cmake_package = "clangTidyPerformanceModule",
    cmake_target = "ClangTidy::Performance",
    pc_name = "clangtidyperformancemodule",
    src_dir = "clang-tools-extra/clang-tidy/performance",
    include_dirs = { "clang/include", "llvm/include" },
}
