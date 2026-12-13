-- Atomic build for `ports/llvm-project/clang/frontend` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "clangFrontend",
    cmake_package = "clangFrontend",
    cmake_target = "Clang::Frontend",
    pc_name = "clangfrontend",
    src_dir = "clang/lib/Frontend",
    include_dirs = { "clang/include", "llvm/include" },
    install_headers = {
        { src = "clang/include/clang/Frontend", dst = "clang/Frontend" },
    },
}
