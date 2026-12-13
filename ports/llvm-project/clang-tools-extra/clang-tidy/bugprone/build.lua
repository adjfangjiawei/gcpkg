-- Atomic build for `ports/llvm-project/clang-tools-extra/clang-tidy/bugprone` (Section 7 — ZERO monolith configure).
local common = load_local("../../../_common.lua")

return common.component {
    lib_name = "clangTidyBugproneModule",
    cmake_package = "clangTidyBugproneModule",
    cmake_target = "ClangTidy::Bugprone",
    pc_name = "clangtidybugpronemodule",
    src_dir = "clang-tools-extra/clang-tidy/bugprone",
    include_dirs = { "clang/include", "llvm/include" },
}
