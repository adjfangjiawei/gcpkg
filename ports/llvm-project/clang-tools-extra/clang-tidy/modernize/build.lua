-- Atomic build for `ports/llvm-project/clang-tools-extra/clang-tidy/modernize` (Section 7 — ZERO monolith configure).
local common = load_local("../../../_common.lua")

return common.component {
    lib_name = "clangTidyModernizeModule",
    cmake_package = "clangTidyModernizeModule",
    cmake_target = "ClangTidy::Modernize",
    pc_name = "clangtidymodernizemodule",
    src_dir = "clang-tools-extra/clang-tidy/modernize",
    include_dirs = { "clang/include", "llvm/include" },
}
