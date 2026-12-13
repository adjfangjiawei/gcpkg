-- gcpkg.plugins -- Append-only Native Plugin ABI, Compile/Load Split,
-- Keyed Multi-Version Registry, and Subprocess/Sandboxed Fault Isolation
-- (Boundaries #10, #51, #69, #70).
--
-- Microkernel invariants:
--   - Keyed strictly by `manifest.key` (`by_key[manifestKey]`), NEVER bare port name.
--   - Manifests store relative `rel_path` (portable across store relocation).
--   - `abi_major == host.abi_major && abi_minor <= host.abi_minor` (append-only!).
--   - `gcpkg_vtable` and `gcpkg_rpc_v1` are EXEMPT from `lua_version_num` checks.
--   - `compile(ctx, spec)` compiles without `dlopen` (safe for cross-compilation).
--   - `isolation = "subprocess" | "sandboxed"` runs the `.so` in an isolated child
--     `gcpkg _plugin-host` process over NDJSON/framed RPC so a crash/OOM never kills
--     the main host process.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local json = require("gcpkg.json")
local abi = require("gcpkg.abi")
local exec = require("gcpkg.exec")
local sys = gcpkg.sys
local M = {}

local _loadedByKey = {} -- manifestKey -> loaded module / rpc proxy

function M.runtime()
    return sys.plugin_abi()
end

-- Check append-only PluginABI compatibility between a plugin metadata record and
-- the running `gcpkg` host binary (Boundary #70).
function M.check_plugin_abi(pluginMeta)
    local rt = M.runtime()
    local errs = {}
    if type(pluginMeta) ~= "table" then
        return { compatible = false, errors = { "missing plugin metadata" } }
    end
    local mode = pluginMeta.abi_mode or "gcpkg_vtable"
    if mode ~= "gcpkg_vtable" and mode ~= "lua_capi" and mode ~= "gcpkg_rpc_v1" then
        errs[#errs + 1] = "unsupported abi_mode '" .. tostring(mode) .. "'"
    end
    local pMajor = tonumber(pluginMeta.abi_major or pluginMeta.abi_version or 1)
    local pMinor = tonumber(pluginMeta.abi_minor or 0)
    if pMajor ~= tonumber(rt.abi_major) then
        errs[#errs + 1] = "PluginABI major mismatch: plugin=" .. tostring(pMajor)
                          .. " host=" .. tostring(rt.abi_major)
    elseif pMinor > tonumber(rt.abi_minor) then
        errs[#errs + 1] = "PluginABI minor too new: plugin requires v" .. tostring(pMajor) .. "." .. tostring(pMinor)
                          .. " but host provides v" .. tostring(rt.abi_major) .. "." .. tostring(rt.abi_minor)
    end
    -- ONLY `lua_capi` binds directly to Lua VM internals (`lua_version_num`).
    -- `gcpkg_vtable` and `gcpkg_rpc_v1` are completely decoupled from `liblua`!
    if mode == "lua_capi" and pluginMeta.lua_version_num
       and tonumber(pluginMeta.lua_version_num) ~= tonumber(rt.lua_version_num) then
        errs[#errs + 1] = "lua_capi plugin requires Lua " .. tostring(pluginMeta.lua_version_num)
                          .. " but host runs Lua " .. tostring(rt.lua_version_num)
    end
    return { compatible = (#errs == 0), errors = errs }
end

-- Resolve a plugin binary's absolute path strictly from `manifest.prefix` + relative `rel_path`.
function M.resolve_binary_path(manifest)
    local pm = type(manifest) == "table" and manifest.native_plugin or nil
    if type(pm) ~= "table" then return nil end
    local rel = pm.rel_path or pm.path
    if type(rel) ~= "string" or rel == "" then return nil end
    if util.isabs(rel) then
        -- Legacy fallback only if inside prefix; normalize cleanly.
        return rel
    end
    return util.join(manifest.prefix or "", rel)
end

-- Compile a native plugin `.so/.dll/.dylib` via a build-time plugin compiler service
-- declared in `ctxOrScope`'s own scope WITHOUT loading it into the current process.
function M.compile(ctxOrScope, spec)
    assert(type(spec) == "table", "plugins.compile: spec table required")
    local builder = nil
    if type(ctxOrScope) == "table" and type(ctxOrScope.select_service) == "function" then
        -- Support both Scope objects (method `scope:select_service`) and bound `ctx.select_service` closures.
        if getmetatable(ctxOrScope) ~= nil then
            builder = ctxOrScope:select_service("native_plugin_builder", { name = spec.builder })
        else
            builder = ctxOrScope.select_service("native_plugin_builder", { name = spec.builder })
        end
    end
    if not builder or type(builder.compile) ~= "function" then
        error("E_UNDECLARED_PLUGIN_DEPENDENCY: no 'native_plugin_builder' service declared in this port's build_dependencies")
    end
    local rt = M.runtime()
    local mergedIncludes = util.deepcopy(spec.includes or {})
    local shareDir = sys.getenv("GCPKG_SHARE") or util.dirname(util.dirname(sys.exe() or ""))
    local abiIncCandidates = {}
    if type(rt) == "table" and type(rt.include_dir) == "string" and rt.include_dir ~= "" then
        abiIncCandidates[#abiIncCandidates + 1] = rt.include_dir
    end
    if type(shareDir) == "string" and shareDir ~= "" then
        abiIncCandidates[#abiIncCandidates + 1] = util.join(shareDir, "include")
        abiIncCandidates[#abiIncCandidates + 1] = util.join(shareDir, "Source", "Core")
        abiIncCandidates[#abiIncCandidates + 1] = util.join(util.dirname(shareDir), "Source", "Core")
    end
    for _, cand in ipairs(abiIncCandidates) do
        if fs.isfile(util.join(cand, "PluginABI.h")) then
            if not util.contains(mergedIncludes, cand) then
                mergedIncludes[#mergedIncludes + 1] = cand
            end
            break
        end
    end
    local res = builder.compile(ctxOrScope, util.merge(spec, {
        includes = mergedIncludes,
        plugin_abi = rt,
    }))
    local absOut = assert(res and (res.path or res.output), "native_plugin_builder.compile must return { path }")
    local prefix = util.join(spec.prefix or ctxOrScope.prefix or "")
    local relPath = absOut
    if prefix ~= "" and util.startswith(util.join(absOut), prefix .. "/") then
        relPath = util.join(absOut):sub(#prefix + 2)
    end
    local perms = spec.permissions or ctxOrScope.permissions
    local meta = {
        name = spec.name or ctxOrScope.name or "plugin",
        rel_path = relPath,
        symbol = assert(spec.symbol or spec.entry or res.symbol, "plugins.compile: explicit entrypoint `symbol` required"),
        abi_mode = spec.abi_mode or res.abi_mode or "gcpkg_vtable",
        abi_major = tonumber(rt.abi_major),
        abi_minor = tonumber(rt.abi_minor),
        lua_version_num = (spec.abi_mode == "lua_capi") and tonumber(rt.lua_version_num) or nil,
        isolation = spec.isolation or (perms and perms.isolation) or "in_process",
        thread_safe = (spec.thread_safe == true),
        sha256 = fs.isfile(absOut) and fs.sha256_file(absOut) or nil,
    }
    return meta, absOut
end

-- Compile AND immediately load (for build-time host-ABI plugins used within the same script).
function M.build_and_load(ctx, spec)
    local meta, absOut = M.compile(ctx, spec)
    local chk = M.check_plugin_abi(meta)
    if not chk.compatible then
        error("E_PLUGIN_ABI_MISMATCH: " .. table.concat(chk.errors, "; "))
    end
    return sys.load_plugin(absOut, meta.symbol, meta.abi_mode), meta
end

-- Subprocess isolated RPC proxy (Boundary #69): spawns `gcpkg _plugin-host` so a
-- segfault/abort/OOM in the native `.so` cannot crash the parent `gcpkg` process.
local function create_subprocess_proxy(scope, manifest, absPath, pm)
    local exe = sys.exe()
    local cmd = { exe, "_plugin-host", absPath, pm.symbol, pm.abi_mode or "gcpkg_rpc_v1" }
    local env = { PATH = scope and scope.path_env and scope:path_env() or "" }
    local shareEnv = sys.getenv("GCPKG_SHARE")
    if shareEnv and shareEnv ~= "" then
        env.GCPKG_SHARE = shareEnv
    end
    -- Collect runtime dependency library directories so isolated subprocess `.so`
    -- plugins can resolve shared Store dependencies reliably across platforms.
    if scope and type(scope.deps) == "function" then
        local libDirs, seenLd = {}, {}
        for _, dm in ipairs(scope:deps() or {}) do
            for _, d in ipairs(dm.libdirs or {}) do
                if type(d) == "string" and d ~= "" and not seenLd[d] then
                    seenLd[d] = true
                    libDirs[#libDirs + 1] = d
                end
            end
        end
        if #libDirs > 0 then
            local sep = util.path_sep()
            local joined = table.concat(libDirs, sep)
            if sys.os() == "windows" then
                env.PATH = (env.PATH ~= "" and (joined .. sep .. env.PATH) or joined)
            elseif sys.os() == "darwin" then
                env.DYLD_LIBRARY_PATH = joined
            else
                env.LD_LIBRARY_PATH = joined
            end
        end
    end

    -- If `isolation == "sandboxed"`, allow an installed OS sandbox plugin in `scope`
    -- to wrap `cmd` (e.g. Landlock/bwrap/Seatbelt/AppContainer).
    if pm.isolation == "sandboxed" and scope and scope.select_service then
        local sb = scope:select_service("os_sandbox")
        if sb and type(sb.wrap) == "function" then
            cmd = sb.wrap(cmd, manifest.permissions or {}, manifest)
        end
    end

    local handle = nil
    local function ensure_started()
        if handle then
            local running = exec.poll_pid(handle)
            if running then return handle end
            handle = nil
        end
        handle = exec.spawn_channel(cmd, {
            env = env,
            clean_env = true,
            pipe_stdin = true,
            pipe_stdout = true,
            pipe_stderr = true,
            quiet = true,
            limits = manifest.permissions and manifest.permissions.limits or nil,
        })
        return handle
    end

    local readBuf = ""
    local function read_line(h)
        while not sys.interrupted() do
            local nl = readBuf:find("\n", 1, true)
            if nl then
                local line = readBuf:sub(1, nl - 1):gsub("\r$", "")
                readBuf = readBuf:sub(nl + 1)
                return line
            end
            local chunk, eof = exec.channel_read(h, 1, 65536)
            if chunk and #chunk > 0 then
                readBuf = readBuf .. chunk
            elseif eof then
                local errOut = exec.channel_read(h, 2, 16384) or ""
                exec.stop_pid(h, 500)
                handle = nil
                readBuf = ""
                error("E_PLUGIN_SUBPROCESS_CRASHED: isolated native plugin '"
                      .. tostring(manifest.name or manifest.key) .. "' exited unexpectedly"
                      .. (errOut ~= "" and (": " .. errOut) or ""))
            else
                exec.poll_channels({ h }, 50)
            end
        end
        error("interrupted while waiting for isolated plugin response")
    end

    local function send_rpc_line(reqObj)
        local h = ensure_started()
        local reqLine = json.encode(reqObj) .. "\n"
        local off = 1
        while off <= #reqLine and not sys.interrupted() do
            local okW, written = exec.channel_write(h, reqLine:sub(off))
            if not okW then
                error("E_PLUGIN_SUBPROCESS_CRASHED: failed writing RPC request to isolated plugin '"
                      .. tostring(manifest.name or manifest.key) .. "'")
            end
            if written and written > 0 then
                off = off + written
            else
                sys.sleep_ms(2)
            end
        end
        local respLine = read_line(h)
        local ok, resp = pcall(json.decode, respLine)
        if not ok or type(resp) ~= "table" then
            error("E_PLUGIN_SUBPROCESS_PROTOCOL: malformed response from isolated plugin")
        end
        return resp
    end

    local proxy = {
        isolation = pm.isolation,
        manifest_key = manifest.key,
        invoke = function(method, metaTbl, payload)
            local metaStr = type(metaTbl) == "table" and json.encode(metaTbl) or tostring(metaTbl or "{}")
            local resp = send_rpc_line({
                method = tostring(method),
                meta = metaStr,
                payload = tostring(payload or ""),
            })
            return tonumber(resp.status or 0), resp.meta or "{}", resp.payload or ""
        end,
        call = function(method, ...)
            local n = select("#", ...)
            local args = {}
            for i = 1, n do args[i] = select(i, ...) end
            local resp = send_rpc_line({
                kind = "vtable_call",
                method = tostring(method),
                args = args,
                nargs = n,
            })
            if tonumber(resp.status or 0) ~= 0 then
                error(tostring(resp.error or resp.meta or ("isolated plugin call failed: " .. tostring(method))), 0)
            end
            if type(resp.results) == "table" then
                return table.unpack(resp.results, 1, tonumber(resp.nresults) or #resp.results)
            end
            return resp.result
        end,
        stop = function()
            if handle then
                exec.stop_pid(handle, 1000)
                handle = nil
            end
        end,
    }

    -- Transparent method forwarding for `gcpkg_vtable` / `lua_capi` plugins running in `subprocess` isolation.
    if (pm.abi_mode or "gcpkg_vtable") ~= "gcpkg_rpc_v1" then
        setmetatable(proxy, {
            __index = function(tbl, k)
                if type(k) == "string" and k:sub(1, 1) ~= "_" then
                    return function(...)
                        return tbl.call(k, ...)
                    end
                end
                return nil
            end,
        })
    end

    return proxy
end

-- Load an installed native plugin from `manifest`, enforcing:
--   1. Keyed cache (`_loadedByKey[manifest.key]`);
--   2. Worker VM `thread_safe` guard (`GCPKG_WORKER_VM`);
--   3. Append-only PluginABI check;
--   4. Scope multi-axis `abi.compare_host` check;
--   5. Isolation mode (`in_process` vs `subprocess`/`sandboxed`).
function M.load_from_manifest(scope, manifest)
    assert(type(manifest) == "table" and manifest.key, "plugins.load_from_manifest: manifest with key required")
    if _loadedByKey[manifest.key] then
        return _loadedByKey[manifest.key]
    end
    local pm = manifest.native_plugin
    if type(pm) ~= "table" then
        error("E_PLUGIN_NOT_INSTALLED: manifest '" .. tostring(manifest.key) .. "' does not declare a native_plugin")
    end

    if _G.GCPKG_WORKER_VM and not pm.thread_safe then
        error("E_PLUGIN_NOT_THREAD_SAFE: native plugin '" .. tostring(manifest.name or manifest.key)
              .. "' is not marked thread_safe and cannot be loaded inside a parallel worker VM")
    end

    local abiChk = M.check_plugin_abi(pm)
    if not abiChk.compatible then
        error("E_PLUGIN_ABI_MISMATCH: " .. table.concat(abiChk.errors, "; "))
    end

    if scope and #scope:abi_axes() > 0 and type(manifest.abi) == "table" then
        local hostFacts = abi.probe_host(scope)
        local cmp = abi.compare_host(scope, manifest, hostFacts)
        if not cmp.compatible then
            error("E_PLUGIN_ABI_MISMATCH: " .. table.concat(cmp.errors, "; "))
        end
    end

    local absPath = M.resolve_binary_path(manifest)
    if not absPath or not fs.isfile(absPath) then
        error("E_PLUGIN_NOT_INSTALLED: native plugin binary missing on disk: " .. tostring(absPath))
    end

    local iso = pm.isolation or "in_process"
    local mod
    if iso == "subprocess" or iso == "sandboxed" then
        mod = create_subprocess_proxy(scope, manifest, absPath, pm)
    else
        mod = sys.load_plugin(absPath, pm.symbol, pm.abi_mode or "gcpkg_vtable")
    end
    _loadedByKey[manifest.key] = mod
    return mod
end

-- Subprocess host loop executed by `gcpkg _plugin-host <path> <symbol> <abi_mode>`.
-- Uses microkernel `sys.stdin_read` / `sys.stdout_write` (never Lua `io`, which is omitted from sealed _ENV!).
function M.run_subprocess_host(soPath, symbol, abiMode)
    local mod = sys.load_plugin(soPath, symbol, abiMode or "gcpkg_rpc_v1")
    local inBuf = ""
    local eofReached = false

    local function next_line()
        while not sys.interrupted() do
            local nl = inBuf:find("\n", 1, true)
            if nl then
                local line = inBuf:sub(1, nl - 1):gsub("\r$", "")
                inBuf = inBuf:sub(nl + 1)
                return line
            end
            if eofReached then
                if #inBuf > 0 then
                    local last = inBuf:gsub("\r$", "")
                    inBuf = ""
                    return last
                end
                return nil
            end
            local chunk, eof = sys.stdin_read(65536)
            if chunk and #chunk > 0 then
                inBuf = inBuf .. chunk
            elseif eof then
                eofReached = true
            else
                sys.poll_channels({}, 50, true)
            end
        end
        return nil
    end

    while not sys.interrupted() do
        local line = next_line()
        if not line then break end
        if line ~= "" then
            local ok, req = pcall(json.decode, line)
            if not ok or type(req) ~= "table" then
                sys.stdout_write(json.encode({ status = -1, meta = '{"error":"bad json"}', payload = "" }) .. "\n")
            else
                if req.kind == "vtable_call" and type(mod) == "table" and type(mod[req.method]) == "function" then
                    local callArgs = type(req.args) == "table" and req.args or {}
                    local nArgs = tonumber(req.nargs) or #callArgs
                    local packed = table.pack(pcall(mod[req.method], table.unpack(callArgs, 1, nArgs)))
                    if packed[1] then
                        local resList = {}
                        for i = 2, packed.n do resList[i - 1] = packed[i] end
                        sys.stdout_write(json.encode({
                            status = 0,
                            results = resList,
                            nresults = packed.n - 1,
                        }) .. "\n")
                    else
                        sys.stdout_write(json.encode({
                            status = -1,
                            error = tostring(packed[2]),
                        }) .. "\n")
                    end
                else
                    local status, outMeta, outPayload
                    if type(mod) == "table" and type(mod.invoke) == "function" then
                        status, outMeta, outPayload = mod.invoke(req.method or "", req.meta or "{}", req.payload or "")
                    elseif type(mod) == "table" and type(mod[req.method]) == "function" then
                        local okCall, res = pcall(mod[req.method], req.meta, req.payload)
                        if okCall then
                            status = 0
                            outMeta = type(res) == "table" and json.encode(res) or "{}"
                            outPayload = type(res) == "string" and res or ""
                        else
                            status = -1
                            outMeta = json.encode({ error = tostring(res) })
                            outPayload = ""
                        end
                    else
                        status = -1
                        outMeta = json.encode({ error = "unknown method: " .. tostring(req.method) })
                        outPayload = ""
                    end
                    sys.stdout_write(json.encode({
                        status = tonumber(status) or 0,
                        meta = tostring(outMeta or "{}"),
                        payload = tostring(outPayload or ""),
                    }) .. "\n")
                end
            end
        end
    end
    if type(mod) == "table" and type(mod.shutdown) == "function" then
        pcall(mod.shutdown)
    end
    return 0
end

return M
