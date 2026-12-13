-- Atomic build for `ports/llvm-project/lld/macho` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "lldMachO",
    cmake_package = "lldMachO",
    cmake_target = "LLD::MachO",
    pc_name = "lldmacho",
    src_dir = "lld/MachO",
    tablegen_key = "lld/macho",
    include_dirs = { "lld/include", "lld/MachO", "llvm/include" },
}
