local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-resbund-data",
        component = "common",
        lib_name = "icu_uc_resbund_data",
        sources = { "common/ucat.cpp", "common/ucurr.cpp", "common/ures_cnv.cpp", "common/uresbund.cpp", "common/uresdata.cpp" },
        cmake_package = "ICUUcResbundData",
        cmake_target = "ICU::uc_resbund_data",
        pc_name = "icu-uc-resbund-2",
        description = "Atomic ICU4C Common unit uc-resbund-data",
    }),
}
