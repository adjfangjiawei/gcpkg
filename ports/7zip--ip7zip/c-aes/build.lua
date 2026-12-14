local common = load_local("../_common.lua")
return common.atom_lib {
    atom_name = "c-aes",
    lib_name = "7z_c_aes",
    languages = "C",
    sources = { "C/Aes.c", "C/AesOpt.c" },
}
