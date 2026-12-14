local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-brkiter-1",
        component = "common",
        lib_name = "icu_uc_brkiter_1",
        sources = { "common/brkeng.cpp", "common/brkiter.cpp", "common/dictbe.cpp", "common/dictionarydata.cpp", "common/filteredbrk.cpp" },
        cmake_package = "ICUUcBrkiter1",
        cmake_target = "ICU::uc_brkiter_1",
        pc_name = "icu-uc-brkiter-1",
        description = "Atomic ICU4C Common unit uc-brkiter-1",
    }),
}
