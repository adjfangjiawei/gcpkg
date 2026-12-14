local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-csdet-unicode",
        component = "i18n",
        lib_name = "icu_i18n_csdet_unicode",
        sources = { "i18n/csrsbcs.cpp", "i18n/csrucode.cpp", "i18n/csrutf8.cpp", "i18n/inputext.cpp", "i18n/ucsdet.cpp" },
        cmake_package = "ICUI18nCsdetUnicode",
        cmake_target = "ICU::i18n_csdet_unicode",
        pc_name = "icu-i18n-csdet-2",
        description = "Atomic ICU4C i18n unit i18n-csdet-unicode",
    }),
}
