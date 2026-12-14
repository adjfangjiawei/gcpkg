local common = load_local("../_common.lua")
return common.atom_lib {
    atom_name = "archive-pe",
    lib_name = "7z_arc_pe",
    languages = "CXX",
    sources = { "CPP/7zip/Archive/PeHandler.cpp" },
}
