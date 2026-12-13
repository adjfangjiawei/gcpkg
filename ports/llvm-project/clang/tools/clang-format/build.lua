-- Atomic build for `ports/llvm-project/clang/tools/clang-format` (Section 7 — ZERO monolith configure).
local common = load_local("../../../_common.lua")

return common.component {
    kind = "executable",
    lib_name = "clang-format",
    src_dir = "clang/tools/clang-format",
    include_dirs = { "clang/include", "llvm/include" },
}
