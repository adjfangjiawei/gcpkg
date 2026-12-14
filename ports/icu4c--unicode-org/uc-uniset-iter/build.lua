local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-uniset-iter",
        component = "common",
        lib_name = "icu_uc_uniset_iter",
        sources = { "common/usetiter.cpp" },
        cmake_package = "ICUUcUnisetIter",
        cmake_target = "ICU::uc_uniset_iter",
        pc_name = "icu-uc-uniset-3",
        description = "Atomic ICU4C Common unit uc-uniset-iter",
    }),
}
