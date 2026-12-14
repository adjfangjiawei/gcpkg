local common = load_local("../_common.lua")
return common.atom_lib {
    atom_name = "archive-xz",
    lib_name = "7z_arc_xz",
    languages = "CXX",
    sources = { "CPP/7zip/Archive/XzHandler.cpp" },
}
