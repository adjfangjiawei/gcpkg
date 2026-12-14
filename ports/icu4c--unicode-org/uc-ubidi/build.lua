local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-ubidi",
        component = "common",
        lib_name = "icu_uc_ubidi",
        sources = { "common/ubidi.cpp", "common/ubidi_props.cpp", "common/ubidiln.cpp", "common/ubiditransform.cpp", "common/ubidiwrt.cpp" },
        cmake_package = "ICUUcUbidi",
        cmake_target = "ICU::uc_ubidi",
        pc_name = "icu-uc-ubidi",
        description = "Atomic ICU4C Common unit uc-ubidi",
    }),
}
