local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        atom = "layoutex",
        component = "layoutex",
        lib_name = "iculx",
        sources = { "layoutex/LXUtilities.cpp", "layoutex/ParagraphLayout.cpp", "layoutex/RunArrays.cpp", "layoutex/playout.cpp", "layoutex/plruns.cpp" },
        cmake_package = "ICULayoutEx",
        cmake_target = "ICU::lx",
        pc_name = "icu-lx",
        description = "Atomic ICU4C paragraph layout extension (libiculx)",
    }),
}
