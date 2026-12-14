local util = require("gcpkg.util")
local common = load_local("../_common.lua")

return common.atom_lib {
    atom_name = "codec-crypto",
    lib_name = "7z_codec_crypto",
    languages = "C CXX",
    collect_sources = function(fs, srcDir)
        local out = {}
        local dir = util.join(srcDir, "CPP", "7zip", "Crypto")
        for _, rel in ipairs(fs.walk_files(dir) or {}) do
            local norm = rel:gsub("\\", "/")
            if norm:match("%.cpp$") and not norm:find("/") and norm ~= "StdAfx.cpp" then
                out[#out + 1] = "CPP/7zip/Crypto/" .. norm
            end
        end
        table.sort(out)
        return out
    end,
    generated_sources = {
        { name = "gcpkg_blake2s_bridge.c", content = common.BLAKE2S_BRIDGE_C },
        { name = "gcpkg_xxh64_bridge.c",   content = common.XXH64_BRIDGE_C },
    },
    link_deps = {
        { id = "ports/libb2--blake2/blake2sp", lib = "blake2sp" },
        { id = "ports/libb2--blake2/blake2s",  lib = "blake2s" },
        { id = "ports/xxhash--cyan4973/xxh64", lib = "xxh64" },
    },
}
