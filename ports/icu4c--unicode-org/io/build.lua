local common = load_local("../_common.lua")
return {
    build = common.assemble_component({
        lib_name = "icuio",
        atoms = common.IO_ATOMS,
        link_deps = { { id = "ports/icu4c--unicode-org/i18n", lib = "icui18n" }, { id = "ports/icu4c--unicode-org/uc", lib = "icuuc" }, { id = "ports/icu4c--unicode-org/stubdata", lib = "icudata" } },
        cmake_package = "ICUIO",
        cmake_target = "ICU::io",
        pc_name = "icu-io",
        description = "ICU4C I/O library (libicuio)",
    }),
}
