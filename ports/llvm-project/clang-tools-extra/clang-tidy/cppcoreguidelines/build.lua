-- Atomic build for `ports/llvm-project/clang-tools-extra/clang-tidy/cppcoreguidelines` (Section 7 — ZERO monolith configure).
local common = load_local("../../../_common.lua")

return common.component {
    lib_name = "clangTidyCppCoreGuidelinesModule",
    cmake_package = "clangTidyCppCoreGuidelinesModule",
    cmake_target = "ClangTidy::CppCoreGuidelines",
    pc_name = "clangtidycppcoreguidelinesmodule",
    src_dir = "clang-tools-extra/clang-tidy/cppcoreguidelines",
    include_dirs = { "clang/include", "llvm/include" },
}
