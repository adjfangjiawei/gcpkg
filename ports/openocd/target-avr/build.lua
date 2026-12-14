local common = load_local("../_common.lua")
return common.atom({
    atom_name = "target-avr",
    lib_name = "ocd_target_avr",
    cmake_package = "openocd_target_avr",
    cmake_target = "OpenOCD::target_avr",
})
