local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-locale-capi",
        component = "common",
        lib_name = "icu_uc_locale_capi",
        sources = { "common/uloc.cpp", "common/uloc_keytype.cpp", "common/uloc_tag.cpp", "common/ulocale.cpp", "common/ulocbuilder.cpp" },
        cmake_package = "ICUUcLocaleCapi",
        cmake_target = "ICU::uc_locale_capi",
        pc_name = "icu-uc-locale-4",
        description = "Atomic ICU4C Common unit uc-locale-capi",
    }),
}
