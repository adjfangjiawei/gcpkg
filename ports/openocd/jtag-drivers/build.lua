return dofile(assert(debug.getinfo(1, "S").source:match("^@?(.*)[/\\][^/\\]+$")) .. "/../_common.lua").atom({
    atom_name = "jtag-drivers",
    lib_name = "ocd_jtag_drivers",
    cmake_package = "openocd_jtag_drivers",
    cmake_target = "OpenOCD::jtag_drivers",
    extra_inc_deps = { "sys-ports/libusb/libusb-1.0", "ports/openocd/libjaylink" },
})
