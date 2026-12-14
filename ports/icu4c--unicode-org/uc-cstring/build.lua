local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-cstring",
        component = "common",
        lib_name = "icu_uc_cstring",
        sources = { "common/cstr.cpp", "common/cstring.cpp", "common/cwchar.cpp", "common/uinvchar.cpp", "common/util.cpp" },
        cmake_package = "ICUUcCstring",
        cmake_target = "ICU::uc_cstring",
        pc_name = "icu-uc-cstring",
        description = "Atomic ICU4C Common unit uc-cstring",
    }),
}
