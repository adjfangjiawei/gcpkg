local common = load_local("../_common.lua")
return common.atom_lib {
    atom_name = "archive-elf",
    lib_name = "7z_arc_elf",
    languages = "CXX",
    sources = { "CPP/7zip/Archive/ElfHandler.cpp" },
}
