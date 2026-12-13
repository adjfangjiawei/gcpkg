-- Atomic build for `ports/llvm-project/clang/parse` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "clangParse",
    cmake_package = "clangParse",
    cmake_target = "Clang::Parse",
    pc_name = "clangparse",
    src_dir = "clang/lib/Parse",
    include_dirs = { "clang/include", "llvm/include" },
    install_headers = {
        { src = "clang/include/clang/Parse", dst = "clang/Parse" },
    },
}
