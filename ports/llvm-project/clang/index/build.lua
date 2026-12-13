-- Atomic build for `ports/llvm-project/clang/index` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "clangIndex",
    cmake_package = "clangIndex",
    cmake_target = "Clang::Index",
    pc_name = "clangindex",
    src_dir = "clang/lib/Index",
    include_dirs = { "clang/include", "llvm/include" },
    install_headers = {
        { src = "clang/include/clang/Index", dst = "clang/Index" },
    },
}
