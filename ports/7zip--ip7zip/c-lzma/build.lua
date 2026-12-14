local common = load_local("../_common.lua")
return common.atom_lib {
    atom_name = "c-lzma",
    lib_name = "7z_c_lzma",
    languages = "C",
    sources = { "C/LzmaDec.c", "C/LzmaEnc.c" },
    optional_sources = { "C/Lzma86Dec.c", "C/Lzma86Enc.c", "C/LzmaLib.c" },
}
