return load_local("../_common.lua").atom({
    atom_name = "rtos",
    lib_name = "ocd_rtos",
    cmake_package = "openocd_rtos",
    cmake_target = "OpenOCD::rtos",
})
