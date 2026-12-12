-- Pure microkernel build-system and inner-package-manager detector.
--
-- Contains ZERO hardcoded build-system or package-manager names/markers.
-- All marker rules are declared in `<ports-root>/systems/build-systems.yaml`
-- and `<ports-root>/channels/install-channels.yaml`.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local M = {}

local function hasAny(src, markers)
    local dirEntries = nil
    for _, marker in ipairs(markers or {}) do
        if marker:sub(1, 2) == "*." then
            local suffix = marker:sub(2)
            if not dirEntries then dirEntries = fs.listdir(src) or {} end
            for _, name in ipairs(dirEntries) do
                if util.endswith(name, suffix) and fs.isfile(util.join(src, name)) then
                    return true
                end
            end
        elseif fs.isfile(util.join(src, marker)) then
            return true
        end
    end
    return false
end

function M.package_managers(src, roots)
    local channels = require("gcpkg.channels")
    local out = {}
    for _, plugin in ipairs(channels.ordered_channels(roots)) do
        if plugin.role == "package_manager" and plugin.markers and #plugin.markers > 0 then
            if hasAny(src, plugin.markers) then
                out[#out + 1] = plugin.name
            end
        end
    end
    return out
end

function M.build_system(src, roots)
    local buildRules = require("gcpkg.build_rules")
    for _, plugin in ipairs(buildRules.ordered_plugins(roots)) do
        if plugin.markers and #plugin.markers > 0 and hasAny(src, plugin.markers) then
            return plugin.name
        end
    end
    return nil
end

function M.build_systems(src, roots)
    local out = M.package_managers(src, roots)
    local kind = M.build_system(src, roots)
    if kind then out[#out + 1] = kind end
    return out
end

local SKIP_LANG_DIRS = { [".git"] = true, [".gcpkg"] = true, build = true }

function M.language(src)
    local counts = { c = 0, cpp = 0 }
    local function walk(dir, depth)
        if depth > 2 then return end
        for _, entry in ipairs(fs.listdir(dir) or {}) do
            if not SKIP_LANG_DIRS[entry] then
                local p = util.join(dir, entry)
                if fs.isdir(p) then
                    walk(p, depth + 1)
                elseif fs.isfile(p) then
                    local ext = util.ext(p):lower()
                    if ext == "c" then
                        counts.c = counts.c + 1
                    elseif ext == "cc" or ext == "cpp" or ext == "cxx" or ext == "hpp" or ext == "hh" or ext == "hxx" then
                        counts.cpp = counts.cpp + 1
                    end
                end
            end
        end
    end
    walk(src, 0)
    return counts.cpp > counts.c and "c++" or "c", counts
end

function M.describe(src, roots)
    local systems = M.build_systems(src, roots)
    return (#systems > 0 and table.concat(systems, "+") or "unknown") ..
           " (" .. M.language(src) .. ")"
end

return M
