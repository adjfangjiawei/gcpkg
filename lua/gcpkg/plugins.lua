-- gcpkg.plugins -- Pure microkernel compile-time & prebuilt native plugin loader.
--
-- ABI & Safety Contracts (ZERO OS/compiler/ABI hardcoding in kernel):
--   1. Host-vs-Target Isolation: native plugins run INSIDE the running `gcpkg`
--      process, so they ALWAYS target the host `gcpkg` binary's runtime ABI
--      (`host_runtime_abi`, discovered by auditing `gcpkg.exe` via `platform.binary()`
--      + `host_facts.collect()`), NEVER the active cross-compilation `--triplet`.
--   2. Source-First + Prebuilt ABI Fallback: default plugins ship as C/C++ source
--      and compile via the active toolchain driver plugin (`compile_shared_plugin`);
--      prebuilt binaries are verified via `gcpkg.abi.compare_host()` against
--      `host_runtime_abi` and fall back to source compilation if incompatible.
--   3. Dual C ABI Modes: `abi_mode = "gcpkg_vtable"` (default, portable versioned C
--      function-pointer table from `PluginABI.h`, zero `liblua` linking) and
--      `abi_mode = "lua_capi"` (standard `luaopen_*` C API).
--   4. Explicit Lua-Declared Exports: every plugin Lua descriptor MUST specify
--      `entrypoint` (and optionally an `exports` whitelist).
--   5. Multi-VM Concurrency & Trust Boundary: enforces `thread_safe` on worker
--      VMs and trusted-root validation before `dlopen`/`LoadLibrary`.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local paths = require("gcpkg.paths")
local platform = require("gcpkg.platform")

local M = {
    _loaded = {},
    _registered = {},
    _hostAbi = nil,
}

function M.runtime_abi()
    if gcpkg and gcpkg.sys and type(gcpkg.sys.plugin_abi) == "function" then
        return gcpkg.sys.plugin_abi()
    end
    return { ext = "", abi_version = 1, lua_version_num = 0, lua_include_dirs = {} }
end

function M.reset()
    M._loaded = {}
    M._registered = {}
    M._hostAbi = nil
end

--- Discover the ABI of the running `gcpkg` executable itself via plugin-driven
-- `platform.binary()` + `host_facts.collect()` (zero OS/libc/ABI hardcoding).
function M.host_runtime_abi()
    if M._hostAbi then return M._hostAbi end
    local rt = M.runtime_abi()
    local host = {}
    local okHf, hfMod = pcall(require, "gcpkg.host_facts")
    if okHf and hfMod then
        local okC, hf = pcall(hfMod.collect, { skip_gpu = true })
        if okC and type(hf) == "table" then host = util.deepcopy(hf) end
    end
    local exePath = gcpkg and gcpkg.exe
    local exeInfo = nil
    if type(exePath) == "string" and exePath ~= "" and fs.isfile(exePath) then
        local binMod = platform.binary()
        if binMod and type(binMod.inspect_file) == "function" then
            local okI, info = pcall(binMod.inspect_file, exePath)
            if okI and type(info) == "table" then exeInfo = info end
        end
    end
    local exeFingerprint = ""
    if type(exePath) == "string" and fs.isfile(exePath) then
        local okN, netMod = pcall(require, "gcpkg.net")
        if okN and netMod and type(netMod.sha256_cached) == "function" then
            exeFingerprint = tostring(netMod.sha256_cached(exePath) or ""):sub(1, 16)
        end
    end
    M._hostAbi = {
        runtime = rt,
        host_facts = host,
        exe_audit = exeInfo,
        exe_fingerprint = exeFingerprint,
    }
    return M._hostAbi
end

local function is_trusted_path(absPath, extraRoots)
    local isInside = platform.call("is_inside", absPath, absPath)
    local function checkRoot(root)
        if type(root) ~= "string" or root == "" then return false end
        local canRoot = (fs.realpath and fs.realpath(root)) or util.abs(root)
        local fn = platform.current() and platform.current().is_inside
        if type(fn) == "function" then
            return fn(absPath, canRoot)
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

--- Verify whether a prebuilt native plugin binary is ABI-compatible with the
-- running `gcpkg` executable (100% delegated to `gcpkg.abi` + `platform.binary()`).
function M.check_abi(spec, binaryPath)
    local h = M.host_runtime_abi()
    local rt = h.runtime or {}
    if spec.abi_version and rt.abi_version and tonumber(spec.abi_version) ~= tonumber(rt.abi_version) then
        return false, "plugin abi_version=" .. tostring(spec.abi_version) .. " != runtime " .. tostring(rt.abi_version)
    end
    if spec.lua_version_num and rt.lua_version_num and tonumber(spec.lua_version_num) ~= tonumber(rt.lua_version_num) then
        return false, "plugin lua_version=" .. tostring(spec.lua_version_num) .. " != runtime " .. tostring(rt.lua_version_num)
    end

    local okAbi, abiMod = pcall(require, "gcpkg.abi")
    if not (okAbi and abiMod) then return true, nil end

    local binAudit = nil
    local binMod = platform.binary()
    if binMod and type(binMod.inspect_file) == "function" then
        local okI, info = pcall(binMod.inspect_file, binaryPath)
        if okI and type(info) == "table" then
            binAudit = {
                binary_count = 1, elf_count = 1,
                static_only = info.is_static == true,
                needed = info.needed or {},
                isa_levels = info.isa_levels or {},
                libc_flavors = info.libc_flavors or {},
                cxx_runtimes = info.cxx_runtimes or {},
                max_libc_versions = info.max_libc_versions or {},
                max_stdlib_versions = info.max_stdlib_versions or {},
                highest_ring = info.highest_ring or 0,
            }
            -- Guard against conflicting C++ runtimes inside the gcpkg process.
            if h.exe_audit and type(h.exe_audit.cxx_runtimes) == "table" and #h.exe_audit.cxx_runtimes > 0
               and type(info.cxx_runtimes) == "table" and #info.cxx_runtimes > 0 then
                local hostSet = {}
                for _, r in ipairs(h.exe_audit.cxx_runtimes) do hostSet[r] = true end
                for _, r in ipairs(info.cxx_runtimes) do
                    if not hostSet[r] then
                        return false, "plugin C++ runtime '" .. tostring(r) ..
                               "' conflicts with gcpkg host binary runtime (" ..
                               table.concat(h.exe_audit.cxx_runtimes, ",") .. ")"
                    end
                end
            end
        end
    end

    if type(spec.abi) == "table" or binAudit then
        local pseudoManifest = {
            name = spec.name or util.basename(binaryPath),
            abi_surface = spec.abi_surface or "c",
            abi = spec.abi or {},
            binary_audit = binAudit,
            elf_audit = binAudit,
        }
        local cmp = abiMod.compare_host(pseudoManifest, h.host_facts or {}, { allow_in_place = true })
        if cmp and cmp.compatible == false then
            local reasons = {}
            for _, d in ipairs(cmp.diagnostics or {}) do
                reasons[#reasons + 1] = tostring(d.code or "ABI") .. ": " .. tostring(d.message or "")
            end
            return false, table.concat(reasons, "; ")
        end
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

--- Load a compiled native shared-library plugin via its explicit Lua descriptor.
function M.load(spec)
    assert(type(spec) == "table", "gcpkg.plugins.load: descriptor table required")
    assert(type(spec.path) == "string" and spec.path ~= "", "gcpkg.plugins.load: `path` required")
    assert(type(spec.entrypoint) == "string" and spec.entrypoint ~= "",
        "gcpkg.plugins.load: explicit `entrypoint` symbol must be declared by the plugin Lua script")
    assert(gcpkg and gcpkg.sys and type(gcpkg.sys.load_plugin) == "function",
        "gcpkg.plugins: runtime does not support native plugin loading (gcpkg.sys.load_plugin)")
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

local function plugin_cache_key(spec, h)
    local tc = require("gcpkg.toolchain")
    local lang = (spec.lang == "cxx" or spec.lang == "cpp") and "cxx" or "cc"
    local rt = h.runtime or {}
    local hf = h.host_facts or {}
    local parts = {
        tostring(spec.name),
        tostring(spec.entrypoint),
        tostring(spec.abi_mode or "gcpkg_vtable"),
        lang,
        tostring(rt.abi_version or ""),
        tostring(rt.lua_version_num or ""),
        tostring(rt.ext or ""),
        tostring(h.exe_fingerprint or ""),
        tostring(hf.os or "") .. "/" .. tostring(hf.arch or "") .. "/" .. tostring(hf.libc or "") .. "/" .. tostring(hf.libc_version or ""),
        tostring(tc.fingerprint(lang)),
    }
    for _, s in ipairs(spec.sources or {}) do
        parts[#parts + 1] = tostring(s)
        if fs.isfile(s) then
            local content = fs.read(s) or ""
            parts[#parts + 1] = (gcpkg.sys.sha256_str and gcpkg.sys.sha256_str(content)) or tostring(#content)
        end
    end
    for _, f in ipairs(spec.cflags or {}) do parts[#parts + 1] = tostring(f) end
    for _, f in ipairs(spec.ldflags or {}) do parts[#parts + 1] = tostring(f) end
    local payload = table.concat(parts, "|")
    if gcpkg.sys.sha256_str then
        return gcpkg.sys.sha256_str(payload):sub(1, 16)
    end
    return tostring(#payload)
end

--- Resolve & load a native plugin descriptor:
--   * If `spec.prebuilt` entries exist, checks ABI compatibility against the running
--     `gcpkg` host binary (`M.check_abi`). First compatible binary wins.
--   * Otherwise (default: source distribution), compiles `spec.sources` for the HOST
--     ABI via the active toolchain driver plugin (`compile_shared_plugin`), caches
--     under `<store>/.gcpkg/plugins/<name>-<hostAbiHash><ext>`, and loads it.
function M.build_and_load(spec)
    assert(type(spec) == "table", "gcpkg.plugins.build_and_load: descriptor table required")
    assert(type(spec.name) == "string" and spec.name ~= "", "gcpkg.plugins.build_and_load: `name` required")
    assert(type(spec.entrypoint) == "string" and spec.entrypoint ~= "",
        "gcpkg.plugins.build_and_load: explicit `entrypoint` symbol must be declared by the plugin Lua script")

    -- Optional prebuilt fast-path (strictly verified against host gcpkg ABI)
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
    local hash = plugin_cache_key(spec, h)
    local outDir = spec.out_dir or util.join(paths.state_root(), "plugins")
    local safeName = spec.name:gsub("[^%w_%-]", "_")
    local outPath = util.join(outDir, safeName .. "-" .. hash .. (rt.ext or ""))

    if not fs.isfile(outPath) then
        fs.mkdirs(outDir)
        local tc = require("gcpkg.toolchain")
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
        tc.compile_shared_plugin({
            host_only = true,
            abi_mode = abiMode,
            lang = (spec.lang == "cxx" or spec.lang == "cpp") and "cxx" or "cc",
            compiler = spec.compiler,
            sources = absSources,
            output = outPath,
            includes = includes,
            cflags = spec.cflags or {},
            ldflags = spec.ldflags or {},
            log = spec.log,
            quiet = spec.quiet ~= false,
        })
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
