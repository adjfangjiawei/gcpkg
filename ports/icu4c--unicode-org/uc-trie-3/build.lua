local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-trie-3",
        component = "common",
        lib_name = "icu_uc_trie_3",
        sources = { "common/utrie2.cpp", "common/utrie2_builder.cpp", "common/utrie_swap.cpp" },
        cmake_package = "ICUUcTrie3",
        cmake_target = "ICU::uc_trie_3",
        pc_name = "icu-uc-trie-3",
        description = "Atomic ICU4C Common unit uc-trie-3",
    }),
}
