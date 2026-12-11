-- Meta-package-manager layer.
--
-- gcpkg does NOT fork or patch vcpkg/conan/pkg-config/apt/...: an adapter just
-- asks the foreign manager (unmodified) what it has, and translates the answer
-- into the SAME manifest shape native ports produce (includes / libdirs / libs
-- / defines / compdb). Project builds and clangd then treat external and
-- native dependencies identically. Adding a manager = registering one Lua
-- function; no C++ rebuild, no upstream patch.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local log = require("gcpkg.log")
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

-- native: a gcpkg port (build.lua + features.yaml)
M.register("native", {
    probe = function() return true, "built-in port engine" end,
    resolve = function(name, cfg)
        return require("gcpkg.port").install(name, cfg)
    end,
})

-- pkg-config: already-installed system libraries
M.register("pkgconfig", {
    probe = function()
        if gcpkg.have("pkg-config") then
            return true, gcpkg.capture({ "pkg-config", "--version" }):gsub("%s+$", "")
        end
        return false, "pkg-config not found"
    end,
    resolve = function(name, cfg)
        local flags, code = gcpkg.capture({ "pkg-config", "--cflags", "--libs", name })
        if code ~= 0 then
            error("pkg-config cannot resolve '" .. name .. "'")
        end
        local version = gcpkg.capture({ "pkg-config", "--modversion", name }):gsub("%s+$", "")
        local includes, libdirs, libs, defines, others = {}, {}, {}, {}, {}
        for _, f in ipairs(util.split(flags)) do
            if f:sub(1, 2) == "-I" then
                includes[#includes + 1] = f:sub(3)
            elseif f:sub(1, 2) == "-D" then
                defines[#defines + 1] = f:sub(3)
            elseif f:sub(1, 2) == "-L" then
                libdirs[#libdirs + 1] = f:sub(3)
            elseif f:sub(1, 2) == "-l" then
                libs[#libs + 1] = f:sub(3)
            else
                others[#others + 1] = f
            end
        end
        return manifest({
            name = "pkgconfig:" .. name,
            key = "pkgconfig-" .. name,
            version = version ~= "" and version or "system",
            includes = util.uniq(includes),
            libdirs = util.uniq(libdirs),
            libs = util.uniq(libs),
            defines = util.uniq(defines),
            link_flags = util.uniq(others),
        })
    end,
})

-- vcpkg: import the installed tree without invoking vcpkg's own build logic
M.register("vcpkg", {
    probe = function()
        local root = gcpkg.sys.getenv("VCPKG_ROOT")
        return root ~= nil and fs.isdir(root), root or "VCPKG_ROOT is unset"
    end,
    resolve = function(name, cfg)
        local root = gcpkg.sys.getenv("VCPKG_ROOT")
        local triplet = gcpkg.sys.getenv("VCPKG_DEFAULT_TRIPLET") or "x64-linux"
        if not root then
            error("vcpkg adapter requires VCPKG_ROOT")
        end
        local base = util.join(root, "installed", triplet)
        if not fs.isdir(base) then
            error("vcpkg installed tree not found: " .. base)
        end
        local includes = { util.join(base, "include") }
        local libdirs = { util.join(base, "lib"), util.join(base, "debug", "lib") }
        local libs, defines, others = {}, {}, {}
        local pcDir = util.join(base, "lib", "pkgconfig")
        if gcpkg.have("pkg-config") and fs.isdir(pcDir) then
            local flags, code = gcpkg.capture(
                { "pkg-config", "--cflags", "--libs", name },
                { env = { PKG_CONFIG_LIBDIR = pcDir, PKG_CONFIG_PATH = pcDir } }
            )
            if code == 0 and flags and flags ~= "" then
                for _, f in ipairs(util.split(flags)) do
                    if f:sub(1, 2) == "-I" then includes[#includes + 1] = f:sub(3)
                    elseif f:sub(1, 2) == "-D" then defines[#defines + 1] = f:sub(3)
                    elseif f:sub(1, 2) == "-L" then libdirs[#libdirs + 1] = f:sub(3)
                    elseif f:sub(1, 2) == "-l" then libs[#libs + 1] = f:sub(3)
                    else others[#others + 1] = f end
                end
            end
        end
        return manifest({
            name = "vcpkg:" .. name,
            key = "vcpkg-" .. name,
            version = triplet,
            prefix = base,
            includes = util.uniq(includes),
            libdirs = util.uniq(libdirs),
            libs = util.uniq(libs),
            defines = util.uniq(defines),
            link_flags = util.uniq(others),
        })
    end,
})

-- Helper: build any ad-hoc source package inside the gcpkg store via auto-detected
-- build system, honoring all project options and generating full compdb.
local function install_inline(name, version, source, cfg)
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

-- github:<owner>/<repo>[@<tag|branch:name|commit:sha>]
-- Fetch and build ANY GitHub C/C++/Rust/Python/Meson/CMake/header repository
-- without needing a pre-written port in ports/.
M.register("github", {
    probe = function() return true, "auto-build any GitHub repo (github:owner/repo@ref)" end,
    resolve = function(spec, cfg)
        local pathPart, ref = spec:match("^([^@]+)@(.+)$")
        pathPart = pathPart or spec
        local owner, repo = pathPart:match("^([^/]+)/([^/]+)$")
        if not owner or not repo then
            error("github adapter expects 'github:<owner>/<repo>[@<ref>]', got: " .. tostring(spec))
        end
        repo = repo:gsub("%.git$", "")
        local source, version
        if ref and ref ~= "" then
            version = ref
            local b = ref:match("^branch:(.+)$")
            local c = ref:match("^commit:(.+)$")
            local t = ref:match("^tag:(.+)$")
            if b then
                source = { url = "https://codeload.github.com/" .. owner .. "/" .. repo ..
                                 "/tar.gz/refs/heads/" .. b, strip = 1 }
            elseif c or ref:match("^%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x$") then
                source = { url = "https://codeload.github.com/" .. owner .. "/" .. repo ..
                                 "/tar.gz/" .. (c or ref), strip = 1 }
            else
                source = { url = "https://codeload.github.com/" .. owner .. "/" .. repo ..
                                 "/tar.gz/refs/tags/" .. (t or ref), strip = 1 }
            end
        else
            version = "head"
            source = { git = "https://github.com/" .. owner .. "/" .. repo .. ".git" }
        end
        return install_inline(repo, version, source, cfg)
    end,
})

-- git:<url>[@<ref>]
M.register("git", {
    probe = function() return gcpkg.have("git"), gcpkg.have("git") and "auto-build any Git repository" or "git not found" end,
    resolve = function(spec, cfg)
        -- Split optional @ref only after the last `/` so SSH `git@host:...` stays intact.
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
        return install_inline(name, ref or "head", source, cfg)
    end,
})

-- url:<archive-url>
M.register("url", {
    probe = function() return gcpkg.have("curl"), gcpkg.have("curl") and "auto-build any tarball/zip URL" or "curl not found" end,
    resolve = function(spec, cfg)
        local clean = spec:gsub("%?.*$", "")
        local base = util.basename(clean)
        local name = base:gsub("%.tar%.[%w]+$", ""):gsub("%.tgz$", ""):gsub("%.zip$", "")
        local pkgName, pkgVer = name:match("^([%w_%-]+)%-(%d[%w%.%-_]*)$")
        pkgName = pkgName or (name ~= "" and name or "urlpkg")
        pkgVer = pkgVer or "custom"
        return install_inline(pkgName, pkgVer, { url = spec, strip = 1 }, cfg)
    end,
})

-- local:<path>
M.register("local", {
    probe = function() return true, "auto-build any local source directory" end,
    resolve = function(spec, cfg)
        local baseDir = (cfg and cfg.project_dir) or fs.cwd()
        local dir = util.abs(spec, baseDir)
        if not fs.isdir(dir) then
            error("local package directory does not exist: " .. dir)
        end
        local name = util.basename(dir)
        return install_inline(name, "local", { dir = dir }, cfg)
    end,
})

-- system: raw prefix, useful for distro packages / hand-installed SDKs
M.register("system", {
    probe = function() return fs.isdir("/usr/include"), "/usr/include" end,
    resolve = function(name, cfg)
        local prefix = gcpkg.sys.getenv("GCPKG_SYSTEM_PREFIX") or "/usr"
        return manifest({
            name = "system:" .. name,
            key = "system-" .. name,
            version = "system",
            scope = "system",
            system_effects = { "system:" .. name },
            relocation = { strategy = "reinstall", needs_patchelf = false, needs_prefix_rewrite = false, elf_count = 0 },
            includes = { util.join(prefix, "include") },
            libdirs = { util.join(prefix, "lib"), util.join(prefix, "lib64") },
            libs = {},
        })
    end,
})

-- Cross-platform OS package manager backends (Linux / macOS / Windows / BSD).
-- All produce scope="system" manifests so migration requires host reinstall.
do
    local syspkg = require("gcpkg.syspkg")
    for mgrName, _ in pairs(syspkg.MANAGERS) do
        M.register(mgrName, {
            probe = function() return syspkg.probe(mgrName) end,
            resolve = function(pkg, cfg)
                local res = syspkg.install(mgrName, pkg, {
                    log = cfg and cfg.log,
                    env = cfg and cfg.env,
                    skip_install = cfg and cfg.dry_run,
                })
                local prefix = res.prefix or "/usr"
                return manifest({
                    name = mgrName .. ":" .. pkg,
                    key = mgrName .. "-" .. pkg:gsub("[^%w%._%-]", "_"),
                    version = "system",
                    prefix = prefix,
                    scope = "system",
                    system_effects = res.system_effects,
                    relocation = { strategy = "reinstall", needs_patchelf = false, needs_prefix_rewrite = false, elf_count = 0 },
                    includes = { util.join(prefix, "include") },
                    libdirs = { util.join(prefix, "lib") },
                    binaries = { util.join(prefix, "bin") },
                    libs = {},
                })
            end,
        })
    end
    M.register("syspkg", {
        probe = function()
            local m = syspkg.detect_manager()
            return m ~= nil, m and ("auto -> " .. m) or "no supported OS package manager"
        end,
        resolve = function(pkg, cfg)
            local m = syspkg.detect_manager()
            if not m then error("syspkg: no OS package manager found on this host") end
            return M.adapters[m].resolve(pkg, cfg)
        end,
    })
end

-- Generic escape hatch: call any package manager unmodified and use its output
-- as a manifest. Spec syntax:  call:<manager>:<arg1>,<arg2>...
-- The adapter is deliberately transparent -- gcpkg never reimplements the
-- other manager's resolver.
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
            if f:sub(1, 2) == "-I" then
                includes[#includes + 1] = f:sub(3)
            elseif f:sub(1, 2) == "-D" then
                defines[#defines + 1] = f:sub(3)
            elseif f:sub(1, 2) == "-L" then
                libdirs[#libdirs + 1] = f:sub(3)
            elseif f:sub(1, 2) == "-l" then
                libs[#libs + 1] = f:sub(3)
            else
                others[#others + 1] = f
            end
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

-- Resolve "<adapter>:<name>" (or a bare name = native port).
function M.resolve(spec, cfg)
    local adapterName, name = tostring(spec):match("^([%w_-]+):(.+)$")
    if not adapterName then
        adapterName, name = "native", tostring(spec)
    end
    local adapter = M.adapters[adapterName]
    if not adapter then
        error("no backend adapter '" .. adapterName .. "'. Available: " ..
              table.concat(util.keys(M.adapters), ", "))
    end
    return adapter.resolve(name, cfg)
end

-- Foreign managers we can see on this machine. Presence alone is enough to
-- report; resolution is opt-in via "<adapter>:<name>" or a registered adapter.
function M.probe_all()
    local out = {}
    for _, name in ipairs(util.keys(M.adapters)) do
        local adapter = M.adapters[name]
        local ok, detail = false, "no probe"
        if adapter.probe then
            local success, a, b = pcall(adapter.probe)
            if success then
                ok, detail = a, b or ""
            else
                ok, detail = false, tostring(a)
            end
        end
        out[#out + 1] = { name = name, available = ok, detail = detail }
    end
    return out
end

return M
