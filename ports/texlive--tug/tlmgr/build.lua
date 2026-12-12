-- Pure build procedure for texlive--tug/tlmgr (isolated store texmf & tlmgr bootstrap).
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    build = function(ctx)
        local scheme = tostring(ctx.option and ctx.option("scheme") or "basic")
        local tlRoot = util.join(ctx.prefix, "texlive")
        local profile = util.join(ctx.build, "texlive.profile")
        fs.mkdirs(ctx.build)
        fs.write(profile, table.concat({
            "selected_scheme scheme-" .. scheme,
            "TEXDIR " .. tlRoot,
            "TEXMFCONFIG " .. util.join(tlRoot, "texmf-config"),
            "TEXMFHOME " .. util.join(tlRoot, "texmf-home"),
            "TEXMFLOCAL " .. util.join(tlRoot, "texmf-local"),
            "TEXMFSYSCONFIG " .. util.join(tlRoot, "texmf-sysconfig"),
            "TEXMFSYSVAR " .. util.join(tlRoot, "texmf-sysvar"),
            "TEXMFVAR " .. util.join(tlRoot, "texmf-var"),
            "tlpdbopt_install_docfiles 0",
            "tlpdbopt_install_srcfiles 0",
            "",
        }, "\n"))
        ctx.exec({ "perl", util.join(ctx.src, "install-tl"), "--profile=" .. profile, "--no-interaction" }, {
            cwd = ctx.src,
            log = ctx.log,
            env = ctx.env,
        })
        local binRoot = util.join(tlRoot, "bin")
        local binDirs = {}
        if fs.isdir(binRoot) then
            for _, entry in ipairs(fs.listdir(binRoot) or {}) do
                local sub = util.join(binRoot, entry)
                if fs.isdir(sub) then binDirs[#binDirs + 1] = sub end
            end
        end
        return {
            includes = {},
            libdirs = {},
            libs = {},
            binaries = binDirs,
        }
    end,
}
