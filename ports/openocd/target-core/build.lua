return dofile(assert(debug.getinfo(1, "S").source:match("^@?(.*)[/\\][^/\\]+$")) .. "/../_common.lua").atom({
    atom_name = "target-core",
    lib_name = "ocd_target_core",
    cmake_package = "openocd_target_core",
    cmake_target = "OpenOCD::target_core",
})
