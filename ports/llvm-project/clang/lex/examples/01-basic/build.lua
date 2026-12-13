-- Direct gcpkg build (`plugins/systems/cc`) for clang-lex-example
return {
    name = "clang-lex-example",
    dependencies = { "ports/llvm-project/clang/lex" },
    build = function(ctx)
        local cc = ctx.use("plugins/systems/cc")
        cc.executable { cxx = true, sources = { "src/main.cpp" }, output = ctx.build_dir .. "/clang_lex_example", build_dir = ctx.build_dir, includes = ctx.includes, libdirs = ctx.libdirs, libs = ctx.libs, flags = { "-std=c++17", "-O2" }, cwd = ctx.project_dir, exec = ctx.exec, env = ctx.env, log = ctx.log }
        return {}
    end,
}
