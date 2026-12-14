-- Atomic `ports/7zip--ip7zip/archive-ar`: §7.0.4 source-level decomposition patch scoping
-- ArHandler exclusively to Unix `ar`/`a`/`lib` archives (while `.deb` lives in `archive-deb`).
local common = load_local("../_common.lua")
return common.atom_lib {
    atom_name = "archive-ar",
    lib_name = "7z_arc_ar",
    languages = "CXX",
    sources = { "CPP/7zip/Archive/ArHandler.cpp" },
    patch_sources = {
        {
            rel = "CPP/7zip/Archive/ArHandler.cpp",
            rules = {
                {
                    desc = "scope ArHandler strictly to Unix ar/a/lib (deb owned by archive-deb)",
                    find = '"ar", "ar a deb lib"',
                    replace = '"ar", "ar a lib"',
                    min_matches = 1,
                    max_matches = 1,
                },
            },
        },
    },
}
