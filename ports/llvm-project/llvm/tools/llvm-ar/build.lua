-- Atomic build for `ports/llvm-project/llvm/tools/llvm-ar` (Section 7 — ZERO monolith configure).
local common = load_local("../../../_common.lua")

return common.component {
    kind = "executable",
    lib_name = "llvm-ar",
    bin_symlinks = { "llvm-ranlib", "llvm-lib", "llvm-dlltool" },
    src_dir = "llvm/tools/llvm-ar",
    include_dirs = { "llvm/include" },
}
