local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-uprops-tables",
        component = "common",
        lib_name = "icu_uc_uprops_tables",
        sources = { "common/characterproperties.cpp", "common/emojiprops.cpp", "common/patternprops.cpp", "common/propname.cpp", "common/propsvec.cpp" },
        cmake_package = "ICUUcUpropsTables",
        cmake_target = "ICU::uc_uprops_tables",
        pc_name = "icu-uc-uprops-1",
        description = "Atomic ICU4C Common unit uc-uprops-tables",
    }),
}
