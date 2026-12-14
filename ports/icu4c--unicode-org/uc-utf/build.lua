local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-utf",
        component = "common",
        lib_name = "icu_uc_utf",
        sources = { "common/chariter.cpp", "common/uchriter.cpp", "common/uiter.cpp", "common/utext.cpp", "common/utf_impl.cpp" },
        cmake_package = "ICUUcUtf",
        cmake_target = "ICU::uc_utf",
        pc_name = "icu-uc-utf",
        description = "Atomic ICU4C Common unit uc-utf",
    }),
}
