-- Atomic build for `ports/llvm-project/bolt` (Section 7 — ZERO monolith configure).
local common = load_local("../_common.lua")

return common.component {
    kind = "executable",
    lib_name = "llvm-bolt",
    src_dir = "bolt/tools/driver",
    extra_src_dirs = { "bolt/lib/Core" },
    include_dirs = { "bolt/include", "llvm/include" },
}
