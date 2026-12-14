local common = load_local("../_common.lua")
return common.atom_lib {
    atom_name = "archive-split",
    lib_name = "7z_arc_split",
    languages = "CXX",
    sources = { "CPP/7zip/Archive/SplitHandler.cpp" },
}
