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

-- One generic pipeline triple; resolve output shapes stay exactly per kind.
local function pipeline(kind, cfgKey)
    local k = cfgKey or "cli"
    return {
        resolve_inputs = function(ctx)
            local m, a, out
            if kind == "atom" then
                local atomName, spec
                m, atomName, spec = resolve_atom_spec(ctx)
                a = atomic_of(ctx, m)
                local src = m.source or {}
                out = { version = ctx.version or m.version, url = src.url, sha256 = src.sha256, atom = atomName, sources = spec.sources, digests = a.patch_digests(ctx, spec.sources) }
            elseif kind == "headers" then
                m = load_macros(ctx); a = atomic_of(ctx, m)
                local src = m.source or {}
                out = { version = ctx.version or m.version, url = src.url, sha256 = src.sha256, digests = a.patch_digests(ctx, (m.headers or {}).files, ((m.headers or {}).internal or {}).files, ((m.headers or {}).internal or {}).templates) }
            elseif kind == "cli" then
                m = load_macros(ctx); a = atomic_of(ctx, m)
                local src = m.source or {}
                out = { mode = ctx.mode or "source", version = ctx.version or m.version, url = src.url, sha256 = src.sha256, digests = (ctx.mode or "source") == "source" and a.patch_digests(ctx, (m[k] or {}).sources) or {} }
            else
                m = load_macros(ctx)
                out = { mode = ctx.mode or "source", version = ctx.version or m.version }
            end
            return out
        end,
        build = function(ctx)
            local m, a, atomName, spec
            if kind == "atom" then
                m, atomName, spec = resolve_atom_spec(ctx)
                return atomic_of(ctx, m).build_atom(ctx, m, atomName, spec)
            end
            m = load_macros(ctx); a = atomic_of(ctx, m)
            if (kind == "assembled" or kind == "cli") and ctx.mode and ctx.mode ~= "source" then
                return a.dispatch_channel_build(ctx, m)
            end
            if kind == "headers" then
                a.check_version_range(ctx.name, tostring(ctx.version or m.version), m.version_min, m.version_max)
                return a.build_headers(ctx, m)
            elseif kind == "assembled" then return a.build_assembled_lib(ctx, m, cfgKey)
            elseif kind == "cli" then return a.build_cli(ctx, m, k)
            else return a.build_meta(ctx, m) end
        end,
        formal_install = function(ctx)
            local m, a, atomName, spec
            if kind == "atom" then
                m, atomName, spec = resolve_atom_spec(ctx)
                return atomic_of(ctx, m).formal_atom(ctx, m, atomName, spec)
            end
            m = load_macros(ctx); a = atomic_of(ctx, m)
            if (kind == "assembled" or kind == "cli") and ctx.mode and ctx.mode ~= "source" then
                if kind == "assembled" then
                    return a.dispatch_channel_formal(ctx, m, (m[cfgKey] or {}).lib_name, nil)
                end
                local c = m[k] or {}
                local bl = { c.exe_name }
                for _, al in ipairs(c.aliases or {}) do bl[#bl + 1] = al end
                return a.dispatch_channel_formal(ctx, m, nil, bl)
            end
            if kind == "headers" then return a.formal_headers(ctx, m)
            elseif kind == "assembled" then return a.formal_assembled_lib(ctx, m, cfgKey)
            elseif kind == "cli" then return a.formal_cli(ctx, m, k)
            else return a.formal_meta(ctx, m) end
        end,
    }
end

function M.headers() return pipeline("headers") end
function M.atom() return pipeline("atom") end
function M.assembled(cfgKey) return pipeline("assembled", cfgKey) end
function M.cli(cfgKey) return pipeline("cli", cfgKey) end
function M.meta() return pipeline("meta") end

return M
