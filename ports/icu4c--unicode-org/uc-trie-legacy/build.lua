local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-trie-legacy",
        component = "common",
        lib_name = "icu_uc_trie_legacy",
        sources = { "common/utrie2.cpp", "common/utrie2_builder.cpp", "common/utrie_swap.cpp" },
        cmake_package = "ICUUcTrieLegacy",
        cmake_target = "ICU::uc_trie_legacy",
        pc_name = "icu-uc-trie-3",
        description = "Atomic ICU4C Common unit uc-trie-legacy",
    }),
}
