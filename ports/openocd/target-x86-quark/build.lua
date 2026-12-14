local common = load_local("../_common.lua")
return common.atom({
    atom_name = "target-x86-quark",
    lib_name = "ocd_target_x86_quark",
    cmake_package = "openocd_target_x86_quark",
    cmake_target = "OpenOCD::target_x86_quark",
})
