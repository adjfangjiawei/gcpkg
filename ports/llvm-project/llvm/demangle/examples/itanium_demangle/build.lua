-- Direct gcpkg build (`plugins/systems/cc`) for llvm-demangle-example
return {
    name = "llvm-demangle-example",
    dependencies = { "ports/llvm-project/llvm/demangle" },
    build = function(ctx)
        local cc = ctx.use("plugins/systems/cc")
        cc.executable {
            cxx = true,
            sources = { "main.cpp" },
            output = ctx.build_dir .. "/llvm_demangle_example",
            build_dir = ctx.build_dir,
            includes = ctx.includes,
            libdirs = ctx.libdirs,
            libs = ctx.libs,
            flags = { "-std=c++17", "-O2" },
            cwd = ctx.project_dir,
            exec = ctx.exec,
            env = ctx.env,
            log = ctx.log,
        }
        return {}
    end,
}
