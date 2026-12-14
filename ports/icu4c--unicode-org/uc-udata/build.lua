local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-udata",
        component = "common",
        lib_name = "icu_uc_udata",
        sources = { "common/ucmndata.cpp", "common/ucol_swp.cpp", "common/udata.cpp", "common/udatamem.cpp", "common/udataswp.cpp" },
        cmake_package = "ICUUcUdata",
        cmake_target = "ICU::uc_udata",
        pc_name = "icu-uc-udata",
        description = "Atomic ICU4C Common unit uc-udata",
    }),
}
