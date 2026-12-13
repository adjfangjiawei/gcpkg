-- gcpkg.plugins -- Pure microkernel compile-time & prebuilt native plugin runtime.
--
-- Microkernel Iron Laws:
--   1. ZERO concrete OS/ABI/compiler knowledge: shared-library extension comes
--      from the active `platform` service, compilation delegates to the active
--      `native_plugin_builder` service (targeting the RUNNING host, completely
--      isolated from cross `--triplet`), and prebuilt ABI verification delegates
--      100% to the axis-driven `gcpkg.abi` engine.
--   2. Source-First + Prebuilt ABI Fallback: default plugins distribute source
--      and compile into `<store>/.gcpkg/plugins/<hostAbiHash>/...` (never
--      shared across mismatched hosts during remote migration!). Prebuilt
--      binaries are checked against `host_runtime_abi` via `abi.compare_host`
--      and fall back to source compilation if incompatible.
--   3. Dual C ABI Modes: `gcpkg_vtable` (default, portable versioned C vtable
--      from `PluginABI.h`, ZERO `liblua` linking) and `lua_capi`.
--   4. Explicit Lua-Declared Exports: `entrypoint` is REQUIRED and `exports`
--      strictly whitelists the Lua functions exposed to callers.
--   5. Multi-VM Concurrency & Trust Boundary: worker VMs require `thread_safe=true`,
--      and binaries must reside under trusted roots.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local paths = require("gcpkg.paths")
local abi = require("gcpkg.abi")
local bus = require("gcpkg.bus")

local M = {
    _loaded = {},
    _registered = {},
    _hostAbi = nil,
}

local function platform_svc()
    return bus.select_service("platform")
end

function M.runtime_abi()
    local rt = (gcpkg and gcpkg.sys and type(gcpkg.sys.plugin_abi) == "function")
        and gcpkg.sys.plugin_abi()
        or { abi_version = 1, lua_version_num = 0, lua_include_dirs = {} }
    local pl = platform_svc()
    rt.ext = (pl and pl.shared_lib_ext) or rt.ext or ""
    return rt
end

function M.reset()
    M._loaded = {}
    M._registered = {}
    M._hostAbi = nil
end

local function hash_str(s)
    if gcpkg and gcpkg.sys and gcpkg.sys.sha256_str then
        return gcpkg.sys.sha256_str(tostring(s or "")):sub(1, 16)
    end
    local h1, h2 = 0x811c9dc5, 0x050c5d1f
    local str = tostring(s or "")
    for i = 1, #str do
        local b = str:byte(i)
        h1 = ((h1 ~ b) * 0x01000193) & 0xffffffff
        h2 = ((h2 ~ (b + (i & 0xff))) * 0x01000193) & 0xffffffff
    end
    return string.format("%08x%08x", h1, h2)
end

--- Discover the ABI of the RUNNING `gcpkg` executable itself via pure axis-driven
-- `abi.probe_host()` + `abi.inspect_artifact(gcpkg.exe)`.
function M.host_runtime_abi()
    if M._hostAbi then return M._hostAbi end
    local rt = M.runtime_abi()
    local hostFacts = abi.probe_host({ fast = true })
    local exePath = gcpkg and gcpkg.exe
    local exeAudit = nil
    if type(exePath) == "string" and exePath ~= "" and fs.isfile(exePath) then
        exeAudit = abi.inspect_artifact(exePath, { single_file = true })
    end
    local exeSig = ""
    if type(exePath) == "string" and fs.isfile(exePath) and gcpkg.sys.builtin_sha256 then
        local okH, h = pcall(gcpkg.sys.builtin_sha256, exePath)
        if okH and type(h) == "string" then exeSig = h:sub(1, 16) end
    end
    local compactHost = abi.compact_host(hostFacts)
    local json = require("gcpkg.json")
    local hostHash = hash_str(table.concat({
        tostring(rt.abi_version or ""),
        tostring(rt.lua_version_num or ""),
        tostring(rt.ext or ""),
        exeSig,
        json.encode(compactHost),
    }, "|"))
    M._hostAbi = {
        runtime = rt,
        host_facts = hostFacts,
        exe_audit = exeAudit,
        exe_fingerprint = exeSig,
        host_abi_hash = hostHash,
    }
    return M._hostAbi
end

local function is_trusted_path(absPath, extraRoots)
    local pl = platform_svc()
    local function checkRoot(root)
        if type(root) ~= "string" or root == "" then return false end
        local canRoot = (fs.realpath and fs.realpath(root)) or util.abs(root)
        if pl and type(pl.is_inside) == "function" then
            return pl.is_inside(absPath, canRoot)
        end
        return absPath == canRoot or absPath:sub(1, #canRoot + 1) == canRoot .. "/"
    end
    for _, r in ipairs(paths.roots or {}) do
        if checkRoot(r) then return true end
    end
    local okPort, portMod = pcall(require, "gcpkg.port")
    if okPort and portMod and type(portMod.get_roots) == "function" then
        for _, r in ipairs(portMod.get_roots() or {}) do
            if checkRoot(r) then return true end
        end
    end
    for _, r in ipairs(extraRoots or {}) do
        if checkRoot(r) then return true end
    end
    return false
end

--- Verify whether a native plugin binary is ABI-compatible with the RUNNING `gcpkg`
-- host binary strictly via registered ABI axes (`abi.compare_host`).
function M.check_abi(spec, binaryPath)
    local h = M.host_runtime_abi()
    local rt = h.runtime or {}
    if spec.abi_version and rt.abi_version and tonumber(spec.abi_version) ~= tonumber(rt.abi_version) then
        return false, "plugin abi_version=" .. tostring(spec.abi_version) .. " != runtime " .. tostring(rt.abi_version)
    end
    if spec.lua_version_num and rt.lua_version_num and tonumber(spec.lua_version_num) ~= tonumber(rt.lua_version_num) then
        return false, "plugin lua_version=" .. tostring(spec.lua_version_num) .. " != runtime " .. tostring(rt.lua_version_num)
    end
    local binAudit = abi.inspect_artifact(binaryPath, { single_file = true })
    local pseudoManifest = {
        name = spec.name or util.basename(binaryPath),
        abi_surface = spec.abi_surface or "c",
        abi = spec.abi or {},
        binary_audit = binAudit,
        elf_audit = binAudit,
        host_exe_audit = h.exe_audit,
    }
    local cmp = abi.compare_host(pseudoManifest, h.host_facts or {}, {
        allow_in_place = true,
        host_exe_audit = h.exe_audit,
        plugin_check = true,
    })
    if cmp and cmp.compatible == false then
        local reasons = {}
        for _, d in ipairs(cmp.diagnostics or {}) do
            reasons[#reasons + 1] = tostring(d.code or "ABI") .. ": " .. tostring(d.message or d.detail or "")
        end
        return false, table.concat(reasons, "; ")
    end
    return true, nil
end

local function bind_exports(rawMod, exportsSpec, label)
    if type(exportsSpec) ~= "table" or #exportsSpec == 0 then
        return rawMod
    end
    assert(type(rawMod) == "table", "native plugin '" .. label .. "' must return a table when `exports` is declared")
    local bound = {}
    for _, item in ipairs(exportsSpec) do
        local srcName, luaName
        if type(item) == "table" then
            srcName = tostring(item.symbol or item.from or item[1] or "")
            luaName = tostring(item.as or item.name or item[2] or srcName)
        else
            srcName = tostring(item)
            luaName = srcName
        end
        assert(srcName ~= "", "native plugin '" .. label .. "': empty export entry")
        assert(rawMod[srcName] ~= nil, "native plugin '" .. label .. "' missing declared export '" .. srcName .. "'")
        bound[luaName] = rawMod[srcName]
    end
    return bound
end

function M.load(spec)
    assert(type(spec) == "table", "gcpkg.plugins.load: descriptor table required")
    assert(type(spec.path) == "string" and spec.path ~= "", "gcpkg.plugins.load: `path` required")
    assert(type(spec.entrypoint) == "string" and spec.entrypoint ~= "",
        "gcpkg.plugins.load: explicit `entrypoint` symbol must be declared by the plugin Lua script")
    assert(gcpkg and gcpkg.sys and type(gcpkg.sys.load_plugin) == "function",
        "gcpkg.plugins: runtime does not support native plugin loading")
    if _G.GCPKG_WORKER_VM and spec.thread_safe ~= true then
        error("native plugin '" .. tostring(spec.name or spec.path) ..
              "' is not marked `thread_safe = true` and cannot be loaded in a parallel worker VM")
    end

    local abs = (fs.realpath and fs.realpath(spec.path)) or util.abs(spec.path)
    if spec.allow_untrusted ~= true and paths.configured and not is_trusted_path(abs, spec.trusted_roots) then
        error("gcpkg.plugins: refusing to load native plugin outside trusted roots: " .. abs)
    end

    local abiMode = spec.abi_mode or "gcpkg_vtable"
    local cacheKey = abs .. "|" .. spec.entrypoint .. "|" .. abiMode
    local rawMod = M._loaded[cacheKey]
    if rawMod == nil then
        if spec.verify_abi ~= false then
            local okAbi, reason = M.check_abi(spec, abs)
            if not okAbi then
                error("native plugin '" .. tostring(spec.name or abs) ..
                      "' is ABI-incompatible with running gcpkg host: " .. tostring(reason))
            end
        end
        rawMod = gcpkg.sys.load_plugin(abs, spec.entrypoint, abiMode)
        M._loaded[cacheKey] = rawMod
    end
    local mod = bind_exports(rawMod, spec.exports, tostring(spec.name or abs))
    if spec.name and spec.register ~= false then
        M.register(spec.name, mod)
    end
    return mod
end

function M.register(name, mod)
    assert(type(name) == "string" and name ~= "", "gcpkg.plugins.register: name required")
    M._registered[name] = mod
    return mod
end

function M.get(name) return M._registered[name] end
function M.list() return util.keys(M._registered) end

local function source_hash(spec)
    local parts = {
        tostring(spec.name),
        tostring(spec.entrypoint),
        tostring(spec.abi_mode or "gcpkg_vtable"),
        tostring(spec.lang or "c"),
    }
    for _, s in ipairs(spec.sources or {}) do
        parts[#parts + 1] = tostring(s)
        if fs.isfile(s) then
            local content = fs.read(s) or ""
            parts[#parts + 1] = hash_str(content)
        end
    end
    for _, k in ipairs(util.keys(spec)) do
        local v = spec[k]
        if type(v) == "table" and k ~= "sources" and k ~= "prebuilt" and k ~= "exports" and k ~= "abi" then
            for _, item in ipairs(v) do parts[#parts + 1] = k .. "=" .. tostring(item) end
        end
    end
    return hash_str(table.concat(parts, "|"))
end

--- Compile (source-first) or verify prebuilt native plugin for the RUNNING host ABI.
-- Output cache is strictly partitioned by `host_abi_hash` under
-- `<store>/.gcpkg/plugins/<host_abi_hash>/` so remote store migration never mixes
-- native plugins across incompatible hosts.
function M.build_and_load(spec)
    assert(type(spec) == "table", "gcpkg.plugins.build_and_load: descriptor table required")
    assert(type(spec.name) == "string" and spec.name ~= "", "gcpkg.plugins.build_and_load: `name` required")
    assert(type(spec.entrypoint) == "string" and spec.entrypoint ~= "",
        "gcpkg.plugins.build_and_load: explicit `entrypoint` symbol must be declared by the plugin Lua script")

    -- Optional prebuilt fast-path (strictly verified against running host ABI)
    if type(spec.prebuilt) == "table" and spec.distribution ~= "source_only" then
        for _, cand in ipairs(spec.prebuilt) do
            local p = type(cand) == "table" and cand.path or tostring(cand)
            if p and fs.isfile(p) then
                local candSpec = util.merge(spec, type(cand) == "table" and cand or {}, { path = p })
                local okAbi = M.check_abi(candSpec, p)
                if okAbi then
                    return M.load(candSpec), p
                end
            end
        end
    end

    local srcList = type(spec.sources) == "table" and spec.sources or (spec.sources and { spec.sources } or {})
    assert(#srcList > 0, "gcpkg.plugins.build_and_load: no compatible prebuilt binary and no `sources` declared")

    local h = M.host_runtime_abi()
    local rt = h.runtime or {}
    local abiMode = spec.abi_mode or "gcpkg_vtable"
    local srcHash = source_hash(spec)
    local outDir = spec.out_dir or util.join(paths.state_root(), "plugins", h.host_abi_hash)
    local safeName = spec.name:gsub("[^%w_%-]", "_")
    local outPath = spec.output or util.join(outDir, safeName .. "-" .. srcHash .. (rt.ext or ""))

    if not fs.isfile(outPath) then
        fs.mkdirs(util.dirname(outPath))
        local builder = bus.select_service("native_plugin_builder")
        assert(builder and type(builder.compile_shared_plugin) == "function",
            "gcpkg.plugins: no `native_plugin_builder` service registered to compile plugin '" .. tostring(spec.name) .. "'")
        local absSources = {}
        for i, s in ipairs(srcList) do absSources[i] = util.abs(s) end
        local includes = {}
        if type(rt.plugin_include_dir) == "string" and rt.plugin_include_dir ~= "" then
            includes[#includes + 1] = rt.plugin_include_dir
        end
        if abiMode == "lua_capi" then
            for _, inc in ipairs(rt.lua_include_dirs or {}) do includes[#includes + 1] = inc end
        end
        for _, inc in ipairs(spec.includes or {}) do includes[#includes + 1] = inc end
        local buildReq = util.merge(spec, {
            host_only = true,
            abi_mode = abiMode,
            lang = (spec.lang == "cxx" or spec.lang == "cpp") and "cxx" or "cc",
            sources = absSources,
            output = outPath,
            includes = includes,
            quiet = spec.quiet ~= false,
        })
        builder.compile_shared_plugin(buildReq)
    end

    local mod = M.load({
        name = spec.name,
        path = outPath,
        entrypoint = spec.entrypoint,
        abi_mode = abiMode,
        exports = spec.exports,
        thread_safe = spec.thread_safe,
        abi = spec.abi,
        abi_surface = spec.abi_surface or (spec.lang == "cxx" and "cxx" or "c"),
        verify_abi = false,
        register = spec.register,
    })
    return mod, outPath
end

return M
