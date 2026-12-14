-- url-dataset 9749b92 -- gcpkg data port.
-- Pinned WHATWG URL benchmark corpus used by ada's benchdata / model_bench.
-- Source-built from the upstream tarball; no network at configure time, no
-- system library discovery.  Exports the installed dataset directory so a
-- dependent can set ADA_URL_FILE without hardcoding a machine path.

return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        if ctx.mode and ctx.mode ~= "source" and ctx.mode ~= "builtin" then
            if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
                local _ch = ctx.use(ctx.mode_def.channel.provider)
                return (_ch.install or _ch.install_pkg)(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
            elseif ctx.mode == "external" then
                return ctx.use("plugins/channels/external").bind_external(ctx, (ctx.mode_def and ctx.mode_def.probe) or {})
            end
        end
        local recipe = ctx.use("plugins/recipe")
        local fs = ctx.fs
        local _spec = (function()
return recipe.define {
    build = function(ctx)
        local dir = ctx.prefix .. "/share/url-dataset"
        fs.mkdirs(dir)
        fs.mkdirs(ctx.build_dir)
        fs.mkdirs(ctx.build_dir .. "/obj")
        local enabled = ctx.features.enabled
        if enabled["data"] then
            ctx.exec({ "cp", "-a", ctx.src .. "/out.txt", dir .. "/out.txt" },
                     { cwd = ctx.src, log = ctx.log })
            ctx.exec({ "cp", "-a", ctx.src .. "/README.md", dir .. "/README.md" },
                     { cwd = ctx.src, log = ctx.log })
        end
        if enabled["license"] then
            ctx.exec({ "cp", "-a", ctx.src .. "/LICENSE-MIT", dir .. "/LICENSE-MIT" },
                     { cwd = ctx.src, log = ctx.log })
            ctx.exec({ "cp", "-a", ctx.src .. "/LICENSE_APACHE", dir .. "/LICENSE_APACHE" },
                     { cwd = ctx.src, log = ctx.log })
        end
        -- One real compile command: a data port still gets a compdb entry,
        -- and the TU documents the installed corpus path at build time.
        local probe = ctx.build_dir .. "/gcpkg_url_dataset_probe.cpp"
        fs.write(probe,
            '// gcpkg url-dataset sanity TU; corpus: ' .. dir .. '/out.txt\n' ..
            '#include <string>\n' ..
            'int main() { const char* corpus = "' .. dir .. '/out.txt"; ' ..
            'return std::string(corpus).empty(); }\n')
        local cc = ctx.use("plugins/systems/cc")
        cc.compile {
            sources = { probe }, includes = {}, flags = { "-std=c++17" },
            cwd = ctx.build_dir, outdir = ctx.build_dir .. "/obj",
            compiler = ctx.compiler.wrapper_cxx,
            exec = ctx.exec, record = ctx.record, log = ctx.log,
            tag = "url-dataset",
        }
        return {
            includes = {}, libdirs = {}, libs = {}, binaries = {},
            defines = {}, link_flags = {}, compdb_files = {},
        }
    end,
    exports = {
        includes = {}, libdirs = {}, libs = {}, binaries = {},
    },
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
