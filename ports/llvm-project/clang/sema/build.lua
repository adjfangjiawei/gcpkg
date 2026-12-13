-- Atomic build for `ports/llvm-project/clang/sema` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "clangSema",
    cmake_package = "clangSema",
    cmake_target = "Clang::Sema",
    pc_name = "clangsema",
    src_dir = "clang/lib/Sema",
    include_dirs = { "clang/include", "llvm/include" },
    install_headers = {
        { src = "clang/include/clang/Sema", dst = "clang/Sema" },
    },
}
