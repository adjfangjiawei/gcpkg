-- Atomic build for `ports/llvm-project/lld/coff` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "lldCOFF",
    cmake_package = "lldCOFF",
    cmake_target = "LLD::COFF",
    pc_name = "lldcoff",
    src_dir = "lld/COFF",
    tablegen_key = "lld/coff",
    include_dirs = { "lld/include", "lld/COFF", "llvm/include" },
}
