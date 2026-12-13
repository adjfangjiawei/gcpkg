-- Atomic build for `ports/llvm-project/clang-tools-extra/clang-rename` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    kind = "executable",
    lib_name = "clang-rename",
    src_dir = "clang-tools-extra/clang-rename/tool",
    include_dirs = { "clang/include", "llvm/include" },
}
