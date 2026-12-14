local common = load_local("../_common.lua")
return common.atom_lib {
    atom_name = "c-crc",
    lib_name = "7z_c_crc",
    languages = "C",
    sources = { "C/7zCrc.c", "C/7zCrcOpt.c", "C/XzCrc64.c", "C/XzCrc64Opt.c" },
}
