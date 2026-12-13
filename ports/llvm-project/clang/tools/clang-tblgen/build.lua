-- Atomic build for `ports/llvm-project/clang/tools/clang-tblgen` (Section 7 — ZERO monolith configure).
local common = load_local("../../../_common.lua")

return common.component {
    kind = "executable",
    lib_name = "clang-tblgen",
    src_dir = "clang/utils/TableGen",
    include_dirs = { "clang/include", "clang/utils/TableGen" },
}
