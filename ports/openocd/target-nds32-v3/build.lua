local common = load_local("../_common.lua")
return common.atom({
    atom_name = "target-nds32-v3",
    lib_name = "ocd_target_nds32_v3",
    cmake_package = "openocd_target_nds32_v3",
    cmake_target = "OpenOCD::target_nds32_v3",
})
