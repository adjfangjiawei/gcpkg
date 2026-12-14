local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-uprops-1",
        component = "common",
        lib_name = "icu_uc_uprops_1",
        sources = { "common/characterproperties.cpp", "common/emojiprops.cpp", "common/patternprops.cpp", "common/propname.cpp", "common/propsvec.cpp" },
        cmake_package = "ICUUcUprops1",
        cmake_target = "ICU::uc_uprops_1",
        pc_name = "icu-uc-uprops-1",
        description = "Atomic ICU4C Common unit uc-uprops-1",
    }),
}
