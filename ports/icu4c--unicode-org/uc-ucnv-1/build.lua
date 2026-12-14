local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-ucnv-1",
        component = "common",
        lib_name = "icu_uc_ucnv_1",
        sources = { "common/ucnv.cpp", "common/ucnv2022.cpp", "common/ucnv_bld.cpp", "common/ucnv_cb.cpp", "common/ucnv_cnv.cpp" },
        cmake_package = "ICUUcUcnv1",
        cmake_target = "ICU::uc_ucnv_1",
        pc_name = "icu-uc-ucnv-1",
        description = "Atomic ICU4C Common unit uc-ucnv-1",
    }),
}
