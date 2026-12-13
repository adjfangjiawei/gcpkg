-- Atomic build for `ports/llvm-project/clang/rewrite` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "clangRewrite",
    cmake_package = "clangRewrite",
    cmake_target = "Clang::Rewrite",
    pc_name = "clangrewrite",
    src_dir = "clang/lib/Rewrite",
    include_dirs = { "clang/include", "llvm/include" },
    install_headers = {
        { src = "clang/include/clang/Rewrite", dst = "clang/Rewrite" },
    },
}
