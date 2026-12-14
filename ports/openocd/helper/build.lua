return dofile(assert(debug.getinfo(1, "S").source:match("^@?(.*)[/\\][^/\\]+$")) .. "/../_common.lua").atom({
    atom_name = "helper",
    lib_name = "ocd_helper",
    cmake_package = "openocd_helper",
    cmake_target = "OpenOCD::helper",
})
