local common = load_local("../_common.lua")
return common.atom({
    atom_name = "target-nds32-core",
    lib_name = "ocd_target_nds32_core",
    cmake_package = "openocd_target_nds32_core",
    cmake_target = "OpenOCD::target_nds32_core",
})
