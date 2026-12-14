local common = load_local("../_common.lua")
return common.atom_lib {
    atom_name = "c-bcj",
    lib_name = "7z_c_bcj",
    languages = "C",
    sources = { "C/Bcj2.c", "C/Bcj2Enc.c", "C/Bra.c", "C/Bra86.c", "C/BraIA64.c" },
}
