return load_local("../_common.lua").atom({
    atom_name = "flash-nor",
    lib_name = "ocd_flash_nor",
    cmake_package = "openocd_flash_nor",
    cmake_target = "OpenOCD::flash_nor",
})
