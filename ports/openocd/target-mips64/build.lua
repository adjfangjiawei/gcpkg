local common = load_local("../_common.lua")
return common.atom({
    atom_name = "target-mips64",
    lib_name = "ocd_target_mips64",
    cmake_package = "openocd_target_mips64",
    cmake_target = "OpenOCD::target_mips64",
})
