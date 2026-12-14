local util = require("gcpkg.util")
local common = load_local("../_common.lua")

local POSIX_WIN_EXCLUDE = {
    ["DLL.cpp"] = true,
    ["Registry.cpp"] = true,
    ["SecurityUtils.cpp"] = true,
    ["MemoryLock.cpp"] = true,
    ["ErrorMsg.cpp"] = true,
    ["COM.cpp"] = true,
    ["Window.cpp"] = true,
    ["Control"] = true,
    ["Shell.cpp"] = true,
    ["FileMapping.cpp"] = true,
    ["ProcessUtils.cpp"] = true,
    ["Net.cpp"] = true,
}

return common.atom_lib {
    atom_name = "cpp-common",
    lib_name = "7z_cpp_common",
    languages = "CXX",
    collect_sources = function(fs, srcDir, prof)
        local out = {}
        local isWin = (prof.os == "windows")
        local comDir = util.join(srcDir, "CPP", "Common")
        for _, rel in ipairs(fs.walk_files(comDir) or {}) do
            local norm = rel:gsub("\\", "/")
            if norm:match("%.cpp$") and not norm:find("/") then
                if not (isWin and norm == "MyWindows.cpp") and not norm:match("^StdAfx%.cpp$") then
                    out[#out + 1] = "CPP/Common/" .. norm
                end
            end
        end
        local winDir = util.join(srcDir, "CPP", "Windows")
        for _, rel in ipairs(fs.walk_files(winDir) or {}) do
            local norm = rel:gsub("\\", "/")
            if norm:match("%.cpp$") and not norm:find("/") then
                if isWin or not POSIX_WIN_EXCLUDE[norm] then
                    if not norm:match("^StdAfx%.cpp$") then
                        out[#out + 1] = "CPP/Windows/" .. norm
                    end
                end
            end
        end
        table.sort(out)
        return out
    end,
}
