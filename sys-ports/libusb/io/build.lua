return load_local("../_common.lua").atom({
    atom_name = "io",
    lib_name = "usb_io",
    cmake_package = "libusb_io",
    cmake_target = "libusb::io",
    sources = { "io.c", "sync.c" },
})
