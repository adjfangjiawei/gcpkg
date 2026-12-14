local common = load_local("../_common.lua")
return common.atom_lib {
    atom_name = "c-threads",
    lib_name = "7z_c_threads",
    languages = "C",
    sources = { "C/Threads.c", "C/MtCoder.c", "C/MtDec.c" },
    optional_sources = { "C/DllSecur.c" },
}
