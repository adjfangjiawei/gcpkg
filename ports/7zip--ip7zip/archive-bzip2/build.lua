local common = load_local("../_common.lua")
return common.atom_lib {
    atom_name = "archive-bzip2",
    lib_name = "7z_arc_bzip2",
    languages = "CXX",
    sources = { "CPP/7zip/Archive/BZip2Handler.cpp" },
}
