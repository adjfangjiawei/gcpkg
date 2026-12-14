local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-locale-id",
        component = "common",
        lib_name = "icu_uc_locale_id",
        sources = { "common/locdispnames.cpp", "common/locdistance.cpp", "common/locdspnm.cpp", "common/locid.cpp", "common/loclikely.cpp" },
        cmake_package = "ICUUcLocaleId",
        cmake_target = "ICU::uc_locale_id",
        pc_name = "icu-uc-locale-2",
        description = "Atomic ICU4C Common unit uc-locale-id",
    }),
}
