-- Atomic build for `ports/llvm-project/clang-tools-extra/clang-tidy/readability` (Section 7 — ZERO monolith configure).
local common = load_local("../../../_common.lua")

return common.component {
    lib_name = "clangTidyReadabilityModule",
    cmake_package = "clangTidyReadabilityModule",
    cmake_target = "ClangTidy::Readability",
    pc_name = "clangtidyreadabilitymodule",
    src_dir = "clang-tools-extra/clang-tidy/readability",
    include_dirs = { "clang/include", "llvm/include" },
}
