local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-containers",
        component = "common",
        lib_name = "icu_uc_containers",
        sources = { "common/ulist.cpp", "common/ustack.cpp", "common/uvector.cpp", "common/uvectr32.cpp", "common/uvectr64.cpp" },
        cmake_package = "ICUUcContainers",
        cmake_target = "ICU::uc_containers",
        pc_name = "icu-uc-containers",
        description = "Atomic ICU4C Common unit uc-containers",
    }),
}
