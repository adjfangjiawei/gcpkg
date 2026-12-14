return load_local("../_common.lua").atom({
    atom_name = "transport-protocols",
    lib_name = "ocd_transport_protocols",
    cmake_package = "openocd_transport_protocols",
    cmake_target = "OpenOCD::transport_protocols",
})
