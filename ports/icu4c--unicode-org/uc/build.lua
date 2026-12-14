local common = load_local("../_common.lua")
return {
    build = common.assemble_component({
        lib_name = "icuuc",
        atoms = common.UC_ATOMS,
        link_deps = { { id = "ports/icu4c--unicode-org/stubdata", lib = "icudata" } },
        cmake_package = "ICUUC",
        cmake_target = "ICU::uc",
        pc_name = "icu-uc",
        description = "ICU4C Common library (libicuuc)",
    }),
}
