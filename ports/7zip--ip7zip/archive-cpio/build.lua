local common = load_local("../_common.lua")
return common.atom_lib {
    atom_name = "archive-cpio",
    lib_name = "7z_arc_cpio",
    languages = "CXX",
    sources = { "CPP/7zip/Archive/CpioHandler.cpp" },
}
