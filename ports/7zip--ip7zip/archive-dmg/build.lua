local common = load_local("../_common.lua")
return common.atom_lib {
    atom_name = "archive-dmg",
    lib_name = "7z_arc_dmg",
    languages = "CXX",
    sources = { "CPP/7zip/Archive/DmgHandler.cpp" },
}
