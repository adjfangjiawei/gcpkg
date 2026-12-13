-- Atomic build for `ports/llvm-project/clang/libclang` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "clang",
    cmake_package = "clang",
    cmake_target = "Clang::libclang",
    pc_name = "clang",
    src_dir = "clang/tools/libclang",
    include_dirs = { "clang/include", "llvm/include" },
    install_headers = {
        { src = "clang/include/clang-c", dst = "clang-c" },
    },
}
