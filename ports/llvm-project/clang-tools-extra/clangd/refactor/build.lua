-- Atomic build for `ports/llvm-project/clang-tools-extra/clangd/refactor` (Section 7 — ZERO monolith configure).
local common = load_local("../../../_common.lua")

return common.component {
    lib_name = "clangdRefactor",
    cmake_package = "clangdRefactor",
    cmake_target = "Clangd::Refactor",
    pc_name = "clangdrefactor",
    src_dir = "clang-tools-extra/clangd/refactor",
    include_dirs = { "clang/include", "llvm/include" },
}
