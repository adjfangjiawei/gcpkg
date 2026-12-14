local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-uprops-2",
        component = "common",
        lib_name = "icu_uc_uprops_2",
        sources = { "common/uchar.cpp", "common/unames.cpp", "common/uprops.cpp", "common/util_props.cpp" },
        cmake_package = "ICUUcUprops2",
        cmake_target = "ICU::uc_uprops_2",
        pc_name = "icu-uc-uprops-2",
        description = "Atomic ICU4C Common unit uc-uprops-2",
    }),
}
