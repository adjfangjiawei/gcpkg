local common = load_local("../_common.lua")
return common.atom_lib {
    atom_name = "c-delta",
    lib_name = "7z_c_delta",
    languages = "C",
    sources = { "C/Delta.c" },
}
