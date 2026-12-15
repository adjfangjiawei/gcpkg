-- Pure behavior-only header-only port recipe (ZERO static values in Lua!)
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local function load_macros(ctx)
    local full = util.join(ctx.port_dir or ".", "platform_macros.yaml")
    local txt = ctx.fs and ctx.fs.read(full) or nil
    if not txt then error("E_PORT_MISSING_DATA_YAML: failed to read " .. tostring(full)) end
    return yaml.parse(txt) or {}
end

return {
    resolve_inputs = function(ctx)
        local macros = load_macros(ctx)
        local src = macros.source or {}
        return { version = ctx.version or macros.version, url = src.url, sha256 = src.sha256 }
    end,
    build = function(ctx)
        local macros = load_macros(ctx)
        local atomic = ctx.use((macros.deps or {}).recipe).atomic
        atomic.check_version_range(ctx.name, tostring(ctx.version or macros.version), macros.version_min, macros.version_max)
        return atomic.build_headers(ctx, macros)
    end,
    formal_install = function(ctx)
        local macros = load_macros(ctx)
        return ctx.use((macros.deps or {}).recipe).atomic.formal_headers(ctx, macros)
    end,
}
