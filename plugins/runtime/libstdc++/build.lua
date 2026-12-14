return {
    build = function(ctx)
        ctx.install_plugin_files({ "plugin.lua", "facts.yaml" })
    end,
    formal_install = function(ctx)
        ctx.install_plugin_files({ "plugin.lua", "facts.yaml" })
        local rt = ctx.runtime or {}
        ctx.record_effect("formal.cpp_stdlib_axis", {
            stdlib = "libstdc++",
            max_glibcxx = rt.max_glibcxx or "3.4.32",
            cxx11_abi = rt.cxx11_abi or 1,
        })
        return {
            provides_stdlib = {
                name = "libstdc++",
                max_glibcxx = rt.max_glibcxx or "3.4.32",
                max_cxxabi = rt.max_cxxabi or "1.3.15",
                cxx11_abi = rt.cxx11_abi or 1,
                provider = "store",
            },
        }
    end,
}
