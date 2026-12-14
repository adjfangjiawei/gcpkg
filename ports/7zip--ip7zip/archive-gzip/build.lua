local common = load_local("../_common.lua")
return common.atom_lib {
    atom_name = "archive-gzip",
    lib_name = "7z_arc_gzip",
    languages = "CXX",
    sources = { "CPP/7zip/Archive/GZipHandler.cpp" },
}
