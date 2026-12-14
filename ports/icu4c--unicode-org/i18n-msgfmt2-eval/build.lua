local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "i18n-msgfmt2-eval",
        component = "i18n",
        lib_name = "icu_i18n_msgfmt2_eval",
        sources = { "i18n/messageformat2_evaluation.cpp", "i18n/messageformat2_formattable.cpp", "i18n/messageformat2_formatter.cpp", "i18n/messageformat2_function_registry.cpp", "i18n/messageformat2_parser.cpp" },
        cmake_package = "ICUI18nMsgfmt2Eval",
        cmake_target = "ICU::i18n_msgfmt2_eval",
        pc_name = "icu-i18n-msgfmt2-2",
        description = "Atomic ICU4C i18n unit i18n-msgfmt2-eval",
    }),
}
