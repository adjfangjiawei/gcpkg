-- Pure logic build & deep formal verification for plugins/channels/external (zero static values in Lua).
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
            if type(f) == "string" and f:match("%.yaml$") then
                return ctx.read_yaml(f) or {}
            end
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
        local files = declared_files(ctx)
        ctx.install_plugin_files(files)
        local pluginEntry = (ctx.doc and ctx.doc.plugin and ctx.doc.plugin.entry) or files[1]
        ctx.intent.record("plugin.install", pluginEntry, {
            port = ctx.port_id,
            version = ctx.version,
            files = files,
            provides = (ctx.doc and ctx.doc.provides) or {},
        }, "ok")
        return {
            scope = "store",
            portable = true,
            plugin_entry = pluginEntry,
        }
    end,

    formal_verify = function(vctx)
        local facts = load_facts(vctx)
        local fv = facts.formal_verify or {}
        if not fv.virtual_bin_dir then return end

        local fakeBinPath = util.join(fv.virtual_bin_dir, fv.virtual_bin_name)
        vctx.fs.write(fakeBinPath, "#!/bin/sh\necho ok\n")
        vctx.set_capture_handler(function()
            return fv.virtual_bin_version_out or "", 0
        end)

        -- 1. Valid bind_external creates isolated thin wrapper & NEVER exports /usr/bin!
        local bindCtx = {
            port_id = vctx.port_id,
            prefix = fv.virtual_prefix,
            ext_opts = { ext_bin = fakeBinPath },
        }
        local res = vctx.api.bind_external(bindCtx, {
            binaries = { fv.virtual_bin_name },
            version_cmd = fv.virtual_bin_version_cmd,
            version_pattern = fv.virtual_bin_version_pattern,
        })
        vctx.check(res.actual_version == fv.expected_version, "external.bind_external: probed actual_version", res.actual_version)
        vctx.check(type(res.binaries) == "table" and #res.binaries == 1, "external.bind_external: exports isolated bin dir", tostring(#(res.binaries or {})))
        for _, badDir in ipairs(fv.forbidden_dir_prefixes or {}) do
            vctx.check(res.binaries[1] ~= badDir, "external.bind_external: never leaks bare host bin dir", res.binaries[1])
        end
        vctx.check(type(res.bin_map) == "table" and res.bin_map[fv.virtual_bin_name] == fakeBinPath,
            "external.bind_external: records exact bin_map", res.bin_map and res.bin_map[fv.virtual_bin_name])

        -- 2. Adversarial: missing binary MUST throw E_EXTERNAL_TOOL_MISSING
        local okMiss, errMiss = pcall(vctx.api.bind_external, {
            port_id = vctx.port_id,
            prefix = fv.virtual_prefix .. "_miss",
            ext_opts = { ext_root = fv.virtual_bin_dir },
        }, { binaries = { fv.missing_bin_name } })
        vctx.check(not okMiss and tostring(errMiss):find("E_EXTERNAL_TOOL_MISSING", 1, true) ~= nil,
            "external.bind_external: missing binary fails closed", errMiss)

        -- 3. Adversarial: out-of-range version MUST throw E_CHANNEL_VERSION_MISMATCH
        local okVer, errVer = pcall(vctx.api.bind_external, bindCtx, {
            binaries = { fv.virtual_bin_name },
            version_cmd = fv.virtual_bin_version_cmd,
            version_pattern = fv.virtual_bin_version_pattern,
            version_range = fv.failing_version_range,
        })
        vctx.check(not okVer and tostring(errVer):find("E_CHANNEL_VERSION_MISMATCH", 1, true) ~= nil,
            "external.bind_external: version mismatch fails closed", errVer)

        -- 4. Boundary #79 host_provenance ownership math
        for _, pc in ipairs(fv.provenance_cases or {}) do
            local prov = vctx.api.build_host_provenance(pc.channel, pc.requested, pc.before, pc.after)
            vctx.check(prov.ownership == pc.expect_ownership,
                "external.build_host_provenance[" .. tostring(pc.id) .. "]", prov.ownership)
        end
    end,
}
