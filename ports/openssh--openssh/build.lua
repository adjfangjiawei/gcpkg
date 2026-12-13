-- First-class OpenSSH software port (`ports/openssh--openssh`) (Section 6, Boundary #12 & #42).
-- Independent of `plugins/store`: usable standalone as a CLI tool or consumed via explicit dep by `plugins/store/ssh`.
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
        local ssl = ctx.dep("ports/openssl")
        local z = ctx.dep("ports/zlib--madler")
        local args = { "--without-pam", "--without-selinux", "--disable-strip" }
        if ssl and ssl.prefix then args[#args + 1] = "--with-ssl-dir=" .. ssl.prefix end
        if z and z.prefix then args[#args + 1] = "--with-zlib=" .. z.prefix end
        local spec = recipe.define {
            kind = "autotools",
            autotools = {
                args = args,
                install_targets = { "install-nokeys" },
            },
            exports = { binaries = { "@PREFIX@/bin" } },
        }
        return spec.build(ctx)
    end,
}
