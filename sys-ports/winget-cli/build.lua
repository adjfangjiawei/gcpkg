-- Pure logic Stage-0 host OS package-manager CLI binding (zero static values in Lua).
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")
local version = require("gcpkg.version")

local function load_facts(ctx)
    if type(ctx.read_yaml) == "function" then return ctx.read_yaml("facts.yaml") or {} end
    local txt = ctx.fs and ctx.fs.read(util.join(ctx.port_dir or ".", "facts.yaml")) or nil
    return txt and yaml.parse(txt) or {}
end

local function check_version_range(ctx, facts)
    local ver = tostring(ctx.version or facts.version or "")
    local rng = facts.version_range or (ctx.doc and ctx.doc.version_range)
    if ver ~= "" and rng and not version.satisfies(ver, rng) then
        error("E_VERSION_OUT_OF_RANGE: " .. tostring(ctx.port_id) .. " version " .. ver .. " outside " .. tostring(rng))
    end
    return ver
end

return {
    resolve_inputs = function(ctx)
        local facts = load_facts(ctx)
        return { port = ctx.port_id, mode = ctx.mode or "external", version = check_version_range(ctx, facts) }
    end,
    build = function(ctx)
        local facts = load_facts(ctx)
        check_version_range(ctx, facts)
        local ext = ctx.use(facts.external_channel)
        return ext.bind_external(ctx, (ctx.mode_def and ctx.mode_def.probe) or {})
    end,
    formal_install = function(ctx)
        local facts = load_facts(ctx)
        local ver = check_version_range(ctx, facts)
        ctx.use(facts.external_channel)
        if (ctx.faults and ctx.faults.host_pkg_drifted) or (ctx.target_facts and ctx.target_facts.external_present == false) then
            error("E_EXTERNAL_TOOL_MISSING: formal host probe found no host CLI for " .. tostring(ctx.port_id))
        end
        local hostOrigin = tostring(facts.virtual_host_bin_dir or "/__gcpkg_sim__/host/bin")
        local exeExt = tostring(facts.exe_ext or "")
        local binDir = util.join(ctx.prefix, "bin")
        local finalBinDir = util.join(ctx.final_prefix, "bin")
        local binMap = {}
        ctx.fs.mkdirs(binDir)
        for _, bName in ipairs(facts.binaries or {}) do
            local exe = tostring(bName) .. exeExt
            local hostBin = util.join(hostOrigin, exe)
            ctx.fs.write(util.join(binDir, exe), "#!/bin/sh\nexec '" .. hostBin .. "' \"$@\"\n")
            binMap[bName] = util.join(finalBinDir, exe)
        end
        ctx.intent.record("external.bind", hostOrigin, { port = ctx.port_id, binaries = facts.binaries or {} }, "ok")
        return {
            scope = "system",
            portable = false,
            actual_version = ver,
            external_origin = hostOrigin,
            binaries = { finalBinDir },
            bin_map = binMap,
            exports_link_artifacts = false,
        }
    end,
}
