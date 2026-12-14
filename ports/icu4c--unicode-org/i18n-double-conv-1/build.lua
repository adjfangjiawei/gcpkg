local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-double-conv-1",
        component = "i18n",
        lib_name = "icu_i18n_double_conv_1",
        sources = { "i18n/double-conversion-bignum-dtoa.cpp", "i18n/double-conversion-bignum.cpp", "i18n/double-conversion-cached-powers.cpp", "i18n/double-conversion-double-to-string.cpp", "i18n/double-conversion-fast-dtoa.cpp" },
        cmake_package = "ICUI18nDoubleConv1",
        cmake_target = "ICU::i18n_double_conv_1",
        pc_name = "icu-i18n-double-conv-1",
        description = "Atomic ICU4C i18n unit i18n-double-conv-1",
    }),
}
