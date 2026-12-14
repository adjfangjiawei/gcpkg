local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-ucnv-4",
        component = "common",
        lib_name = "icu_uc_ucnv_4",
        sources = { "common/ucnvbocu.cpp", "common/ucnvdisp.cpp", "common/ucnvhz.cpp", "common/ucnvisci.cpp", "common/ucnvlat1.cpp" },
        cmake_package = "ICUUcUcnv4",
        cmake_target = "ICU::uc_ucnv_4",
        pc_name = "icu-uc-ucnv-4",
        description = "Atomic ICU4C Common unit uc-ucnv-4",
    }),
}
