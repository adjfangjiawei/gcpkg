local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-ucnv-ext",
        component = "common",
        lib_name = "icu_uc_ucnv_ext",
        sources = { "common/ucnv_ct.cpp", "common/ucnv_err.cpp", "common/ucnv_ext.cpp", "common/ucnv_io.cpp", "common/ucnv_lmb.cpp" },
        cmake_package = "ICUUcUcnvExt",
        cmake_target = "ICU::uc_ucnv_ext",
        pc_name = "icu-uc-ucnv-2",
        description = "Atomic ICU4C Common unit uc-ucnv-ext",
    }),
}
