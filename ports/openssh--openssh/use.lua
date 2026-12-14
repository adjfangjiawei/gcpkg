-- Active `use.lua` for `ports/openssh--openssh`: exposes isolated ssh/scp/sftp/ssh-keygen/ssh-agent/ssh-add tools.
local util = require("gcpkg.util")
local _mod = (function()
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        local binDir = (m.binaries and m.binaries[1]) or util.join(m.prefix, "bin")
        env.PATH = (env.PATH and env.PATH ~= "") and (binDir .. sep .. env.PATH) or binDir
        local ext = (sep == ";") and ((m.scope == "system") and ".cmd" or ".exe") or ""
        local sshBin = (m.bin_map and m.bin_map.ssh) or util.join(binDir, "ssh" .. ext)
        env.GCPKG_SSH_BIN = sshBin
        if ctx and type(ctx.tools) == "table" then
            for _, t in ipairs({ "ssh", "scp", "sftp", "ssh-keygen", "ssh-agent", "ssh-add" }) do
                if not m.bin_map or m.bin_map[t] then
                    ctx.tools[t] = (m.bin_map and m.bin_map[t]) or util.join(binDir, t .. ext)
                end
            end
        end
    end,
}
end)()
return {
    consume = _mod.consume or _mod.activate,
    activate = _mod.activate,
}
