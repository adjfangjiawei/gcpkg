return load_local("../_common.lua").atom({
    atom_name = "server",
    lib_name = "ocd_server",
    cmake_package = "openocd_server",
    cmake_target = "OpenOCD::server",
})
