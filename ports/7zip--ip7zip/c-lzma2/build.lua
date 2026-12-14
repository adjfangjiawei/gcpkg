local common = load_local("../_common.lua")
return common.atom_lib {
    atom_name = "c-lzma2",
    lib_name = "7z_c_lzma2",
    languages = "C",
    sources = { "C/Lzma2Dec.c", "C/Lzma2DecMt.c", "C/Lzma2Enc.c", "C/Xz.c", "C/XzDec.c", "C/XzEnc.c", "C/XzIn.c" },
}
