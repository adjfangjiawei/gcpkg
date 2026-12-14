local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-msgfmt2-model",
        component = "i18n",
        lib_name = "icu_i18n_msgfmt2_model",
        sources = { "i18n/messageformat2.cpp", "i18n/messageformat2_arguments.cpp", "i18n/messageformat2_checker.cpp", "i18n/messageformat2_data_model.cpp", "i18n/messageformat2_errors.cpp" },
        cmake_package = "ICUI18nMsgfmt2Model",
        cmake_target = "ICU::i18n_msgfmt2_model",
        pc_name = "icu-i18n-msgfmt2-1",
        description = "Atomic ICU4C i18n unit i18n-msgfmt2-model",
    }),
}
