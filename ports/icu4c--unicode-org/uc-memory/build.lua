local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "uc-memory",
        component = "common",
        lib_name = "icu_uc_memory",
        sources = { "common/cmemory.cpp", "common/sharedobject.cpp", "common/ucln_cmn.cpp", "common/uinit.cpp", "common/uobject.cpp" },
        cmake_package = "ICUUcMemory",
        cmake_target = "ICU::uc_memory",
        pc_name = "icu-uc-memory",
        description = "Atomic ICU4C Common unit uc-memory",
    }),
}
