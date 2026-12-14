local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-resbund-core",
        component = "common",
        lib_name = "icu_uc_resbund_core",
        sources = { "common/messagepattern.cpp", "common/resbund.cpp", "common/resbund_cnv.cpp", "common/resource.cpp", "common/restrace.cpp" },
        cmake_package = "ICUUcResbundCore",
        cmake_target = "ICU::uc_resbund_core",
        pc_name = "icu-uc-resbund-1",
        description = "Atomic ICU4C Common unit uc-resbund-core",
    }),
}
