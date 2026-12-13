-- Atomic build for `ports/llvm-project/clang-tools-extra/modularize` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    kind = "executable",
    lib_name = "modularize",
    src_dir = "clang-tools-extra/modularize",
    include_dirs = { "clang/include", "llvm/include" },
}
