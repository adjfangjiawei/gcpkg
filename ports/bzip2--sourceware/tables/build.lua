local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        name = "tables",
        lib_name = "bz2_tables",
        cmake_package = "bzip2_tables",
        cmake_target = "tables",
        pc_name = "bzip2-tables",
        pc_description = "Atomic bzip2 CRC and randomization lookup tables",
        sources = { "crctable.c", "randtable.c" },
    }),
}
