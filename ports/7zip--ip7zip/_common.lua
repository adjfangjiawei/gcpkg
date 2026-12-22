-- Pure behavior-only atomic build factory (ZERO static values in Lua!).
-- Delegates atomic & channel pipelines to `plugins/recipe/atomic.lua`.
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

function M.headers()
    return {
        resolve_inputs = function(ctx)
            local m = load_macros(ctx)
            local src = m.source or {}
            local digests = atomic_of(ctx, m).patch_digests(ctx, (m.headers or {}).files, ((m.headers or {}).internal or {}).files,
                ((m.headers or {}).internal or {}).templates)
            return { version = ctx.version or m.version, url = src.url, sha256 = src.sha256, digests = digests }
        end,
        build = function(ctx)
            local m = load_macros(ctx)
            local a = atomic_of(ctx, m)
            a.check_version_range(ctx.name, tostring(ctx.version or m.version), m.version_min, m.version_max)
            return a.build_headers(ctx, m)
        end,
        formal_install = function(ctx)
            local m = load_macros(ctx)
            return atomic_of(ctx, m).formal_headers(ctx, m)
        end,
    }
end

function M.atom()
    return {
        resolve_inputs = function(ctx)
            local m, atomName, spec = resolve_atom_spec(ctx)
            local src = m.source or {}
            local digests = atomic_of(ctx, m).patch_digests(ctx, spec.sources)
            return { version = ctx.version or m.version, url = src.url, sha256 = src.sha256, atom = atomName, sources = spec.sources, digests = digests }
        end,
        build = function(ctx)
            local m, atomName, spec = resolve_atom_spec(ctx)
            return atomic_of(ctx, m).build_atom(ctx, m, atomName, spec)
        end,
        formal_install = function(ctx)
            local m, atomName, spec = resolve_atom_spec(ctx)
            return atomic_of(ctx, m).formal_atom(ctx, m, atomName, spec)
        end,
    }
end

function M.assembled(cfgKey)
    return {
        resolve_inputs = function(ctx)
            local m = load_macros(ctx)
            return { mode = ctx.mode or "source", version = ctx.version or m.version }
        end,
        build = function(ctx)
            local m = load_macros(ctx)
            local a = atomic_of(ctx, m)
            if ctx.mode and ctx.mode ~= "source" then return a.dispatch_channel_build(ctx, m) end
            return a.build_assembled_lib(ctx, m, cfgKey)
        end,
        formal_install = function(ctx)
            local m = load_macros(ctx)
            local a = atomic_of(ctx, m)
            if ctx.mode and ctx.mode ~= "source" then
                return a.dispatch_channel_formal(ctx, m, (m[cfgKey] or {}).lib_name, nil)
            end
            return a.formal_assembled_lib(ctx, m, cfgKey)
        end,
    }
end

function M.cli(cfgKey)
    local k = cfgKey or "cli"
    return {
        resolve_inputs = function(ctx)
            local m = load_macros(ctx)
            local src = m.source or {}
            local digests = (ctx.mode or "source") == "source" and atomic_of(ctx, m).patch_digests(ctx, (m[k] or {}).sources) or {}
            return { mode = ctx.mode or "source", version = ctx.version or m.version, url = src.url, sha256 = src.sha256, digests = digests }
        end,
        build = function(ctx)
            local m = load_macros(ctx)
            local a = atomic_of(ctx, m)
            if ctx.mode and ctx.mode ~= "source" then return a.dispatch_channel_build(ctx, m) end
            return a.build_cli(ctx, m, k)
        end,
        formal_install = function(ctx)
            local m = load_macros(ctx)
            local a = atomic_of(ctx, m)
            if ctx.mode and ctx.mode ~= "source" then
                local c = m[k] or {}
                local bl = { c.exe_name }
                for _, al in ipairs(c.aliases or {}) do bl[#bl + 1] = al end
                return a.dispatch_channel_formal(ctx, m, nil, bl)
            end
            return a.formal_cli(ctx, m, k)
        end,
    }
end

function M.meta()
    return {
        resolve_inputs = function(ctx)
            local m = load_macros(ctx)
            return { mode = ctx.mode or "source", version = ctx.version or m.version }
        end,
        build = function(ctx)
            local m = load_macros(ctx)
            return atomic_of(ctx, m).build_meta(ctx, m)
        end,
        formal_install = function(ctx)
            local m = load_macros(ctx)
            return atomic_of(ctx, m).formal_meta(ctx, m)
        end,
    }
end

return M
