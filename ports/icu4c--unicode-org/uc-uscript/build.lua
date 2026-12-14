local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-uscript",
        component = "common",
        lib_name = "icu_uc_uscript",
        sources = { "common/usc_impl.cpp", "common/uscript.cpp", "common/uscript_props.cpp", "common/ushape.cpp" },
        cmake_package = "ICUUcUscript",
        cmake_target = "ICU::uc_uscript",
        pc_name = "icu-uc-uscript",
        description = "Atomic ICU4C Common unit uc-uscript",
    }),
}
