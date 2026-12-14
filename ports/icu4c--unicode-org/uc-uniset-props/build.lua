local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-uniset-props",
        component = "common",
        lib_name = "icu_uc_uniset_props",
        sources = { "common/uniset_closure.cpp", "common/uniset_props.cpp", "common/unisetspan.cpp", "common/uset.cpp", "common/uset_props.cpp" },
        cmake_package = "ICUUcUnisetProps",
        cmake_target = "ICU::uc_uniset_props",
        pc_name = "icu-uc-uniset-2",
        description = "Atomic ICU4C Common unit uc-uniset-props",
    }),
}
