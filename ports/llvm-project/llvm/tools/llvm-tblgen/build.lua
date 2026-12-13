-- Atomic build for `ports/llvm-project/llvm/tools/llvm-tblgen` (Section 7 — ZERO monolith configure).
local common = load_local("../../../_common.lua")

return common.component {
    kind = "executable",
    lib_name = "llvm-tblgen",
    src_dir = "llvm/utils/TableGen",
    extra_src_dirs = {
        "llvm/utils/TableGen/Common",
        "llvm/utils/TableGen/Basic",
    },
    include_dirs = {
        "llvm/include",
        "llvm/utils/TableGen",
        "llvm/utils/TableGen/Common",
        "llvm/utils/TableGen/Basic",
    },
}
