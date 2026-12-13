-- Atomic build for `ports/llvm-project/llvm/tools/llvm-objdump` (Section 7 — ZERO monolith configure).
local common = load_local("../../../_common.lua")

return common.component {
    kind = "executable",
    lib_name = "llvm-objdump",
    bin_symlinks = { "llvm-otool" },
    src_dir = "llvm/tools/llvm-objdump",
    include_dirs = { "llvm/include" },
}
