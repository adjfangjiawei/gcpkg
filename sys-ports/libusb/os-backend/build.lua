return dofile(assert(debug.getinfo(1, "S").source:match("^@?(.*)[/\\][^/\\]+$")) .. "/../_common.lua").atom({
    atom_name = "os-backend",
    lib_name = "usb_os",
    cmake_package = "libusb_os",
    cmake_target = "libusb::os",
})
