-- First-class OpenSSH software port umbrella (`ports/openssh--openssh`) (Redline 6 / §7.3).
-- Zero-rebuild forwarding of atomic `ssh`/`scp`/`sftp`/`ssh-keygen`/`ssh-agent`,
-- or external/OS-channel projection (ZERO Autotools `./configure`!).
local util = require("gcpkg.util")

return {
    resolve_inputs = function(_)
        return nil
    end,
    build = function(ctx)
        if ctx.mode == "external" then
            local ext = ctx.use("plugins/channels/external")
            return ext.bind_external(ctx, ctx.mode_def and ctx.mode_def.probe or {})
        elseif ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
            local ch = ctx.use(ctx.mode_def.channel.provider)
            return ch.install(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
        end

        local fs = ctx.fs
        local binDir = util.join(ctx.prefix, "bin")
        fs.mkdirs(binDir)
        local binMap = {}
        local subPorts = {
            "ports/openssh--openssh/ssh",
            "ports/openssh--openssh/scp",
            "ports/openssh--openssh/sftp",
            "ports/openssh--openssh/ssh-keygen",
            "ports/openssh--openssh/ssh-agent",
        }
        for _, sp in ipairs(subPorts) do
            local dep = ctx.dep(sp)
            if dep and type(dep.bin_map) == "table" then
                for name, srcPath in pairs(dep.bin_map) do
                    if fs.isfile(srcPath) then
                        local dst = util.join(binDir, name)
                        fs.copy(srcPath, dst)
                        pcall(fs.chmod, dst, 493)
                        binMap[name] = dst
                    end
                end
            end
        end
        assert(binMap.ssh, "ports/openssh--openssh: missing ssh binary from ports/openssh--openssh/ssh")
        return {
            binaries = { binDir },
            bin_map = binMap,
            exports_link_artifacts = false,
        }
    end,
}
