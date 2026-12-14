local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-uniset-core",
        component = "common",
        lib_name = "icu_uc_uniset_core",
        sources = { "common/bmpset.cpp", "common/static_unicode_sets.cpp", "common/unifilt.cpp", "common/unifunct.cpp", "common/uniset.cpp" },
        cmake_package = "ICUUcUnisetCore",
        cmake_target = "ICU::uc_uniset_core",
        pc_name = "icu-uc-uniset-1",
        description = "Atomic ICU4C Common unit uc-uniset-core",
    }),
}
