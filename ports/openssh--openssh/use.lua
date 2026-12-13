-- Active `use.lua` for `ports/openssh--openssh`: exposes isolated ssh/scp/sftp/ssh-keygen tools.
local util = require("gcpkg.util")
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        local binDir = util.join(m.prefix, "bin")
        env.PATH = (env.PATH and env.PATH ~= "") and (binDir .. sep .. env.PATH) or binDir
        local ext = (sep == ";") and ".cmd" or ""
        local sshBin = util.join(binDir, "ssh" .. ext)
        env.GCPKG_SSH_BIN = sshBin
        if ctx and type(ctx.tools) == "table" then
            for _, t in ipairs({ "ssh", "scp", "sftp", "ssh-keygen", "ssh-agent", "ssh-add" }) do
                if not m.bin_map or m.bin_map[t] then
                    ctx.tools[t] = util.join(binDir, t .. ext)
                end
            end
        end
    end,
}
