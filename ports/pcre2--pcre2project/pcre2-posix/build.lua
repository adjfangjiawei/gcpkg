local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = function(ctx)
        if ctx.mode and ctx.mode ~= "source" then
            if ctx.mode_def and type(ctx.mode_def.channel) == "table" and ctx.mode_def.channel.provider then
                local ch = ctx.use(ctx.mode_def.channel.provider)
                local installFn = ch.install or ch.install_pkg
                return installFn(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
            end
            error("E_CHANNEL_UNCONFIGURED: mode '" .. tostring(ctx.mode) .. "' has no declared channel.provider")
        end
        return common.build_atom({
            name = "pcre2-posix",
            fixed_width = 8,
            lib_name = "pcre2-posix",
            cmake_package = "PCRE2_POSIX",
            cmake_target = "POSIX",
            pc_name = "libpcre2-posix",
            pc_description = "Atomic PCRE2 POSIX regular expression compatibility wrapper",
            sources = { "src/pcre2posix.c" },
            deps = {
                {
                    id = "ports/pcre2--pcre2project/pcre2-8",
                    lib = "pcre2-8",
                    cmake_package = "PCRE2_8",
                    cmake_target = "PCRE2::8BIT",
                    pc_name = "libpcre2-8",
                },
            },
        })(ctx)
    end,
}
