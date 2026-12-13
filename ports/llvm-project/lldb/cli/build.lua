-- Atomic build for `ports/llvm-project/lldb/cli` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    kind = "executable",
    lib_name = "lldb",
    src_dir = "lldb/tools/driver",
    include_dirs = { "clang/include", "lldb/include", "llvm/include" },
}
