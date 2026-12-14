-- Umbrella composition for `ports/git--git` (Redline 6 / §7.3).
-- Stage-0 external / OS channels (`apt`/`dnf`/`brew`/`pacman`) or Stage-2 zero-rebuild
-- forwarding of atomic `ports/git--git/cli` (ZERO upstream Makefile / `./configure` / `meson`!).
local util = require("gcpkg.util")

return {
    resolve_inputs = function(_)
        return nil
    end,

    build = function(ctx)
        if ctx.mode == "external" then
            local ext = ctx.use("plugins/channels/external")
            return ext.bind_external(ctx, ctx.mode_def and ctx.mode_def.probe or {})
        end
        if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
            local ch = ctx.use(ctx.mode_def.channel.provider)
            return ch.install(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
        end

        local cliDep = assert(ctx.dep("ports/git--git/cli"), "ports/git--git: missing ports/git--git/cli")
        local fs = ctx.fs
        local isWin = (util.path_sep() == ";")
        local ext = isWin and ".exe" or ""
        local binDir = util.join(ctx.prefix, "bin")
        local execDir = util.join(ctx.prefix, "libexec", "git-core")
        fs.mkdirs(binDir)
        fs.mkdirs(execDir)

        local srcGit = util.join(cliDep.prefix, "bin", "git" .. ext)
        assert(fs.isfile(srcGit), "ports/git--git: cli dependency produced no git binary at " .. srcGit)
        local dstGit = util.join(binDir, "git" .. ext)
        if not isWin and cliDep.key then
            fs.symlink("../../" .. cliDep.key .. "/bin/git" .. ext, dstGit)
        else
            fs.copy(srcGit, dstGit)
            pcall(fs.chmod, dstGit, 493)
        end

        local cliExec = util.join(cliDep.prefix, "libexec", "git-core")
        if fs.isdir(cliExec) then
            local entries = fs.listdir(cliExec) or {}
            table.sort(entries)
            for _, name in ipairs(entries) do
                local srcF = util.join(cliExec, name)
                local dstF = util.join(execDir, name)
                if not isWin and cliDep.key then
                    fs.symlink("../../../" .. cliDep.key .. "/libexec/git-core/" .. name, dstF)
                elseif fs.isfile(srcF) then
                    fs.copy(srcF, dstF)
                    pcall(fs.chmod, dstF, 493)
                end
            end
        end

        local cliTmpl = util.join(cliDep.prefix, "share", "git-core", "templates")
        if fs.isdir(cliTmpl) then
            fs.copy_tree(cliTmpl, util.join(ctx.prefix, "share", "git-core", "templates"))
        end

        return {
            binaries = { binDir },
            bin_map = { git = dstGit },
            exports_link_artifacts = false,
        }
    end,
}
