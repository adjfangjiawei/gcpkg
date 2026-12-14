local common = load_local("../_common.lua")
return common.atom({
    atom_name = "target-arc",
    lib_name = "ocd_target_arc",
    cmake_package = "openocd_target_arc",
    cmake_target = "OpenOCD::target_arc",
})
