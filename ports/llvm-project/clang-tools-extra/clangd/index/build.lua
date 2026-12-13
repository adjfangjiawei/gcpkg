-- Atomic build for `ports/llvm-project/clang-tools-extra/clangd/index` (Section 7 — ZERO monolith configure).
local common = load_local("../../../_common.lua")

return common.component {
    lib_name = "clangdIndex",
    cmake_package = "clangdIndex",
    cmake_target = "Clangd::Index",
    pc_name = "clangdindex",
    src_dir = "clang-tools-extra/clangd/index",
    include_dirs = { "clang/include", "llvm/include" },
}
