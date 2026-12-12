-- Pure microkernel toolchain dispatcher.
--
-- Contains ZERO hardcoded compiler names, linker names, vendor paths, or
-- driver-specific flags. All concrete compiler/linker/bintool/ABI-flag logic
-- lives in versioned toolchain driver plugins declared in
-- `<ports-root>/toolchains/drivers.yaml` (e.g. `core-ports/toolchains/llvm-project/driver.lua`,
-- `core-ports/toolchains/gcc--gnu/driver.lua`, `core-ports/toolchains/zig--ziglang/driver.lua`).
--
-- Configuration precedence:
--   CLI > triplet (if CLI) > project (gcpkg.yaml / workspace.yaml) >
--   triplet (default) > user config.yaml > env > driver plugins (by priority).
local util = require("gcpkg.util")
local paths = require("gcpkg.paths")
local fs = require("gcpkg.fs")
local yaml = require("gcpkg.yaml")

local M = { current = nil, cache = {}, described = false }

local registryCache = {}
local driverModuleCache = {}

local function getenv(k)
    return gcpkg.sys.getenv(k) or ""
end

local function nonempty(v)
    return type(v) == "string" and v ~= "" and v or nil
end

local function push(list, v)
    v = nonempty(v)
    if v then list[#list + 1] = v end
end

local function firstIn(list)
    for _, v in ipairs(list) do
        if nonempty(v) then return v end
    end
    return nil
end

local function basename(path)
    return tostring(path or ""):match("([^/\\]+)$") or tostring(path or "")
end

local function trim(s)
    return util.trim(s or "")
end

local function path_sep_pat()
    return require("gcpkg.platform").field("list_sep_pattern", "[^:]+")
end

-- Pure PATH lookup: resolving a tool must never spawn a child process.
local function path_has_program(name)
    if type(name) ~= "string" or name == "" then return false end
    local plat = require("gcpkg.platform")
    if plat.call("has_path_sep", name) then return fs.isfile(name) end
    local path = getenv("PATH")
    if path == "" then path = plat.field("default_search_path", "") end
    local suffixes = plat.field("exe_suffixes", {})
    for dir in path:gmatch(path_sep_pat()) do
        local base = util.join(dir, name)
        if fs.isfile(base) then return true end
        for _, ext in ipairs(suffixes) do
            if fs.isfile(base .. ext) then return true end
        end
    end
    return false
end

--------------------------------------------------------------------------------
-- Generic Driver Plugin Registry (`<ports-root>/toolchains/drivers.yaml`)

local function effective_roots(roots)
    if type(roots) == "table" and #roots > 0 then return roots end
    local okPort, port = pcall(require, "gcpkg.port")
    if okPort and port and port.get_roots then
        local r = port.get_roots()
        if type(r) == "table" and #r > 0 then return r end
    end
    local share = gcpkg and gcpkg.sys and gcpkg.sys.share and gcpkg.sys.share() or nil
    if share and share ~= "" then
        local out = {}
        local cp = util.join(share, "core-ports")
        if fs.isdir(cp) then out[#out + 1] = cp end
        local p = util.join(share, "ports")
        if fs.isdir(p) then out[#out + 1] = p end
        if #out > 0 then return out end
    end
    return {}
end

local function load_driver_registry(roots)
    roots = effective_roots(roots)
    local cacheKey = table.concat(roots, "\0")
    if registryCache[cacheKey] then return registryCache[cacheKey] end

    local byName, aliasMap = {}, {}
    -- Later roots have lower priority than earlier roots (project overrides core-ports).
    for i = #roots, 1, -1 do
        local root = roots[i]
        local regPath = util.join(root, "toolchains", "drivers.yaml")
        if fs.isfile(regPath) then
            local ok, doc = pcall(yaml.parse_file, regPath)
            if ok and type(doc) == "table" and type(doc.drivers) == "table" then
                for drvName, spec in pairs(doc.drivers) do
                    if type(spec) == "table" then
                        local portRel = tostring(spec.port or ("toolchains/" .. drvName))
                        local drvFile = tostring(spec.driver or "driver.lua")
                        local fullPath = util.join(root, portRel, drvFile)
                        if fs.isfile(fullPath) then
                            local entry = {
                                name = drvName,
                                port = portRel,
                                path = fullPath,
                                priority = tonumber(spec.priority) or 100,
                                default = spec.default == true,
                                abi_family = spec.abi_family or drvName,
                                supports_libc_floor = spec.supports_libc_floor == true,
                                default_linkage = spec.default_linkage,
                                forced_stdlib = spec.forced_stdlib,
                                stdlib_support = type(spec.stdlib_support) == "table" and spec.stdlib_support or nil,
                                opt_in_env = spec.opt_in_env,
                                aliases = type(spec.aliases) == "table" and spec.aliases or {},
                            }
                            byName[drvName] = entry
                            aliasMap[drvName] = drvName
                            for _, a in ipairs(entry.aliases) do
                                aliasMap[tostring(a)] = drvName
                            end
                        end
                    end
                end
            end
        end
    end

    local ordered = {}
    for _, entry in pairs(byName) do ordered[#ordered + 1] = entry end
    table.sort(ordered, function(a, b)
        if a.priority ~= b.priority then return a.priority < b.priority end
        return a.name < b.name
    end)
    local reg = { by_name = byName, aliases = aliasMap, ordered = ordered }
    registryCache[cacheKey] = reg
    return reg
end

local function load_driver_module(entry)
    if not entry or not entry.path then return nil end
    if driverModuleCache[entry.path] then return driverModuleCache[entry.path] end
    local ok, mod = pcall(gcpkg.sys.loadchunk, entry.path)
    if ok and type(mod) == "table" then
        driverModuleCache[entry.path] = mod
        return mod
    end
    return nil
end

function M.drivers(roots)
    local reg = load_driver_registry(roots)
    local out = {}
    for _, entry in ipairs(reg.ordered) do
        local mod = load_driver_module(entry)
        if mod then
            out[#out + 1] = { entry = entry, mod = mod }
        end
    end
    return out
end

function M.driver(name, roots)
    if not name or name == "" then return nil end
    local reg = load_driver_registry(roots)
    local canon = reg.aliases[tostring(name):lower()] or reg.aliases[tostring(name)] or tostring(name)
    local entry = reg.by_name[canon]
    if not entry then return nil end
    return load_driver_module(entry), entry
end

function M.default_driver(roots)
    local list = M.drivers(roots)
    for _, item in ipairs(list) do
        if item.entry.default then return item.mod, item.entry end
    end
    if list[1] then return list[1].mod, list[1].entry end
    return nil, nil
end

function M.driver_for_binary(binary, roots)
    if not binary or binary == "" then return nil, nil end
    for _, item in ipairs(M.drivers(roots)) do
        if type(item.mod.matches) == "function" then
            local ok, matched = pcall(item.mod.matches, binary)
            if ok and matched then return item.mod, item.entry end
        end
    end
    return nil, nil
end

function M.driver_cli(cmd, o, cfg)
    local drv = M.driver(cmd, cfg and cfg.ports)
    if drv and type(drv.cli) == "function" then
        return drv.cli(o, cfg, M)
    end
    return nil
end

function M.default_backend(roots)
    local _, entry = M.default_driver(roots)
    return (entry and entry.name) or "default"
end

function M.default_compiler(kind)
    local drv = M.active_driver()
    if drv and type(drv.default_binary) == "function" then
        return drv.default_binary(kind)
    end
    return (kind == "cxx") and "c++" or "cc"
end

function M.normalize_family(raw, roots)
    if raw == nil then return nil end
    local s = tostring(raw):lower():match("^%s*(.-)%s*$")
    if s == "" then return nil end
    local reg = load_driver_registry(roots)
    if reg.aliases[s] then return reg.aliases[s] end
    for _, entry in ipairs(reg.ordered) do
        if s:find(entry.name, 1, true) then return entry.name end
        for _, a in ipairs(entry.aliases or {}) do
            local al = tostring(a):lower()
            if al ~= "" and s:find(al, 1, true) then return entry.name end
        end
    end
    return nil
end

function M.abi_family(family, roots)
    if not family or family == "" then return nil end
    local drv, entry = M.driver(family, roots)
    if entry and entry.abi_family then return entry.abi_family end
    if drv and drv.abi_family then return drv.abi_family end
    return family
end

function M.policy_info(policy, roots)
    local forced = type(policy) == "string" and policy:match("^([%w_%-]+)%-only$") or nil
    local defName = M.default_backend(roots)
    if not forced then
        return {
            forced_family = nil,
            is_default_family = true,
            default_linkage = nil,
            forced_stdlib = nil,
            stdlib_support = nil,
        }
    end
    local drv, entry = M.driver(forced, roots)
    local canon = (entry and entry.name) or forced
    return {
        forced_family = canon,
        is_default_family = (canon == defName),
        default_linkage = (entry and entry.default_linkage) or (drv and drv.default_linkage) or nil,
        forced_stdlib = (entry and entry.forced_stdlib) or (drv and drv.forced_stdlib) or nil,
        stdlib_support = (entry and entry.stdlib_support) or (drv and drv.stdlib_support) or nil,
    }
end

function M.select_backend_for_abi(libcFlavor, libcVer, hostLibcVer, roots)
    local okAbi, abiMod = pcall(require, "gcpkg.abi")
    local rt = (okAbi and abiMod and libcFlavor) and (abiMod.rules(roots).libc_runtimes or {})[libcFlavor] or nil
    if rt and rt.version_floor == true and libcVer and hostLibcVer then
        for _, item in ipairs(M.drivers(roots)) do
            if item.entry.supports_libc_floor or item.mod.supports_libc_floor then
                return item.entry.name
            end
        end
    end
    return nil
end

function M.stdlib_aliases(roots)
    local out = {}
    for _, item in ipairs(M.drivers(roots)) do
        if type(item.mod.stdlib_aliases) == "table" then
            for k, v in pairs(item.mod.stdlib_aliases) do
                out[tostring(k):lower()] = v
            end
        end
    end
    return out
end

function M.isa_flag(isa, arch, overrideFamily)
    local drv = M.active_driver(overrideFamily)
    if drv and type(drv.isa_flag) == "function" then
        return drv.isa_flag(isa, arch)
    end
    return nil
end

function M.build_type_flags(bt, overrideFamily)
    local drv = M.active_driver(overrideFamily)
    if drv and type(drv.build_type_flags) == "function" then
        return drv.build_type_flags(bt)
    end
    return ""
end

function M.pic_flag(overrideFamily)
    local drv = M.active_driver(overrideFamily)
    if drv and type(drv.pic_flag) == "function" then
        return drv.pic_flag()
    end
    return nil
end

function M.std_flag(lang, std, overrideFamily)
    local drv = M.active_driver(overrideFamily)
    if drv and type(drv.std_flag) == "function" then
        return drv.std_flag(lang, std)
    end
    return nil
end

function M.tool_dirs(roots)
    local out, seen = {}, {}
    for _, item in ipairs(M.drivers(roots)) do
        if type(item.mod.tool_dirs) == "function" then
            local ok, dirs = pcall(item.mod.tool_dirs, M)
            if ok and type(dirs) == "table" then
                for _, d in ipairs(dirs) do
                    if type(d) == "string" and d ~= "" and not seen[d] then
                        seen[d] = true
                        out[#out + 1] = d
                    end
                end
            end
        end
    end
    return out
end

function M.runtime_search_dirs(roots)
    local out, seen = {}, {}
    for _, item in ipairs(M.drivers(roots)) do
        if type(item.mod.runtime_search_dirs) == "function" then
            local ok, dirs = pcall(item.mod.runtime_search_dirs, M)
            if ok and type(dirs) == "table" then
                for _, d in ipairs(dirs) do
                    if type(d) == "string" and d ~= "" and not seen[d] then
                        seen[d] = true
                        out[#out + 1] = d
                    end
                end
            end
        end
    end
    return out
end

function M.elf_comment_signatures(roots)
    local out = {}
    for _, item in ipairs(M.drivers(roots)) do
        if type(item.mod.elf_comment_signatures) == "table" then
            for _, sig in ipairs(item.mod.elf_comment_signatures) do
                out[#out + 1] = sig
            end
        end
    end
    return out
end

function M.compile_flag_spec(overrideFamily)
    local drv = M.active_driver(overrideFamily)
    if drv and type(drv.compile_flag_spec) == "table" then
        return drv.compile_flag_spec
    end
    return { compile_only = {}, preprocess = {}, output = {} }
end

function M.compile_shared_plugin(opts, overrideFamily)
    opts = opts or {}
    local drv = M.active_driver(overrideFamily)
    if drv and type(drv.compile_shared_plugin) == "function" then
        return drv.compile_shared_plugin(opts, M)
    end
    for _, item in ipairs(M.drivers()) do
        if type(item.mod.compile_shared_plugin) == "function" then
            return item.mod.compile_shared_plugin(opts, M)
        end
    end
    error("no registered toolchain driver plugin implements compile_shared_plugin()")
end

function M.compdb_provider()
    local drv = M.active_driver()
    if drv and type(drv.compdb_provider) == "function" then
        local ok, p = pcall(drv.compdb_provider, M)
        if ok and type(p) == "table" then return p end
    end
    for _, item in ipairs(M.drivers()) do
        if type(item.mod.compdb_provider) == "function" then
            local ok, p = pcall(item.mod.compdb_provider, M)
            if ok and type(p) == "table" then return p end
        end
    end
    return nil
end

function M.write_ide_config(project_dir, includes, extra_flags)
    local drv = M.active_driver()
    if drv and type(drv.write_ide_config) == "function" then
        return drv.write_ide_config(project_dir, includes, extra_flags)
    end
    return nil
end

function M.doctor_tools()
    local out, seen = {}, {}
    local drv = M.active_driver()
    if drv and type(drv.doctor_tools) == "table" then
        for _, t in ipairs(drv.doctor_tools) do
            if not seen[t] then seen[t] = true; out[#out + 1] = t end
        end
    end
    return out
end

function M.config_keys(roots)
    local keys, pathKeys = {}, {}
    for _, item in ipairs(M.drivers(roots)) do
        if type(item.mod.config_keys) == "table" then
            for _, k in ipairs(item.mod.config_keys) do keys[k] = true end
        end
        if type(item.mod.path_config_keys) == "table" then
            for _, k in ipairs(item.mod.path_config_keys) do pathKeys[k] = true end
        end
    end
    return keys, pathKeys
end

function M.validate_config(key, val, roots)
    for _, item in ipairs(M.drivers(roots)) do
        if type(item.mod.validate_config) == "function" then
            local ok, res = pcall(item.mod.validate_config, key, val)
            if not ok then error(res, 0) end
        end
    end
    return true
end

function M.inject_env()
    local e = {}
    local drv = M.active_driver()
    if drv and type(drv.extra_env) == "function" then
        for k, v in pairs(drv.extra_env(M) or {}) do e[k] = v end
    end
    return e
end

--------------------------------------------------------------------------------
-- Platform & Target Triple Normalization (Pure Generic)

function M.normalize_platform(name)
    local plat = require("gcpkg.platform")
    local id = plat.resolve_id(name)
    local loaded = plat.load(id)
    if loaded and type(loaded.os_title) == "string" then
        return loaded.os_title:lower()
    end
    return id
end

function M.platform_defaults(name)
    local platform = M.normalize_platform(name)
    local drv = M.default_driver()
    if drv and type(drv.platform_defaults) == "function" then
        return drv.platform_defaults(platform)
    end
    return { platform = platform, cc = {}, cxx = {}, ld = {}, reject = {} }
end

function M.parse_target(triple)
    triple = tostring(triple or "")
    local parts = util.split(triple, "-")
    local arch = parts[1] or "unknown"
    local rest = table.concat(parts, "-", 2)
    local androidApi = tonumber(rest:match("android(%d+)"))
    local platMod = require("gcpkg.platform")
    local system = M.normalize_platform()
    local systemTitle = platMod.field("os_title", system)
    for _, tok in ipairs(parts) do
        local low = tok:lower()
        local resolved = platMod.resolve_id(low)
        local pl = platMod.load(resolved)
        if pl and pl.id == resolved and low ~= arch:lower() then
            system = (pl.os_title or pl.id):lower()
            systemTitle = pl.os_title or pl.id
            break
        end
    end
    if rest:find("android", 1, true) then
        system = "android"
        systemTitle = "Android"
    elseif rest:find("emscripten", 1, true) or arch == "wasm32" then
        system = "emscripten"
        systemTitle = "Emscripten"
    end
    local cpuFamily = ({
        x86_64 = "x86_64", amd64 = "x86_64",
        i386 = "x86", i486 = "x86", i586 = "x86", i686 = "x86",
        aarch64 = "aarch64", arm64 = "aarch64",
        arm = "arm", armv7 = "arm", armv7l = "arm",
        riscv64 = "riscv64", wasm32 = "wasm32",
        powerpc64le = "ppc64", s390x = "s390x",
    })[arch] or arch
    local endian = (arch == "s390x" or arch == "powerpc64") and "big" or "little"
    return {
        triple = triple, arch = arch, system = system,
        system_title = systemTitle,
        android_api = androidApi,
        cpu_family = cpuFamily, cpu = arch, endian = endian,
    }
end

function M.host_triple()
    local arch = gcpkg.sys.arch() or "unknown"
    local platMod = require("gcpkg.platform")
    local suffix = platMod.field("triple_suffix", "-unknown")
    return arch .. suffix
end

--------------------------------------------------------------------------------
-- Configuration & Precedence State

function M.option(name, envNames, alias)
    local c = M.active()
    local list = {}
    push(list, c.cli[name])
    if alias then push(list, c.cli[alias]) end
    if c.triplet_cli and c.triplet then
        push(list, c.triplet[name])
        if alias then push(list, c.triplet[alias]) end
    end
    push(list, c.project[name])
    if alias then push(list, c.project[alias]) end
    if not c.triplet_cli and c.triplet then
        push(list, c.triplet[name])
        if alias then push(list, c.triplet[alias]) end
    end
    push(list, c.user[name])
    if alias then push(list, c.user[alias]) end
    for _, e in ipairs(envNames or {}) do push(list, getenv(e)) end
    return firstIn(list)
end

local function state_dir()
    local c = M.active()
    if nonempty(c.state_dir) then return c.state_dir end
    return paths.state_root()
end

function M.configure(o)
    o = o or {}
    local cliTbl = {
        cc = o.cc, cxx = o.cxx, ld = o.ld, linker = o.linker,
        target = o.target, triple = o.triple,
        sysroot = o.sysroot, cross_prefix = o.cross_prefix,
        driver = o.driver,
        libc = o.libc, libc_version = o.libc_version,
        cxx_stdlib = o.cxx_stdlib, cxx11_abi = o.cxx11_abi,
        isa = o.isa, gpu_arch = o.gpu_arch,
        numa = o.numa, abi_backend = o.abi_backend,
    }
    if type(o.driver_opts) == "table" then
        for k, v in pairs(o.driver_opts) do cliTbl[k] = v end
    end
    for k, v in pairs(o) do
        if cliTbl[k] == nil and type(v) == "string" and k ~= "state_dir" then
            cliTbl[k] = v
        end
    end
    M.current = {
        cli = cliTbl,
        triplet = type(o.triplet_preset) == "table" and o.triplet_preset or {},
        triplet_cli = o.triplet_cli == true,
        project = type(o.project) == "table" and o.project or {},
        project_abi = type(o.project_abi) == "table" and o.project_abi or {},
        user = type(o.user) == "table" and o.user or {},
        state_dir = o.state_dir,
    }
    M.cache = {}
    M.described = false
    return M.current
end

function M.with_project_abi(projAbi, projTc)
    local prev = M.current and util.deepcopy(M.current) or nil
    local cur = M.active()
    local nextCfg = util.deepcopy(cur)
    if type(projAbi) == "table" then
        nextCfg.project_abi = util.deepcopy(projAbi)
    end
    if type(projTc) == "table" then
        for k, v in pairs(projTc) do
            if nextCfg.project[k] == nil then
                nextCfg.project[k] = v
            end
        end
    end
    M.current = nextCfg
    M.cache = {}
    return prev
end

function M.restore(snap)
    M.current = snap
    M.cache = {}
end

local function abi_opt(name, envName)
    local c = M.active()
    if c.cli[name] ~= nil and tostring(c.cli[name]) ~= "" then return c.cli[name] end
    if c.triplet_cli and c.triplet and c.triplet[name] ~= nil and tostring(c.triplet[name]) ~= "" then
        return c.triplet[name]
    end
    if c.project_abi and c.project_abi[name] ~= nil and tostring(c.project_abi[name]) ~= "" then
        return c.project_abi[name]
    end
    if c.project and c.project[name] ~= nil and tostring(c.project[name]) ~= "" then
        return c.project[name]
    end
    if not c.triplet_cli and c.triplet and c.triplet[name] ~= nil and tostring(c.triplet[name]) ~= "" then
        return c.triplet[name]
    end
    if c.user and c.user[name] ~= nil and tostring(c.user[name]) ~= "" then
        return c.user[name]
    end
    if envName then
        local ev = getenv(envName)
        if ev ~= "" then return ev end
    end
    return nil
end

function M.abi_profile(hostFacts)
    if M.cache.abi_profile and not hostFacts then
        return M.cache.abi_profile
    end
    local abiMod = require("gcpkg.abi")
    local hf = hostFacts
    if not hf then
        local okHf, hfMod = pcall(require, "gcpkg.host_facts")
        if okHf then
            hf = hfMod.collect({ skip_gpu = true })
        end
    end
    local raw = {
        os = M.target_os(),
        arch = M.target_arch(),
        libc = abi_opt("libc", "GCPKG_LIBC"),
        libc_version = abi_opt("libc_version", "GCPKG_LIBC_VERSION"),
        cxx_stdlib = abi_opt("cxx_stdlib", "GCPKG_CXX_STDLIB") or abi_opt("stdlib", nil),
        cxx11_abi = abi_opt("cxx11_abi", "GCPKG_CXX11_ABI"),
        isa = abi_opt("isa", "GCPKG_ISA") or abi_opt("cpu_isa", nil),
        gpu_arch = abi_opt("gpu_arch", "GCPKG_GPU_ARCH"),
        numa = abi_opt("numa", "GCPKG_NUMA"),
        backend = abi_opt("abi_backend", "GCPKG_ABI_BACKEND") or abi_opt("backend", nil),
    }
    if not raw.libc then
        local tgt = M.target()
        if tgt then
            local low = tgt:lower()
            for flavor, _ in pairs(abiMod.rules().libc_runtimes or {}) do
                if low:find(tostring(flavor):lower(), 1, true) then
                    raw.libc = flavor
                    break
                end
            end
        end
    end
    local prof = abiMod.normalize(raw, hf)
    if not hostFacts then
        M.cache.abi_profile = prof
    end
    return prof
end

function M.active()
    return M.current or M.configure({})
end

function M.reset()
    M.current = nil
    M.cache = {}
    M.described = false
    registryCache = {}
    driverModuleCache = {}
end

function M.target()
    return M.option("target", { "GCPKG_TARGET", "GCPKG_TRIPLE" }, "triple")
end

function M.sysroot()
    return M.option("sysroot", { "GCPKG_SYSROOT" })
end

function M.is_cross()
    local t = M.target()
    return t ~= nil and t ~= M.host_triple()
end

function M.target_arch()
    if M.is_cross() then return M.parse_target(M.target()).arch end
    return gcpkg.sys.arch()
end

function M.target_os()
    if M.is_cross() then return M.parse_target(M.target()).system end
    return M.normalize_platform()
end

function M.target_triplet()
    return M.target() or M.host_triple()
end

function M.cross_prefix()
    local explicit = M.option("cross_prefix", { "GCPKG_CROSS_PREFIX" })
    if explicit then return explicit end
    if M.is_cross() then return M.target() .. "-" end
    return nil
end

--------------------------------------------------------------------------------
-- Generic Compiler / Linker / Bintool Resolution (100% Driver-Plugin Dispatched)

local function is_wrapper(value)
    value = tostring(value or "")
    if value == "" or value == "cc" or value == "c++" then return true end
    if value:find("gcpkg-intercept", 1, true) then return true end
    local base = basename(value):lower():gsub("%.exe$", "")
    return base == "cc" or base == "c++"
end

local function is_rejected_implicit(value)
    local drv = M.default_driver()
    local list = (drv and type(drv.reject_implicit) == "table") and drv.reject_implicit or {}
    local base = basename(value):lower():gsub("%.exe$", "")
    for _, rejected in ipairs(list) do
        if base == rejected or base == rejected:gsub("%.exe$", "") then
            return true
        end
    end
    return false
end

local function configured_compiler(kind)
    local c = M.active()
    local list = {}
    push(list, c.cli[kind])
    if c.triplet_cli and c.triplet then push(list, c.triplet[kind]) end
    push(list, c.project[kind])
    if not c.triplet_cli and c.triplet then push(list, c.triplet[kind]) end
    push(list, c.user[kind])
    push(list, getenv(kind == "cxx" and "GCPKG_CXX" or "GCPKG_CC"))
    local envValue = getenv(kind == "cxx" and "CXX" or "CC")
    if envValue ~= "" and not is_wrapper(envValue) and not is_rejected_implicit(envValue) then
        push(list, envValue)
    end
    local value = firstIn(list)
    if value and is_wrapper(value) then return nil end
    return value
end

local function resolve_compiler(kind)
    local explicit = configured_compiler(kind)
    if explicit then
        local drv = M.driver_for_binary(explicit)
        if drv and type(drv.adapt_cross_compiler) == "function" then
            return drv.adapt_cross_compiler(kind, explicit, "configured", M)
        end
        return explicit, "configured"
    end

    local drivers = M.drivers()
    local hints = {}
    -- Pass 1: default / non-opt-in drivers in priority order.
    for _, item in ipairs(drivers) do
        local e, mod = item.entry, item.mod
        if not e.opt_in_env and type(mod.resolve_compiler) == "function" then
            local bin, src = mod.resolve_compiler(kind, M, { fallback = false })
            if bin and bin ~= "" then return bin, src or e.name end
            if type(mod.missing_compiler_hint) == "function" then
                hints[#hints + 1] = mod.missing_compiler_hint(kind)
            end
        end
    end
    -- Pass 2: opt-in fallback drivers in priority order.
    for _, item in ipairs(drivers) do
        local e, mod = item.entry, item.mod
        if e.opt_in_env and type(mod.resolve_compiler) == "function" then
            local bin, src = mod.resolve_compiler(kind, M, { fallback = true })
            if bin and bin ~= "" then return bin, src or e.name end
        end
    end
    if #hints > 0 then
        error(table.concat(hints, "\n"))
    end
    error("gcpkg: no compiler driver resolved '" .. tostring(kind) ..
          "' (configure --cc/--cxx or register a driver plugin in toolchains/drivers.yaml)")
end

function M.compiler(kind)
    kind = (kind == "cxx") and "cxx" or "cc"
    M.cache = M.cache or {}
    if M.cache[kind] then return M.cache[kind] end
    local value, source = resolve_compiler(kind)
    M.cache[kind] = value
    M.cache[kind .. "_source"] = source
    return value
end

function M.compiler_source(kind)
    kind = (kind == "cxx") and "cxx" or "cc"
    local ok = pcall(M.compiler, kind)
    if not ok then return "unresolved" end
    return M.cache[kind .. "_source"] or "configured"
end

function M.compiler_for_files(kind)
    kind = (kind == "cxx") and "cxx" or "cc"
    local ok, value = pcall(M.compiler, kind)
    if ok and value and value ~= "" then return value end
    local drv = M.default_driver()
    if drv and type(drv.default_binary) == "function" then
        return drv.default_binary(kind)
    end
    return kind == "cxx" and "c++" or "cc"
end

function M.family(value)
    local drv, entry = M.driver_for_binary(value)
    if entry then return entry.name end
    if drv and drv.name then return drv.name end
    return "unknown"
end

function M.active_driver(overrideFamily)
    if overrideFamily and overrideFamily ~= "" then
        local drv, entry = M.driver(overrideFamily)
        if drv then return drv, entry end
    end
    local prof = M.abi_profile()
    if prof and prof.backend and prof.backend ~= "" then
        local okCc, cc = pcall(M.compiler, "cc")
        if okCc and cc and cc ~= "" then
            local binDrv, binEntry = M.driver_for_binary(cc)
            if binDrv then return binDrv, binEntry end
        end
        local bDrv, bEntry = M.driver(prof.backend)
        if bDrv then return bDrv, bEntry end
    end
    local okCc, cc = pcall(M.compiler, "cc")
    if okCc and cc and cc ~= "" then
        local binDrv, binEntry = M.driver_for_binary(cc)
        if binDrv then return binDrv, binEntry end
    end
    return M.default_driver()
end

function M.active_compiler_family()
    local _, entry = M.active_driver()
    if entry and entry.name then return entry.name end
    local defDrv, defEntry = M.default_driver()
    return (defEntry and defEntry.name) or (defDrv and defDrv.name) or "unknown"
end

--- Resolve a compiler from a specific named driver plugin (e.g. for ports with
--- `compiler_policy: "<driver>-only"`).
function M.find_driver_compiler(driverName, kind)
    kind = (kind == "cxx") and "cxx" or "cc"
    local drv = M.driver(driverName)
    if not drv or type(drv.resolve_compiler) ~= "function" then
        error("gcpkg: toolchain driver plugin '" .. tostring(driverName) .. "' is not registered", 0)
    end
    local bin = drv.resolve_compiler(kind, M, { fallback = false })
    if not bin or bin == "" then
        error("gcpkg: compiler driver '" .. tostring(driverName) .. "' could not locate '" .. kind .. "' in store or PATH", 0)
    end
    return bin
end

--- Generic port compiler resolution hook for `port.lua`: handles per-port
--- `compiler_policy` (`"<driver>-only"`) and backend shims (e.g. hermetic libc
--- drivers) purely via registered driver plugins.
function M.resolve_port_compilers(compilerPolicy, abiSurface, st, fallbackCc, fallbackCxx)
    local ccReal = fallbackCc
    local cxxReal = fallbackCxx
    local forcedFamily = type(compilerPolicy) == "string" and compilerPolicy:match("^([%w_%-]+)%-only$") or nil
    if forcedFamily and abiSurface ~= "header" then
        ccReal = M.find_driver_compiler(forcedFamily, "cc")
        cxxReal = M.find_driver_compiler(forcedFamily, "cxx")
        return ccReal, cxxReal, forcedFamily
    end
    local prof = M.abi_profile()
    local backendDrv = prof and prof.backend and M.driver(prof.backend) or nil
    if backendDrv and type(backendDrv.prepare_shim) == "function" then
        local shim = backendDrv.prepare_shim(M, st, abiSurface)
        if type(shim) == "table" and shim.cc and shim.cxx then
            return shim.cc, shim.cxx, M.active_compiler_family()
        end
    end
    return ccReal, cxxReal, M.active_compiler_family()
end

local function explicit_linker()
    return M.option("ld", { "GCPKG_LD", "GCPKG_LINKER" }, "linker")
end

local function resolve_linker()
    local explicit = explicit_linker()
    if explicit then return explicit, "configured" end
    local okCc, ccPath = pcall(M.compiler, "cc")
    ccPath = okCc and ccPath or nil
    local drv = M.active_driver()
    if drv and type(drv.resolve_linker) == "function" then
        local ld, src = drv.resolve_linker(M, ccPath)
        if ld and ld ~= "" then return ld, src or drv.name end
    end
    return "ld", "fallback:ld"
end

function M.linker()
    M.cache = M.cache or {}
    if M.cache.ld then return M.cache.ld end
    local value, source = resolve_linker()
    M.cache.ld = value
    M.cache.ld_source = source
    return value
end

function M.linker_source()
    local ok = pcall(M.linker)
    if not ok then return "unresolved" end
    return M.cache.ld_source or "configured"
end

function M.bintool(name)
    if M.is_cross() then
        local prefix = M.cross_prefix()
        if prefix and prefix ~= "" and path_has_program(prefix .. name) then
            return prefix .. name
        end
    end
    local okCc, ccPath = pcall(M.compiler, "cc")
    ccPath = okCc and ccPath or nil
    local drv = M.active_driver()
    if drv and type(drv.bintool) == "function" then
        local tool = drv.bintool(name, ccPath, M)
        if tool and tool ~= "" then return tool end
    end
    return name
end

function M.linker_flags(overrideFamily)
    local ld = M.linker()
    local src = M.linker_source()
    if not ld or ld == "" then return {} end
    local okCc, ccPath = pcall(M.compiler, "cc")
    ccPath = okCc and ccPath or nil
    local drv = M.active_driver(overrideFamily)
    if drv and type(drv.linker_flags) == "function" then
        return drv.linker_flags(ld, src, ccPath, M) or {}
    end
    return {}
end

function M.flags(overrideFamily)
    local drv = M.active_driver(overrideFamily)
    local prof = M.abi_profile()
    if drv and type(drv.compile_flags) == "function" then
        return drv.compile_flags(M, prof) or {}
    end
    local out = {}
    if M.is_cross() then
        local sysroot = M.sysroot()
        if sysroot then out[#out + 1] = "--sysroot=" .. sysroot end
    end
    return out
end

function M.cxx_abi_flags(overrideFamily)
    local drv = M.active_driver(overrideFamily)
    local prof = M.abi_profile()
    if drv and type(drv.cxx_abi_flags) == "function" then
        return drv.cxx_abi_flags(M, prof) or {}
    end
    return {}
end

function M.abi_link_flags(overrideFamily)
    local drv = M.active_driver(overrideFamily)
    local prof = M.abi_profile()
    if drv and type(drv.abi_link_flags) == "function" then
        return drv.abi_link_flags(M, prof) or {}
    end
    return {}
end

local function append_flags(base, key, flags)
    local prev = (type(base) == "table" and base[key]) or getenv(key) or ""
    local out = tostring(prev)
    for _, flag in ipairs(flags) do
        if not out:find(flag, 1, true) then
            out = trim(out .. (out ~= "" and " " or "") .. flag)
        end
    end
    return out
end

function M.env(base, opts)
    base = base or {}
    opts = opts or {}
    local fam = opts.compiler_family
    local drv = M.active_driver(fam)
    local e = {}
    local chainload = getenv("GCPKG_CHAINLOAD_TOOLCHAIN_FILE")
    if chainload ~= "" then e.GCPKG_CHAINLOAD_TOOLCHAIN_FILE = chainload end

    local flags = M.flags(fam)
    local cxxAbiFlags = M.cxx_abi_flags(fam)
    local abiLdFlags = M.abi_link_flags(fam)
    local ldFlags = M.linker_flags(fam)
    if #flags > 0 then
        local text = table.concat(flags, " ")
        e.CFLAGS = append_flags(base, "CFLAGS", flags)
        e.CXXFLAGS = append_flags(base, "CXXFLAGS", flags)
        e.LDFLAGS = append_flags(base, "LDFLAGS", flags)
        e.GCPKG_COMPILER_FLAGS = text
    end
    if #cxxAbiFlags > 0 then
        e.CXXFLAGS = append_flags({ CXXFLAGS = e.CXXFLAGS or (type(base) == "table" and base.CXXFLAGS) or getenv("CXXFLAGS") }, "CXXFLAGS", cxxAbiFlags)
    end
    if #abiLdFlags > 0 then
        e.LDFLAGS = append_flags({ LDFLAGS = e.LDFLAGS or (type(base) == "table" and base.LDFLAGS) or getenv("LDFLAGS") }, "LDFLAGS", abiLdFlags)
    end
    if #ldFlags > 0 then
        local curLd = e.LDFLAGS or (type(base) == "table" and base.LDFLAGS) or getenv("LDFLAGS") or ""
        local alreadyHasLd = false
        for _, f in ipairs(ldFlags) do
            if curLd:find(f, 1, true) then alreadyHasLd = true; break end
        end
        if not alreadyHasLd then
            e.LDFLAGS = append_flags({ LDFLAGS = curLd }, "LDFLAGS", ldFlags)
        end
    end
    local okLd, resolvedLd = pcall(M.linker)
    if okLd and resolvedLd and resolvedLd ~= "" then
        e.GCPKG_LINKER = resolvedLd
    end
    -- Let active driver & backend driver contribute any driver-specific env vars.
    local prof = M.abi_profile()
    local seenDrv = {}
    for _, d in ipairs({ drv, prof and prof.backend and M.driver(prof.backend) or nil }) do
        if d and not seenDrv[d] then
            seenDrv[d] = true
            if type(d.extra_env) == "function" then
                for k, v in pairs(d.extra_env(M) or {}) do e[k] = v end
            end
        end
    end
    if M.is_cross() then
        local target = M.target()
        e.GCPKG_TARGET_TRIPLE = target
        e.GCPKG_TARGET_TRIPLET = target
        local prefix = M.cross_prefix()
        if prefix then e.GCPKG_CROSS_PREFIX = prefix end
        local okBR, buildRules = pcall(require, "gcpkg.build_rules")
        if okBR and buildRules then
            for _, entry in ipairs(buildRules.ordered_plugins()) do
                local okP, mod = pcall(buildRules.load, entry.name, { direct = true })
                if okP and type(mod) == "table" and type(mod.toolchain_env) == "function" then
                    pcall(mod.toolchain_env, e)
                end
            end
        end
        local sysroot = M.sysroot()
        if sysroot then
            e.GCPKG_SYSROOT = sysroot
        end
        local okCh, channels = pcall(require, "gcpkg.channels")
        if okCh and channels and channels.ordered_plugins then
            for _, entry in ipairs(channels.ordered_plugins()) do
                local okP, mod = pcall(channels.load, entry.name, { direct = true })
                if okP and type(mod) == "table" and type(mod.toolchain_env) == "function" then
                    pcall(mod.toolchain_env, e, M, base)
                end
            end
        end
    end
    return e
end

function M.state_dir()
    return state_dir()
end

function M.safe_stem(triple)
    return (tostring(triple):gsub("[^%w%.%-]", "_"))
end

function M.path_has_program(name)
    return path_has_program(name)
end

function M.validate()
    local sysroot = M.sysroot()
    if sysroot and not fs.isdir(sysroot) then
        error("cross sysroot does not exist: " .. sysroot)
    end
    return true
end

function M.fingerprint(surface)
    local ok, cc = pcall(M.compiler, "cc")
    local ok2, cxx = pcall(M.compiler, "cxx")
    local parts = {
        "platform=" .. M.normalize_platform(),
        "driver=" .. M.active_compiler_family(),
        "cc=" .. (ok and cc or "unresolved"),
        "cxx=" .. (ok2 and cxx or "unresolved"),
        "target=" .. (M.target() or "native"),
        "sysroot=" .. (M.sysroot() or ""),
        "prefix=" .. (M.cross_prefix() or ""),
        "flags=" .. table.concat(M.flags(), " "),
    }
    local drv = M.active_driver()
    if drv and type(drv.fingerprint_parts) == "function" then
        for _, p in ipairs(drv.fingerprint_parts(M) or {}) do
            parts[#parts + 1] = p
        end
    end
    local expLd = explicit_linker()
    if expLd then parts[#parts + 1] = "ld=" .. expLd end
    local abiMod = require("gcpkg.abi")
    local prof = M.abi_profile()
    local surf = surface or "cxx"
    if abiMod.short_tag(prof, surf) ~= nil then
        parts[#parts + 1] = "abi=" .. abiMod.fingerprint(prof, surf)
    end
    return table.concat(parts, "|")
end

function M.describe()
    local log = require("gcpkg.log")
    local function safe(kind)
        local ok, value = pcall(M.compiler, kind)
        return ok and value or "(unresolved; configure --cc/--cxx or driver plugin)"
    end
    local function safeSource(kind)
        local ok, value = pcall(M.compiler_source, kind)
        return ok and value or "unresolved"
    end
    local okLd, ldVal = pcall(M.linker)
    local drv, drvEntry = M.active_driver()
    log.step("toolchain:")
    log.info("  driver              : " .. ((drvEntry and drvEntry.name) or "unknown"))
    log.info("  cc                  : " .. safe("cc") .. " [" .. safeSource("cc") .. "]")
    log.info("  cxx                 : " .. safe("cxx") .. " [" .. safeSource("cxx") .. "]")
    log.info("  ld                  : " .. (okLd and ldVal or "ld") .. " [" .. M.linker_source() .. "]")
    log.info("  platform            : " .. M.normalize_platform())
    log.info("  host triple         : " .. M.host_triple())
    log.info("  target              : " .. (M.target() or "native"))
    log.info("  sysroot             : " .. (M.sysroot() or "(none)"))
    log.info("  cross               : " .. (M.is_cross() and "yes" or "no"))
    log.info("  cross prefix        : " .. (M.cross_prefix() or "(none)"))
    log.info("  compiler flags      : " .. (#M.flags() > 0 and table.concat(M.flags(), " ") or "(none)"))
    local prof = M.abi_profile()
    log.info("  abi profile         : libc=" .. tostring(prof.libc)
             .. (prof.libc_version and ("@" .. prof.libc_version) or "")
             .. ", cxx_stdlib=" .. tostring(prof.cxx_stdlib)
             .. ", cxx11_abi=" .. tostring(prof.cxx11_abi)
             .. ", isa=" .. tostring(prof.isa)
             .. ", backend=" .. tostring(prof.backend))
    if drv and type(drv.describe_lines) == "function" then
        for _, line in ipairs(drv.describe_lines(M) or {}) do
            log.info(line)
        end
    end
    if M.is_cross() then
        local okBr, br = pcall(require, "gcpkg.build_rules")
        if okBr and br and br.ordered_plugins and br.load then
            for _, p in ipairs(br.ordered_plugins() or {}) do
                local okMod, mod = pcall(br.load, p.name, { direct = true })
                if okMod and type(mod) == "table" and type(mod.cross_describe) == "function" then
                    local okD, desc = pcall(mod.cross_describe, M)
                    if okD and type(desc) == "string" and desc ~= "" then
                        log.info(string.format("  %-19s : %s", p.name .. " cross", desc))
                    end
                end
            end
        end
    end
    M.described = true
end

function M.describe_once()
    if M.described then return end
    M.validate()
    M.compiler("cc")
    M.compiler("cxx")
    M.describe()
end

if type(gcpkg) == "table" and type(gcpkg.sys) == "table" then
    gcpkg.sys.compiler = function(kind)
        return M.compiler(kind == "cxx" and "cxx" or "cc")
    end
end

-- Dynamic forwarding to:
--   1. Build-system plugin helpers (`<sys>_<fn>` -> `systems/<sys>/rules.lua:toolchain_<fn>`)
--   2. Toolchain driver plugin helpers (`<drv>_<fn>` -> `toolchains/<drv>/driver.lua:<drv>_<fn>` or `<fn>`)
return setmetatable(M, {
    __index = function(_, key)
        if type(key) ~= "string" then return nil end
        local prefix, fn = key:match("^([a-z0-9]+)_(.+)$")
        if not prefix or not fn then return nil end
        local okBR, buildRules = pcall(require, "gcpkg.build_rules")
        if okBR and buildRules and buildRules.spec_for(prefix) then
            local okP, mod = pcall(buildRules.load, prefix, { direct = true })
            if okP and type(mod) == "table" and type(mod["toolchain_" .. fn]) == "function" then
                return mod["toolchain_" .. fn]
            end
        end
        local drv = M.driver(prefix)
        if drv then
            local direct = drv[key] or drv[fn]
            if type(direct) == "function" then
                return function(...)
                    return direct(M, ...)
                end
            end
        end
        return nil
    end,
})
