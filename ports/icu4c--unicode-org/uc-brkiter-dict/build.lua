local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-brkiter-dict",
        component = "common",
        lib_name = "icu_uc_brkiter_dict",
        sources = { "common/brkeng.cpp", "common/brkiter.cpp", "common/dictbe.cpp", "common/dictionarydata.cpp", "common/filteredbrk.cpp" },
        cmake_package = "ICUUcBrkiterDict",
        cmake_target = "ICU::uc_brkiter_dict",
        pc_name = "icu-uc-brkiter-1",
        description = "Atomic ICU4C Common unit uc-brkiter-dict",
    }),
}
