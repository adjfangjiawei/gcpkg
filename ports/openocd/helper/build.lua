return load_local("../_common.lua").atom({
    atom_name = "helper",
    lib_name = "ocd_helper",
    cmake_package = "openocd_helper",
    cmake_target = "OpenOCD::helper",
})
