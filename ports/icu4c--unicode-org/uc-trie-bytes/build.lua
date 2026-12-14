local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-trie-bytes",
        component = "common",
        lib_name = "icu_uc_trie_bytes",
        sources = { "common/bytestrie.cpp", "common/bytestriebuilder.cpp", "common/bytestrieiterator.cpp", "common/stringtriebuilder.cpp", "common/ucharstrie.cpp" },
        cmake_package = "ICUUcTrieBytes",
        cmake_target = "ICU::uc_trie_bytes",
        pc_name = "icu-uc-trie-1",
        description = "Atomic ICU4C Common unit uc-trie-bytes",
    }),
}
