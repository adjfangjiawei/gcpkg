-- Atomic `ports/7zip--ip7zip/archive-deb`: §7.0.4 source-level decomposition patch isolating
-- Debian `.deb`/`.udeb` format registration (`NDeb`) cleanly from Unix `archive-ar` (`NAr`) with zero symbol collision.
local common = load_local("../_common.lua")
return common.atom_lib {
    atom_name = "archive-deb",
    lib_name = "7z_arc_deb",
    languages = "CXX",
    sources = { "CPP/7zip/Archive/ArHandler.cpp" },
    patch_sources = {
        {
            rel = "CPP/7zip/Archive/ArHandler.cpp",
            rules = {
                {
                    desc = "isolate namespace NAr -> NDeb for independent archive-deb atom",
                    find = "namespace NAr {",
                    replace = "namespace NDeb {",
                    min_matches = 1,
                    max_matches = 1,
                },
                {
                    desc = "register dedicated deb archive handler name & extensions",
                    find = '"ar", "ar a deb lib"',
                    replace = '"deb", "deb udeb"',
                    min_matches = 1,
                    max_matches = 1,
                },
            },
        },
    },
}
