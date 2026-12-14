local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-resbund-2",
        component = "common",
        lib_name = "icu_uc_resbund_2",
        sources = { "common/ucat.cpp", "common/ucurr.cpp", "common/ures_cnv.cpp", "common/uresbund.cpp", "common/uresdata.cpp" },
        cmake_package = "ICUUcResbund2",
        cmake_target = "ICU::uc_resbund_2",
        pc_name = "icu-uc-resbund-2",
        description = "Atomic ICU4C Common unit uc-resbund-2",
    }),
}
