return dofile(assert(debug.getinfo(1, "S").source:match("^@?(.*)[/\\][^/\\]+$")) .. "/../_common.lua").atom({
    atom_name = "target-riscv",
    lib_name = "ocd_target_riscv",
    cmake_package = "openocd_target_riscv",
    cmake_target = "OpenOCD::target_riscv",
})
