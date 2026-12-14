local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-hash",
        component = "common",
        lib_name = "icu_uc_hash",
        sources = { "common/uarrsort.cpp", "common/uenum.cpp", "common/uhash.cpp", "common/uhash_us.cpp", "common/unifiedcache.cpp" },
        cmake_package = "ICUUcHash",
        cmake_target = "ICU::uc_hash",
        pc_name = "icu-uc-hash",
        description = "Atomic ICU4C Common unit uc-hash",
    }),
}
