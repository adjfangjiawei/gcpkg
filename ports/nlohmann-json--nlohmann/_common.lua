-- Pure behavior-only atomic build factory for ports/nlohmann-json--nlohmann/* (ZERO static values in Lua!)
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

-- Stage family-local generated headers (gen/ variants + *_inl.hpp extractions).
local function install_generated(ctx, macros)
    local atomic = ctx.use((macros.deps or {}).recipe).atomic
    local fam = atomic.family_dir_for(ctx)
    local hdr = macros.headers or {}
    for _, g in ipairs(hdr.gen_files or {}) do
        local dst = util.join(ctx.prefix, "include", g.dst)
        if ctx.fs.mkdirs then ctx.fs.mkdirs(util.dirname(dst)) end
        ctx.fs.copy(util.join(fam, g.src), dst)
    end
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
            local r = atomic.build_headers(ctx, macros)
            install_generated(ctx, macros)
            return r
        end,
        formal_install = function(ctx)
            local macros = macros_for_headers(ctx, load_macros(ctx))
            local r = ctx.use((macros.deps or {}).recipe).atomic.formal_headers(ctx, macros)
            install_generated(ctx, macros)
            return r
        end,
    }
end

return M
