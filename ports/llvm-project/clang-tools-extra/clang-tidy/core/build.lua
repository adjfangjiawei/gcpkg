-- Atomic build for `ports/llvm-project/clang-tools-extra/clang-tidy/core` (Section 7 — ZERO monolith configure).
local common = load_local("../../../_common.lua")

return common.component {
    lib_name = "clangTidy",
    cmake_package = "clangTidy",
    cmake_target = "ClangTidy::Core",
    pc_name = "clangtidy",
    src_dir = "clang-tools-extra/clang-tidy",
    extra_src_dirs = { "clang-tools-extra/clang-tidy/utils" },
    include_dirs = { "clang/include", "llvm/include" },
    install_headers = {
        { src = "clang-tools-extra/clang-tidy", dst = "clang-tidy" },
    },
}
