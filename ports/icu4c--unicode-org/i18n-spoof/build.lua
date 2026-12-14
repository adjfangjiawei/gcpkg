local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-spoof",
        component = "i18n",
        lib_name = "icu_i18n_spoof",
        sources = { "i18n/scriptset.cpp", "i18n/uspoof.cpp", "i18n/uspoof_build.cpp", "i18n/uspoof_conf.cpp", "i18n/uspoof_impl.cpp" },
        cmake_package = "ICUI18nSpoof",
        cmake_target = "ICU::i18n_spoof",
        pc_name = "icu-i18n-spoof",
        description = "Atomic ICU4C i18n unit i18n-spoof",
    }),
}
