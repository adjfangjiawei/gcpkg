return dofile(assert(debug.getinfo(1, "S").source:match("^@?(.*)[/\\][^/\\]+$")) .. "/../_common.lua").atom({
    atom_name = "flash-nand",
    lib_name = "ocd_flash_nand",
    cmake_package = "openocd_flash_nand",
    cmake_target = "OpenOCD::flash_nand",
})
