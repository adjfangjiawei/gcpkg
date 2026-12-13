-- Atomic build for `ports/llvm-project/clang/tools/driver` (Section 7 — ZERO monolith configure).
local common = load_local("../../../_common.lua")

return common.component {
    kind = "executable",
    lib_name = "clang",
    bin_symlinks = { "clang++", "clang-cl", "clang-cpp" },
    src_dir = "clang/tools/driver",
    include_dirs = { "clang/include", "llvm/include" },
}
