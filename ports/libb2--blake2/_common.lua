-- Pure behavior-only atomic build factory for ports/libb2--blake2/* (ZERO static values in Lua!)
-- Delegates atomic build/formal pipelines to `plugins/recipe/atomic.lua`.
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local M = {}

local function load_macros(ctx)
    local pdir = ctx.port_dir or "."
    local fdir = (ctx.fs and ctx.fs.isfile(util.join(pdir, "platform_macros.yaml"))) and pdir
        or ((ctx.family_dir and ctx.fs and ctx.fs.isfile(util.join(ctx.family_dir, "platform_macros.yaml"))) and ctx.family_dir)
        or util.dirname(pdir)
    local full = util.join(fdir, "platform_macros.yaml")
    local txt = ctx.fs and ctx.fs.read(full) or nil
    if not txt then error("E_PORT_MISSING_DATA_YAML: failed to read " .. tostring(full)) end
    return yaml.parse(txt) or {}
end

local function atomic_of(ctx, macros)
    return ctx.use((macros.deps or {}).recipe).atomic
end

local function resolve_atom_spec(ctx)
    local macros = load_macros(ctx)
    local leaf = tostring(ctx.port_id or ctx.name or ""):match("([^/]+)$")
    local spec = leaf and macros.atoms and macros.atoms[leaf] or nil
    if type(spec) ~= "table" then
        error("E_PORT_MISSING_DATA_YAML: atom '" .. tostring(leaf) .. "' missing from platform_macros.yaml")
    end
    return macros, leaf, spec
end

local function dispatch_channel_build(ctx)
    if ctx.mode_def and type(ctx.mode_def.channel) == "table" and ctx.mode_def.channel.provider then
        local ch = ctx.use(ctx.mode_def.channel.provider)
        local installFn = ch.install or ch.install_pkg
        return installFn(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
    end
    error("E_CHANNEL_UNCONFIGURED: mode '" .. tostring(ctx.mode) .. "' has no declared channel.provider")
end

local function dispatch_channel_formal(ctx, macros, libName)
    local mode = ctx.mode or "source"
    local chProv = ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider
    if chProv then ctx.use(chProv) end
    if ctx.faults and ctx.faults.host_pkg_drifted then
        error("E_SYSTEM_PACKAGE_DRIFT: virtual host " .. tostring(macros.family) .. " drifted/missing")
    end
    if ctx.mode_def and ctx.mode_def.mutates_host and ctx.target_facts and ctx.target_facts.allow_host_install == false then
        error("E_HOST_MUTATION_FORBIDDEN: installing " .. tostring(macros.family) .. " via " .. mode .. " requires --allow-host-install")
    end
    ctx.intent.record("channel.install", mode .. ":" .. tostring(libName), { mode = mode }, "ok")
    return { scope = "system", portable = false, actual_version = ctx.version or macros.version, libs = { libName } }
end

function M.headers()
    return {
        resolve_inputs = function(ctx)
            local macros = load_macros(ctx)
            local src = macros.source or {}
            return { version = ctx.version or macros.version, url = src.url, sha256 = src.sha256 }
        end,
        build = function(ctx)
            local macros = load_macros(ctx)
            local atomic = atomic_of(ctx, macros)
            atomic.check_version_range(ctx.name, tostring(ctx.version or macros.version), macros.version_min, macros.version_max)
            return atomic.build_headers(ctx, macros)
        end,
        formal_install = function(ctx)
            local macros = load_macros(ctx)
            return atomic_of(ctx, macros).formal_headers(ctx, macros)
        end,
    }
end

function M.atom()
    return {
        resolve_inputs = function(ctx)
            local macros, atomName, spec = resolve_atom_spec(ctx)
            local src = macros.source or {}
            return { version = ctx.version or macros.version, url = src.url, sha256 = src.sha256, atom = atomName, sources = spec.sources }
        end,
        build = function(ctx)
            local macros, atomName, spec = resolve_atom_spec(ctx)
            return atomic_of(ctx, macros).build_atom(ctx, macros, atomName, spec)
        end,
        formal_install = function(ctx)
            local macros, atomName, spec = resolve_atom_spec(ctx)
            return atomic_of(ctx, macros).formal_atom(ctx, macros, atomName, spec)
        end,
    }
end

function M.libb2()
    return {
        resolve_inputs = function(ctx)
            local macros = load_macros(ctx)
            return { mode = ctx.mode or "source", version = ctx.version or macros.version }
        end,
        build = function(ctx)
            local macros = load_macros(ctx)
            if ctx.mode and ctx.mode ~= "source" then return dispatch_channel_build(ctx) end
            return atomic_of(ctx, macros).build_assembled_lib(ctx, macros, "libb2")
        end,
        formal_install = function(ctx)
            local macros = load_macros(ctx)
            if ctx.mode and ctx.mode ~= "source" then
                return dispatch_channel_formal(ctx, macros, (macros.libb2 or {}).lib_name)
            end
            return atomic_of(ctx, macros).formal_assembled_lib(ctx, macros, "libb2")
        end,
    }
end

function M.meta()
    return {
        resolve_inputs = function(ctx)
            local macros = load_macros(ctx)
            return { mode = ctx.mode or "source", version = ctx.version or macros.version }
        end,
        build = function(ctx)
            local macros = load_macros(ctx)
            return atomic_of(ctx, macros).build_meta(ctx, macros)
        end,
        formal_install = function(ctx)
            local macros = load_macros(ctx)
            return atomic_of(ctx, macros).formal_meta(ctx, macros)
        end,
    }
end

return M
