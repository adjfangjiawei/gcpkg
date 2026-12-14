-- Pure build procedure for concurrentqueue--cameron314 (all static metadata lives in features.yaml).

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
        local _spec = (function()
return recipe.header {
    header = {
        headers = {
            { src = "concurrentqueue.h", dst = "moodycamel/concurrentqueue.h" },
            { src = "blockingconcurrentqueue.h", dst = "moodycamel/blockingconcurrentqueue.h" },
            { src = "lightweightsemaphore.h", dst = "moodycamel/lightweightsemaphore.h" },
            { src = "concurrentqueue.h", dst = "concurrentqueue/moodycamel/concurrentqueue.h" },
            { src = "blockingconcurrentqueue.h", dst = "concurrentqueue/moodycamel/blockingconcurrentqueue.h" },
            { src = "lightweightsemaphore.h", dst = "concurrentqueue/moodycamel/lightweightsemaphore.h" },
        },
        include = "moodycamel/concurrentqueue.h",
        cxx = true,
        cmake_package = "concurrentqueue",
        cmake_target = "concurrentqueue::concurrentqueue",
        pc_name = "concurrentqueue",
        license_files = { "LICENSE.md" },
    },
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = {}, binaries = {} },
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
