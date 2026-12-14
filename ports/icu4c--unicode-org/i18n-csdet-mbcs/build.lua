local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-csdet-mbcs",
        component = "i18n",
        lib_name = "icu_i18n_csdet_mbcs",
        sources = { "i18n/csdetect.cpp", "i18n/csmatch.cpp", "i18n/csr2022.cpp", "i18n/csrecog.cpp", "i18n/csrmbcs.cpp" },
        cmake_package = "ICUI18nCsdetMbcs",
        cmake_target = "ICU::i18n_csdet_mbcs",
        pc_name = "icu-i18n-csdet-1",
        description = "Atomic ICU4C i18n unit i18n-csdet-mbcs",
    }),
}
