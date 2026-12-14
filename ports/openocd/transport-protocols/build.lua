return dofile(assert(debug.getinfo(1, "S").source:match("^@?(.*)[/\\][^/\\]+$")) .. "/../_common.lua").atom({
    atom_name = "transport-protocols",
    lib_name = "ocd_transport_protocols",
    cmake_package = "openocd_transport_protocols",
    cmake_target = "OpenOCD::transport_protocols",
})
