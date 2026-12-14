local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-trie-1",
        component = "common",
        lib_name = "icu_uc_trie_1",
        sources = { "common/bytestrie.cpp", "common/bytestriebuilder.cpp", "common/bytestrieiterator.cpp", "common/stringtriebuilder.cpp", "common/ucharstrie.cpp" },
        cmake_package = "ICUUcTrie1",
        cmake_target = "ICU::uc_trie_1",
        pc_name = "icu-uc-trie-1",
        description = "Atomic ICU4C Common unit uc-trie-1",
    }),
}
