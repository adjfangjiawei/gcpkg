-- Pure behavior-only atomic build factory for ports/cli11--cliutils/* (ZERO static values in Lua!)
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

-- Per-atom header install plan: the atom's own `headers:` facts from platform_macros.yaml,
-- falling back to the family-level `headers:` plan for the umbrella port.
local function macros_for_headers(ctx, macros)
    local leaf = tostring(ctx.port_id or ctx.name or ""):match("([^/]+)$")
    local spec = leaf and macros.atoms and macros.atoms[leaf] or nil
    if type(spec) == "table" and type(spec.headers) == "table" then
        local merged = {}
        for k, v in pairs(macros) do merged[k] = v end
        merged.headers = spec.headers
        return merged
    end
    return macros
end

function M.headers()
    return {
        resolve_inputs = function(ctx)
            local macros = macros_for_headers(ctx, load_macros(ctx))
            local src = macros.source or {}
            return { version = ctx.version or macros.version, url = src.url, sha256 = src.sha256 }
        end,
        build = function(ctx)
            local macros = macros_for_headers(ctx, load_macros(ctx))
            local atomic = ctx.use((macros.deps or {}).recipe).atomic
            atomic.check_version_range(ctx.name, tostring(ctx.version or macros.version), macros.version_min, macros.version_max)
            return atomic.build_headers(ctx, macros)
        end,
        formal_install = function(ctx)
            local macros = macros_for_headers(ctx, load_macros(ctx))
            return ctx.use((macros.deps or {}).recipe).atomic.formal_headers(ctx, macros)
        end,
    }
end

return M
