local common = load_local("../_common.lua")
return common.atom({
    atom_name = "target-dsp56k",
    lib_name = "ocd_target_dsp56k",
    cmake_package = "openocd_target_dsp56k",
    cmake_target = "OpenOCD::target_dsp56k",
})
