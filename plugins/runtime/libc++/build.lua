return {
    build = function(ctx)
        ctx.install_plugin_files({ "plugin.lua", "facts.yaml" })
    end,
    formal_install = function(ctx)
        ctx.install_plugin_files({ "plugin.lua", "facts.yaml" })
        local rt = ctx.runtime or {}
        ctx.record_effect("formal.cpp_stdlib_axis", {
            stdlib = "libc++",
            abi_version = rt.libcxx_abi_version or 1,
        })
        return {
            provides_stdlib = {
                name = "libc++",
                libcxx_abi_version = rt.libcxx_abi_version or 1,
                provider = "store",
            },
        }
    end,
}
