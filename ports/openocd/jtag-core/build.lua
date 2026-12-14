return dofile(assert(debug.getinfo(1, "S").source:match("^@?(.*)[/\\][^/\\]+$")) .. "/../_common.lua").atom({
    atom_name = "jtag-core",
    lib_name = "ocd_jtag_core",
    cmake_package = "openocd_jtag_core",
    cmake_target = "OpenOCD::jtag_core",
    extra_inc_deps = { "sys-ports/libusb/libusb-1.0" },
})
