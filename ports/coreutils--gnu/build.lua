-- GNU Coreutils umbrella (`ports/coreutils--gnu`, Redline 6 / §7.3).
-- Stage-0 external / OS channels or Stage-2 zero-rebuild composition of 21 atomic single-tool ports (ZERO ./configure).
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local ATOMIC_TOOLS = {
    "sha256sum", "sha512sum", "md5sum", "b2sum",
    "cp", "mv", "rm", "mkdir", "ln", "install",
    "cat", "head", "tail", "sort", "uniq", "tr", "wc", "tee",
    "env", "realpath", "mktemp",
}

return {
    resolve_inputs = function(ctx)
        return nil
    end,

    build = function(ctx)
        if ctx.mode == "external" then
            local ext = ctx.use("plugins/channels/external")
            local facts = yaml.parse(ctx.fs.read(util.join(ctx.port_dir, "facts.yaml")) or "") or {}
            return ext.bind_external(ctx, {
                any_of_binaries = facts.required_binaries or { "sha256sum", "gsha256sum" },
                optional_binaries_list = facts.optional_binaries or {},
                version_cmd = { "@first", "--version" },
                version_pattern = "coreutils%) ([%d%.]+)",
            })
        end
        if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
            local ch = ctx.use(ctx.mode_def.channel.provider)
            return ch.install(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
        end

        -- Zero-rebuild Stage-2 umbrella: project relative symlinks to each atomic single-tool port
        local fs = ctx.fs
        local binDir = util.join(ctx.prefix, "bin")
        fs.mkdirs(binDir)
        local binMap = {}
        for _, name in ipairs(ATOMIC_TOOLS) do
            local dep = assert(ctx.dep("ports/coreutils--gnu/" .. name),
                "ports/coreutils--gnu: missing atomic tool dependency ports/coreutils--gnu/" .. name)
            local depBin = (type(dep.binaries) == "table" and dep.binaries[1]) or util.join(dep.prefix, "bin")
            local srcBin = util.join(depBin, name)
            assert(fs.isfile(srcBin), "ports/coreutils--gnu: missing binary " .. srcBin)
            local dstBin = util.join(binDir, name)
            if util.path_sep() == ":" and dep.key then
                fs.symlink("../../" .. dep.key .. "/bin/" .. name, dstBin)
            else
                fs.copy(srcBin, dstBin)
                pcall(fs.chmod, dstBin, 493)
            end
            binMap[name] = dstBin
        end
        return {
            binaries = { binDir },
            bin_map = binMap,
            exports_link_artifacts = false,
        }
    end,
}
