local common = load_local("../_common.lua")
return common.atom_lib {
    atom_name = "archive-rpm",
    lib_name = "7z_arc_rpm",
    languages = "CXX",
    sources = { "CPP/7zip/Archive/RpmHandler.cpp" },
}
