local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-locale-matcher",
        component = "common",
        lib_name = "icu_uc_locale_matcher",
        sources = { "common/localebuilder.cpp", "common/localematcher.cpp", "common/localeprioritylist.cpp", "common/locavailable.cpp", "common/locbased.cpp" },
        cmake_package = "ICUUcLocaleMatcher",
        cmake_target = "ICU::uc_locale_matcher",
        pc_name = "icu-uc-locale-1",
        description = "Atomic ICU4C Common unit uc-locale-matcher",
    }),
}
