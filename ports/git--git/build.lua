-- First-class Git software port (`ports/git--git`) (Boundaries #12, #42, #71).
local util = require("gcpkg.util")
return {
    build = function(ctx)
        if ctx.mode == "external" then
            local ext = ctx.use("plugins/channels/external")
            return ext.bind_external(ctx, ctx.mode_def and ctx.mode_def.probe or {})
        elseif ctx.mode == "apt" then
            local ch = ctx.use("plugins/channels/apt")
            return ch.install(ctx, ctx.mode_def and ctx.mode_def.channel or {})
        end
        local recipe = ctx.use("plugins/recipe")
        local curl = ctx.dep("ports/curl")
        local ssl = ctx.dep("ports/openssl")
        local z = ctx.dep("ports/zlib--madler")
        local expat = ctx.dep("ports/expat--libexpat")
        local makeArgs = {
            "prefix=" .. ctx.prefix,
            "NO_TCLTK=1",
            "NO_GETTEXT=1",
            "NO_PERL=1",
            "NO_PYTHON=1",
            "RUNTIME_PREFIX=1",
        }
        if curl and curl.prefix then makeArgs[#makeArgs + 1] = "CURLDIR=" .. curl.prefix end
        if ssl and ssl.prefix then makeArgs[#makeArgs + 1] = "OPENSSLDIR=" .. ssl.prefix end
        if z and z.prefix then makeArgs[#makeArgs + 1] = "ZLIB_PATH=" .. z.prefix end
        if expat and expat.prefix then makeArgs[#makeArgs + 1] = "EXPATDIR=" .. expat.prefix end
        local spec = recipe.define {
            kind = "make",
            make = {
                build_args = makeArgs,
                install_args = util.concat({ "install" }, makeArgs),
            },
            exports = { binaries = { "@PREFIX@/bin" } },
        }
        return spec.build(ctx)
    end,
}
