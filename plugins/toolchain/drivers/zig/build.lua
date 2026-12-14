-- Pure logic build & deep formal verification for Zig compiler driver plugin (zero static values in Lua).
local util = require("gcpkg.util")

local function declared_files(ctx)
    local raw = (ctx.doc and ctx.doc.raw) or ctx.meta or {}
    local p = type(raw.plugin) == "table" and raw.plugin or {}
    if type(p.files) == "table" and #p.files > 0 then return p.files end
    return { p.entry }
end

local function load_facts(ctx)
    if type(ctx.read_yaml) == "function" then
        for _, f in ipairs(declared_files(ctx)) do
            if type(f) == "string" and f:match("%.yaml$") then return ctx.read_yaml(f) or {} end
        end
    end
    return {}
end

return {
    resolve_inputs = function(ctx)
        return { port = ctx.port_id, version = ctx.version, files = declared_files(ctx) }
    end,
    build = function(ctx)
        ctx.install_plugin_files(declared_files(ctx))
    end,
    formal_install = function(ctx)
        local facts = load_facts(ctx)
        local backingId = facts.backing_port
        local binName = facts.binary_name
        local dep = backingId and ctx.dep(backingId) or nil
        if not dep then
            error("E_UNDECLARED_PLUGIN_DEPENDENCY: " .. tostring(ctx.port_id) .. " requires installed " .. tostring(backingId))
        end
        local zBin = (type(dep.bin_map) == "table" and binName and dep.bin_map[binName])
            or (dep.prefix and binName and util.join(dep.prefix, "bin", binName))
        if not zBin then
            error("E_HOST_TOOL_FORBIDDEN: zig binary missing from installed " .. tostring(backingId))
        end
        local files = declared_files(ctx)
        ctx.install_plugin_files(files)
        local pluginEntry = (ctx.doc and ctx.doc.plugin and ctx.doc.plugin.entry) or files[1]
        ctx.intent.record("plugin.install", pluginEntry, {
            port = ctx.port_id,
            version = ctx.version,
            driver = facts.name,
            backing_port = backingId,
            zig = zBin,
            files = files,
        }, "ok")
        return { scope = "store", portable = true, plugin_entry = pluginEntry }
    end,
    formal_verify = function(vctx)
        local fv = (load_facts(vctx).formal_verify) or {}
        local zb = vctx.api.zig_bin()
        vctx.check(type(zb) == "string" and zb ~= "", "zig.zig_bin: grounded binary", zb)
        local shims = vctx.api.prepare_shims(fv.shim_dir, nil, {})
        vctx.check(type(shims) == "table" and vctx.fs.isfile(shims.cc) and vctx.fs.isfile(shims.cxx),
            "zig.prepare_shims: writes isolated per-build shims", shims and shims.cc)
        if fv.std_cxx_in then
            vctx.check(vctx.api.std_flag("cxx", fv.std_cxx_in) == fv.std_cxx_expect, "zig.std_flag(cxx)", vctx.api.std_flag("cxx", fv.std_cxx_in))
        end
    end,
}
