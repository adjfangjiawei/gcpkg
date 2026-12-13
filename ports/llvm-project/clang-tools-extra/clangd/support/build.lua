-- Atomic build for `ports/llvm-project/clang-tools-extra/clangd/support` (Section 7 — ZERO monolith configure).
local common = load_local("../../../_common.lua")

return common.component {
    lib_name = "clangdSupport",
    cmake_package = "clangdSupport",
    cmake_target = "Clangd::Support",
    pc_name = "clangdsupport",
    src_dir = "clang-tools-extra/clangd/support",
    include_dirs = { "clang/include", "llvm/include" },
}
