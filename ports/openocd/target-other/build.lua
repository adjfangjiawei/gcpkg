return dofile(assert(debug.getinfo(1, "S").source:match("^@?(.*)[/\\][^/\\]+$")) .. "/../_common.lua").atom({
    atom_name = "target-other",
    lib_name = "ocd_target_other",
    cmake_package = "openocd_target_other",
    cmake_target = "OpenOCD::target_other",
})
