local common = load_local("../_common.lua")
return common.atom({
    atom_name = "target-openrisc-tap",
    lib_name = "ocd_target_openrisc_tap",
    cmake_package = "openocd_target_openrisc_tap",
    cmake_target = "OpenOCD::target_openrisc_tap",
})
