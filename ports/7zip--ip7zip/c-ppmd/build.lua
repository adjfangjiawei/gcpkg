local common = load_local("../_common.lua")
return common.atom_lib {
    atom_name = "c-ppmd",
    lib_name = "7z_c_ppmd",
    languages = "C",
    sources = { "C/Ppmd7.c", "C/Ppmd7Dec.c", "C/Ppmd7Enc.c", "C/Ppmd8.c", "C/Ppmd8Dec.c", "C/Ppmd8Enc.c" },
    optional_sources = { "C/Ppmd7aDec.c" },
}
