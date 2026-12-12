-- Meta-package-manager microkernel layer.
--
-- Keeps the kernel strictly minimal: ONLY the 5 bootstrap source/escape-hatch
-- primitives live here (`native`, `url`, `git`, `local`, `call`).
--
-- ALL OS install channels (`apt`, `dnf`, `winget`, `brew`, `scoop`, `choco`,
-- `pacman`, `apk`, `zypper`, `nix`, `macports`, `pkg`, `flatpak`, `snap`, ...)
-- and ALL foreign ecosystems (`pkgconfig`, `vcpkg`, `conan`, `github`, `system`,
-- ...) are versioned channel ports under `core-ports/channels/<name>/` declared in
-- `<core-ports>/channels/install-channels.yaml` and loaded dynamically via `gcpkg.channels`.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local channels = require("gcpkg.channels")
local M = { adapters = {} }

function M.register(name, adapter)
    M.adapters[name] = adapter
end

local function manifest(o)
    return util.merge({
        schema = 1,
        external = true,
        includes = {}, libdirs = {}, libs = {}, defines = {}, link_flags = {},
        binaries = {}, deps = {}, features = {}, provides = {},
        compdb = nil, compdb_jsonl = nil,
    }, o)
end
M.manifest = manifest

-- Helper: build any ad-hoc source package inside the gcpkg store via auto-detected
-- build system, honoring all project options and generating full compdb.
function M.install_inline(name, version, source, cfg)
    local port = require("gcpkg.port")
    local recipe = require("gcpkg.recipe")
    local sub = util.deepcopy(cfg or {})
    sub.inline_specs = util.deepcopy(sub.inline_specs or {})
    local kind = (sub.options and sub.options[name] and sub.options[name].kind)
                 or (sub.dep_options and sub.dep_options[name] and sub.dep_options[name].kind)
                 or "auto"
    sub.inline_specs[name] = recipe.define({
        name = name,
        version = version or "0",
        kind = kind,
        source = source,
        dependencies = {},
    })
    return port.install(version and (name .. "@" .. version) or name, sub)
end

-- 1. native: built-in gcpkg port engine
M.register("native", {
    probe = function() return true, "built-in port engine" end,
    resolve = function(name, cfg)
        return require("gcpkg.port").install(name, cfg)
    end,
})

-- 2. git:<url>[@<ref>]
M.register("git", {
    probe = function()
        local has = require("gcpkg.exec").have("git")
        return has, has and "auto-build any Git repository" or "git not found"
    end,
    resolve = function(spec, cfg)
        local lastSlash = spec:match("^.*()/") or 0
        local url, ref = spec, nil
        local at = spec:find("@", lastSlash + 1, true)
        if at then
            url = spec:sub(1, at - 1)
            ref = spec:sub(at + 1)
        end
        local name = util.basename(url):gsub("%.git$", "")
        if name == "" then name = "gitpkg" end
        local source = { git = url }
        if ref and ref ~= "" then
            local c = ref:match("^commit:(.+)$")
            if c then source.commit = c else source.ref = ref end
        end
        return M.install_inline(name, ref or "head", source, cfg)
    end,
})

-- 3. url:<archive-url>
M.register("url", {
    probe = function()
        local caps = (gcpkg.sys and gcpkg.sys.builtin_capabilities) and gcpkg.sys.builtin_capabilities() or {}
        if caps.http then
            return true, "auto-build any tarball/zip URL (builtin libcurl)"
        end
        local has = require("gcpkg.exec").have("curl")
        return has, has and "auto-build any tarball/zip URL" or "curl not found"
    end,
    resolve = function(spec, cfg)
        local clean = spec:gsub("%?.*$", "")
        local base = util.basename(clean)
        local name = base:gsub("%.tar%.[%w]+$", ""):gsub("%.tgz$", ""):gsub("%.zip$", "")
        local pkgName, pkgVer = name:match("^([%w_%-]+)%-(%d[%w%.%-_]*)$")
        pkgName = pkgName or (name ~= "" and name or "urlpkg")
        pkgVer = pkgVer or "custom"
        return M.install_inline(pkgName, pkgVer, { url = spec, strip = 1 }, cfg)
    end,
})

-- 4. local:<path>
M.register("local", {
    probe = function() return true, "auto-build any local source directory" end,
    resolve = function(spec, cfg)
        local baseDir = (cfg and cfg.project_dir) or fs.cwd()
        local dir = util.abs(spec, baseDir)
        if not fs.isdir(dir) then
            error("local package directory does not exist: " .. dir)
        end
        local name = util.basename(dir)
        return M.install_inline(name, "local", { dir = dir }, cfg)
    end,
})

-- 5. call:<manager>:<arg1>,<arg2>... (generic verbatim escape hatch)
M.register("call", {
    probe = function() return true, "runs an external manager verbatim" end,
    resolve = function(spec, cfg)
        local manager, arglist = spec:match("^([^:]+):?(.*)$")
        if not manager or manager == "" then
            error("call adapter needs 'call:<manager>:<args>'")
        end
        local args = arglist and arglist ~= "" and util.split(arglist, ",") or {}
        local cmd = util.concat({ manager }, args)
        local out, code = gcpkg.capture(cmd, { cwd = cfg and cfg.cwd })
        if code ~= 0 then
            error("external manager '" .. manager .. "' failed with exit " .. code)
        end
        local includes, libdirs, libs, defines, others = {}, {}, {}, {}, {}
        for _, f in ipairs(util.split(out)) do
            if f:sub(1, 2) == "-I" then includes[#includes + 1] = f:sub(3)
            elseif f:sub(1, 2) == "-D" then defines[#defines + 1] = f:sub(3)
            elseif f:sub(1, 2) == "-L" then libdirs[#libdirs + 1] = f:sub(3)
            elseif f:sub(1, 2) == "-l" then libs[#libs + 1] = f:sub(3)
            else others[#others + 1] = f end
        end
        return manifest({
            name = "call:" .. manager,
            key = "call-" .. manager,
            version = "external",
            includes = util.uniq(includes),
            libdirs = util.uniq(libdirs),
            libs = util.uniq(libs),
            defines = util.uniq(defines),
            link_flags = util.uniq(others),
            command = cmd,
        })
    end,
})

-- Auto-select best OS channel port from `install-channels.yaml` (`syspkg:<pkg>`).
M.register("syspkg", {
    probe = function(roots)
        local ch = channels.detect_os_channel(roots)
        return ch ~= nil, ch and ("auto -> channels/" .. ch) or "no supported OS install channel available"
    end,
    resolve = function(pkg, cfg)
        local roots = cfg and cfg.ports
        local ch = channels.detect_os_channel(roots)
        if not ch then
            error("syspkg: no supported OS install channel found on this host")
        end
        return channels.resolve(ch, pkg, cfg)
    end,
})

-- Resolve "<adapter-or-channel>:<name>" (or a bare name = native port).
function M.resolve(spec, cfg)
    local adapterName, name = tostring(spec):match("^([%w_-]+):(.+)$")
    if not adapterName then
        adapterName, name = "native", tostring(spec)
    end
    local adapter = M.adapters[adapterName]
    if adapter then
        return adapter.resolve(name, cfg)
    end
    local roots = cfg and cfg.ports
    if channels.spec_for(adapterName, roots) then
        return channels.resolve(adapterName, name, cfg)
    end
    local avail = util.keys(M.adapters)
    for _, ch in ipairs(channels.ordered_channels(roots)) do
        avail[#avail + 1] = ch.name
    end
    table.sort(avail)
    error("no backend/channel '" .. adapterName .. "'. Available: " .. table.concat(util.uniq(avail), ", "))
end

-- Probe all bootstrap primitives + all versioned channel ports from `install-channels.yaml`.
function M.probe_all(roots)
    local out = {}
    local seen = {}
    for _, name in ipairs(util.keys(M.adapters)) do
        seen[name] = true
        local adapter = M.adapters[name]
        local ok, detail = false, "no probe"
        if adapter.probe then
            local success, a, b = pcall(adapter.probe, roots)
            if success then ok, detail = a, b or "" else ok, detail = false, tostring(a) end
        end
        out[#out + 1] = { name = name, available = ok, detail = detail }
    end
    for _, entry in ipairs(channels.ordered_channels(roots)) do
        if not seen[entry.name] then
            seen[entry.name] = true
            local ok, detail = channels.probe(entry.name, { roots = roots })
            out[#out + 1] = {
                name = entry.name,
                available = ok,
                detail = tostring(detail or "") .. " [port: " .. entry.port .. "]",
            }
        end
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

return M
