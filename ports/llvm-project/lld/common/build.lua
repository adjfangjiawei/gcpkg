-- Atomic build for `ports/llvm-project/lld/common` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "lldCommon",
    cmake_package = "lldCommon",
    cmake_target = "LLD::Common",
    pc_name = "lldcommon",
    src_dir = "lld/Common",
    include_dirs = { "llvm/include" },
    install_headers = {
        { src = "lld/include/lld", dst = "lld" },
    },
}
