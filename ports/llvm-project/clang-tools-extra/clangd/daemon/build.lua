-- Atomic build for `ports/llvm-project/clang-tools-extra/clangd/daemon` (Section 7 — ZERO monolith configure).
local common = load_local("../../../_common.lua")

return common.component {
    kind = "executable",
    lib_name = "clangd",
    src_dir = "clang-tools-extra/clangd/tool",
    extra_src_dirs = { "clang-tools-extra/clangd" },
    include_dirs = { "clang/include", "llvm/include" },
}
