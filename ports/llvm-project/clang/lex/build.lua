-- Atomic build for `ports/llvm-project/clang/lex` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "clangLex",
    cmake_package = "clangLex",
    cmake_target = "Clang::Lex",
    pc_name = "clang_lex",
    description = "Clang C/C++/ObjC preprocessor and lexer library",
    src_dir = "clang/lib/Lex",
    include_dirs = { "clang/include" },
    install_headers = {
        { src = "clang/include/clang/Lex", dst = "clang/Lex" },
    },
}
