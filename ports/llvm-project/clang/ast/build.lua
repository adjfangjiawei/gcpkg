-- Atomic build for `ports/llvm-project/clang/ast` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "clangAST",
    cmake_package = "clangAST",
    cmake_target = "Clang::AST",
    pc_name = "clangast",
    src_dir = "clang/lib/AST",
    include_dirs = { "clang/include", "llvm/include" },
    install_headers = {
        { src = "clang/include/clang/AST", dst = "clang/AST" },
    },
}
