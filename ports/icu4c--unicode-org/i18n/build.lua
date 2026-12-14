local common = load_local("../_common.lua")
return {
    build = common.assemble_component({
        lib_name = "icui18n",
        atoms = common.I18N_ATOMS,
        link_deps = { { id = "ports/icu4c--unicode-org/uc", lib = "icuuc" }, { id = "ports/icu4c--unicode-org/stubdata", lib = "icudata" } },
        cmake_package = "ICUI18N",
        cmake_target = "ICU::i18n",
        pc_name = "icu-i18n",
        description = "ICU4C Internationalization library (libicui18n)",
    }),
}
