local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-listfmt",
        component = "i18n",
        lib_name = "icu_i18n_listfmt",
        sources = { "i18n/listformatter.cpp", "i18n/ulistformatter.cpp" },
        cmake_package = "ICUI18nListfmt",
        cmake_target = "ICU::i18n_listfmt",
        pc_name = "icu-i18n-listfmt",
        description = "Atomic ICU4C i18n unit i18n-listfmt",
    }),
}
