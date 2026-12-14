return load_local("../_common.lua").atom({
    atom_name = "core",
    lib_name = "usb_core",
    cmake_package = "libusb_core",
    cmake_target = "libusb::core",
    sources = { "core.c", "descriptor.c", "hotplug.c", "strerror.c" },
})
