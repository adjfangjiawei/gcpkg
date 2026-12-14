local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-trie-codepoint",
        component = "common",
        lib_name = "icu_uc_trie_codepoint",
        sources = { "common/ucharstriebuilder.cpp", "common/ucharstrieiterator.cpp", "common/ucptrie.cpp", "common/umutablecptrie.cpp", "common/utrie.cpp" },
        cmake_package = "ICUUcTrieCodepoint",
        cmake_target = "ICU::uc_trie_codepoint",
        pc_name = "icu-uc-trie-2",
        description = "Atomic ICU4C Common unit uc-trie-codepoint",
    }),
}
