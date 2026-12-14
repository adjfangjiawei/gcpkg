local common = load_local("../_common.lua")
return common.atom_lib {
    atom_name = "c-lz",
    lib_name = "7z_c_lz",
    languages = "C",
    sources = { "C/CpuArch.c", "C/Alloc.c", "C/7zStream.c", "C/Sort.c", "C/LzFind.c", "C/LzFindMt.c", "C/LzFindOpt.c" },
    optional_sources = { "C/SwapBytes.c", "C/7zBuf.c", "C/7zBuf2.c" },
}
