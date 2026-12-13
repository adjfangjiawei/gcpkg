-- Atomic build for `ports/llvm-project/lld/elf` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "lldELF",
    cmake_package = "lldELF",
    cmake_target = "LLD::ELF",
    pc_name = "lldelf",
    src_dir = "lld/ELF",
    tablegen_key = "lld/elf",
    include_dirs = { "lld/include", "lld/ELF", "llvm/include" },
}
