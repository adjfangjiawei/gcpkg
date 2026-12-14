local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-uprops-names",
        component = "common",
        lib_name = "icu_uc_uprops_names",
        sources = { "common/uchar.cpp", "common/unames.cpp", "common/uprops.cpp", "common/util_props.cpp" },
        cmake_package = "ICUUcUpropsNames",
        cmake_target = "ICU::uc_uprops_names",
        pc_name = "icu-uc-uprops-2",
        description = "Atomic ICU4C Common unit uc-uprops-names",
    }),
}
