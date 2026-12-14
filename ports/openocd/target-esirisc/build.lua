local common = load_local("../_common.lua")
return common.atom({
    atom_name = "target-esirisc",
    lib_name = "ocd_target_esirisc",
    cmake_package = "openocd_target_esirisc",
    cmake_target = "OpenOCD::target_esirisc",
})
