local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-msgfmt2-serializer",
        component = "i18n",
        lib_name = "icu_i18n_msgfmt2_serializer",
        sources = { "i18n/messageformat2_serializer.cpp" },
        cmake_package = "ICUI18nMsgfmt2Serializer",
        cmake_target = "ICU::i18n_msgfmt2_serializer",
        pc_name = "icu-i18n-msgfmt2-3",
        description = "Atomic ICU4C i18n unit i18n-msgfmt2-serializer",
    }),
}
