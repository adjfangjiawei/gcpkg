-- Pure logic build & deep formal verification for plugins/toolchain/pkgconfig (zero static values in Lua).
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
        local dep = backingId and ctx.dep(backingId) or nil
        if not dep then
            error("E_UNDECLARED_PLUGIN_DEPENDENCY: " .. tostring(ctx.port_id) .. " requires installed " .. tostring(backingId))
        end
        local binPath = nil
        if type(dep.bin_map) == "table" then
            for _, bName in ipairs(facts.binary_names or {}) do
                if dep.bin_map[bName] then binPath = dep.bin_map[bName]; break end
            end
        end
        if not binPath and dep.prefix then
            for _, bName in ipairs(facts.binary_names or {}) do
                local cand = util.join(dep.prefix, "bin", bName)
                if ctx.fs.isfile(cand) then binPath = cand; break end
            end
        end
        if not binPath then
            error("E_HOST_TOOL_FORBIDDEN: backing pkgconf binary missing from installed " .. tostring(backingId))
        end

        local files = declared_files(ctx)
        ctx.install_plugin_files(files)
        local pluginEntry = (ctx.doc and ctx.doc.plugin and ctx.doc.plugin.entry) or files[1]
        ctx.intent.record("plugin.install", pluginEntry, {
            port = ctx.port_id,
            version = ctx.version,
            files = files,
            backing_port = backingId,
            pkgconf_bin = binPath,
        }, "ok")
        return { scope = "store", portable = true, plugin_entry = pluginEntry }
    end,
    formal_verify = function(vctx)
        local fv = (load_facts(vctx).formal_verify) or {}
        local bin = vctx.api.pkgconf_bin()
        vctx.check(type(bin) == "string" and bin ~= "", "pkgconfig.pkgconf_bin: resolves concrete binary", bin)

        local pcPath = vctx.api.write_pc({
            prefix = fv.sample_prefix,
            name = fv.sample_name,
            version = fv.sample_version,
            libs = fv.sample_libs,
        })
        local txt = vctx.fs.read(pcPath) or ""
        vctx.check(txt:find(fv.expect_reloc_prefix, 1, true) ~= nil,
            "pkgconfig.write_pc: uses relocatable ${pcfiledir} prefix", pcPath)
        vctx.check(txt:find(fv.sample_prefix, 1, true) == nil,
            "pkgconfig.write_pc: zero absolute prefix leak", pcPath)

        local env, wrapper, dirs = vctx.api.prepare_env(fv.build_dir, { { prefix = fv.sample_prefix } })
        vctx.check(vctx.fs.isfile(wrapper), "pkgconfig.prepare_env: writes isolated wrapper", wrapper)
        vctx.check(#dirs == 1, "pkgconfig.prepare_env: discovers dependency pc dir", tostring(#dirs))
        vctx.check(env.PKG_CONFIG == wrapper and env.PKG_CONFIG_LIBDIR ~= "",
            "pkgconfig.prepare_env: isolates PKG_CONFIG_LIBDIR", env.PKG_CONFIG_LIBDIR)
    end,
}
