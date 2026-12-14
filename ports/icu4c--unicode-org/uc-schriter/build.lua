local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-schriter",
        component = "common",
        lib_name = "icu_uc_schriter",
        sources = { "common/edits.cpp", "common/parsepos.cpp", "common/ruleiter.cpp", "common/schriter.cpp", "common/simpleformatter.cpp" },
        cmake_package = "ICUUcSchriter",
        cmake_target = "ICU::uc_schriter",
        pc_name = "icu-uc-schriter",
        description = "Atomic ICU4C Common unit uc-schriter",
    }),
}
