return dofile(assert(debug.getinfo(1, "S").source:match("^@?(.*)[/\\][^/\\]+$")) .. "/../_common.lua").atom({
    atom_name = "server",
    lib_name = "ocd_server",
    cmake_package = "openocd_server",
    cmake_target = "OpenOCD::server",
})
