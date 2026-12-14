local common = load_local("../_common.lua")
return common.atom({
    atom_name = "target-mips32",
    lib_name = "ocd_target_mips32",
    cmake_package = "openocd_target_mips32",
    cmake_target = "OpenOCD::target_mips32",
})
