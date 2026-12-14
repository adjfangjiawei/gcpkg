local util = require("gcpkg.util")
local common = load_local("../_common.lua")
return common.atom_lib {
    atom_name = "archive-cab",
    lib_name = "7z_arc_cab",
    languages = "CXX",
    collect_sources = function(fs, srcDir)
        local out = {}
        local dir = util.join(srcDir, "CPP", "7zip", "Archive", "Cab")
        for _, rel in ipairs(fs.walk_files(dir) or {}) do
            local norm = rel:gsub("\\", "/")
            if norm:match("%.cpp$") and not norm:find("/") and norm ~= "StdAfx.cpp" then
                out[#out + 1] = "CPP/7zip/Archive/Cab/" .. norm
            end
        end
        table.sort(out)
        return out
    end,
}
