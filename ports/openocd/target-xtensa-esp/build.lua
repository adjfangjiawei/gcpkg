return load_local("../_common.lua").atom({
    atom_name = "target-xtensa-esp",
    lib_name = "ocd_target_xtensa_esp",
    cmake_package = "openocd_target_xtensa_esp",
    cmake_target = "OpenOCD::target_xtensa_esp",
})
