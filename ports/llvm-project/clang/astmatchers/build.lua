-- Atomic build for `ports/llvm-project/clang/astmatchers` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "clangASTMatchers",
    cmake_package = "clangASTMatchers",
    cmake_target = "Clang::ASTMatchers",
    pc_name = "clangastmatchers",
    src_dir = "clang/lib/ASTMatchers",
    include_dirs = { "clang/include", "llvm/include" },
    install_headers = {
        { src = "clang/include/clang/ASTMatchers", dst = "clang/ASTMatchers" },
    },
}
