return dofile(assert(debug.getinfo(1, "S").source:match("^@?(.*)[/\\][^/\\]+$")) .. "/../_common.lua").atom({
    atom_name = "rtos",
    lib_name = "ocd_rtos",
    cmake_package = "openocd_rtos",
    cmake_target = "OpenOCD::rtos",
})
