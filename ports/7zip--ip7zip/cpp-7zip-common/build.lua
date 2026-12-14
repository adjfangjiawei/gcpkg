local util = require("gcpkg.util")
local common = load_local("../_common.lua")

local EXCLUDE = {
    ["StdAfx.cpp"] = true,
    ["FileStreams.cpp"] = false,
}

return common.atom_lib {
    atom_name = "cpp-7zip-common",
    lib_name = "7z_cpp_7zip_common",
    languages = "CXX",
    collect_sources = function(fs, srcDir)
        local out = {}
        for _, sub in ipairs({ "CPP/7zip/Common", "CPP/7zip/Archive/Common" }) do
            local full = util.join(srcDir, sub)
            for _, rel in ipairs(fs.walk_files(full) or {}) do
                local norm = rel:gsub("\\", "/")
                if norm:match("%.cpp$") and not norm:find("/") and not EXCLUDE[norm] then
                    out[#out + 1] = sub .. "/" .. norm
                end
            end
        end
        table.sort(out)
        return out
    end,
}
