local common = load_local("../_common.lua")
return common.atom_lib {
    atom_name = "c-sha1",
    lib_name = "7z_c_sha1",
    languages = "C",
    sources = { "C/Sha1.c", "C/Sha1Opt.c" },
    optional_sources = { "C/Sha1Prepare.c" },
}
