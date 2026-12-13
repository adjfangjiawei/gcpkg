-- Atomic build for `ports/llvm-project/clang/driver` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "clangDriver",
    cmake_package = "clangDriver",
    cmake_target = "Clang::Driver",
    pc_name = "clangdriver",
    src_dir = "clang/lib/Driver",
    include_dirs = { "clang/include", "llvm/include" },
    install_headers = {
        { src = "clang/include/clang/Driver", dst = "clang/Driver" },
    },
}
