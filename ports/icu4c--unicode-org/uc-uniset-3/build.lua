local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-uniset-3",
        component = "common",
        lib_name = "icu_uc_uniset_3",
        sources = { "common/usetiter.cpp" },
        cmake_package = "ICUUcUniset3",
        cmake_target = "ICU::uc_uniset_3",
        pc_name = "icu-uc-uniset-3",
        description = "Atomic ICU4C Common unit uc-uniset-3",
    }),
}
