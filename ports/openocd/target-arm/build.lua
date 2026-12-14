return dofile(assert(debug.getinfo(1, "S").source:match("^@?(.*)[/\\][^/\\]+$")) .. "/../_common.lua").atom({
    atom_name = "target-arm",
    lib_name = "ocd_target_arm",
    cmake_package = "openocd_target_arm",
    cmake_target = "OpenOCD::target_arm",
})
