-- Atomic `ports/coreutils--gnu/b2sum`: excludes vendored `src/blake2/blake2b-ref.c` and patches
-- `src/blake2/b2sum.c` to include `<blake2.h>` from owning `ports/libb2--blake2/{headers,blake2b}` (§7.0.4).
local common = load_local("../_common.lua")
return common.tool {
    tool_name = "b2sum",
    sources = { "src/digest.c", "src/blake2/b2sum.c" },
    defines = { "HASH_ALGO_BLAKE2=1" },
    patch_sources = {
        {
            rel = "src/blake2/b2sum.c",
            rules = {
                {
                    desc = "route b2sum.c to owning libb2 <blake2.h> instead of vendored src/blake2/blake2.h",
                    find = '#include "blake2.h"',
                    replace = '#include <blake2.h>',
                    min_matches = 1,
                    max_matches = 1,
                },
            },
        },
    },
    extra_deps = {
        { id = "ports/libb2--blake2/headers", include = true },
        { id = "ports/libb2--blake2/blake2b", lib = "blake2b", include = false },
    },
}
