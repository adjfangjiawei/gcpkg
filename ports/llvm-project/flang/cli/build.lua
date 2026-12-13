-- Atomic build for `ports/llvm-project/flang/cli` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    kind = "executable",
    lib_name = "flang",
    src_dir = "flang/tools/flang-driver",
    include_dirs = { "flang/include", "llvm/include" },
}
