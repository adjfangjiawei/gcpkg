local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-idna",
        component = "common",
        lib_name = "icu_uc_idna",
        sources = { "common/punycode.cpp", "common/uidna.cpp", "common/usprep.cpp", "common/uts46.cpp" },
        cmake_package = "ICUUcIdna",
        cmake_target = "ICU::uc_idna",
        pc_name = "icu-uc-idna",
        description = "Atomic ICU4C Common unit uc-idna",
    }),
}
