-- Pure logic build & deep formal verification for MSVC compiler driver plugin (zero static values in Lua).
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
        local sdkId = facts.sdk_port
        local msvcDep = backingId and ctx.dep(backingId) or nil
        local sdkDep = sdkId and ctx.dep(sdkId) or nil
        if not msvcDep or not sdkDep then
            error("E_UNDECLARED_PLUGIN_DEPENDENCY: " .. tostring(ctx.port_id)
                  .. " requires installed " .. tostring(backingId) .. " and " .. tostring(sdkId))
        end
        local ccName = (facts.cc_candidates or {})[1]
        local cl = (type(msvcDep.bin_map) == "table" and ccName and msvcDep.bin_map[ccName])
            or (msvcDep.prefix and ccName and util.join(msvcDep.prefix, "bin", ccName .. ".exe"))
        if not cl then
            error("E_HOST_TOOL_FORBIDDEN: cl.exe missing from installed " .. tostring(backingId))
        end
        local files = declared_files(ctx)
        ctx.install_plugin_files(files)
        local pluginEntry = (ctx.doc and ctx.doc.plugin and ctx.doc.plugin.entry) or files[1]
        ctx.intent.record("plugin.install", pluginEntry, {
            port = ctx.port_id,
            version = ctx.version,
            driver = facts.name,
            backing_port = backingId,
            sdk_port = sdkId,
            cc = cl,
            files = files,
        }, "ok")
        return { scope = "store", portable = true, plugin_entry = pluginEntry }
    end,
    formal_verify = function(vctx)
        local fv = (load_facts(vctx).formal_verify) or {}
        local cl = vctx.api.compiler("cc")
        vctx.check(type(cl) == "string" and cl ~= "", "msvc.compiler: grounded cl.exe", cl)
        local env = vctx.api.extra_env()
        vctx.check(type(env) == "table" and env.INCLUDE ~= nil and env.LIB ~= nil, "msvc.extra_env: exports INCLUDE & LIB", env and env.INCLUDE)
        if fv.std_cxx_in then
            vctx.check(vctx.api.std_flag("cxx", fv.std_cxx_in) == fv.std_cxx_expect, "msvc.std_flag(cxx)", vctx.api.std_flag("cxx", fv.std_cxx_in))
        end
        if fv.bt_in then
            local btf = vctx.api.build_type_flags(fv.bt_in)
            vctx.check(type(btf) == "table" and btf[1] == fv.bt_expect_first, "msvc.build_type_flags", btf and btf[1])
        end
    end,
}
