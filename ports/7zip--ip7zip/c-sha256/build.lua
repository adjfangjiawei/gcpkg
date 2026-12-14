local common = load_local("../_common.lua")
return common.atom_lib {
    atom_name = "c-sha256",
    lib_name = "7z_c_sha256",
    languages = "C",
    sources = { "C/Sha256.c", "C/Sha256Opt.c" },
    optional_sources = { "C/Sha256Prepare.c", "C/Sha512.c", "C/Sha512Opt.c", "C/Sha512Prepare.c", "C/Sha3.c", "C/Md5.c" },
}
