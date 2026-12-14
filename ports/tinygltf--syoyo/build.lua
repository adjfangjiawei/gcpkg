-- tinygltf -- header-only port.
-- Installs ONLY tiny_gltf.h; consumes canonical `ports/nlohmann-json--nlohmann`
-- and `ports/stb--nothings` from Store (ZERO vendored json.hpp / stb_image*.h!).
local util = require("gcpkg.util")

return {
    resolve_inputs = function(ctx)
        if ctx.mode and ctx.mode ~= "source" then return nil end
        return ctx.use("plugins/recipe").resolve_inputs(ctx)
    end,
    build = function(ctx)
        local recipe = ctx.use("plugins/recipe")
        local src = recipe.acquire_source(ctx)
        local inc = util.join(ctx.prefix, "include")
        ctx.fs.mkdirs(inc)
        ctx.fs.copy(util.join(src, "tiny_gltf.h"), util.join(inc, "tiny_gltf.h"))
        local incs = { inc }
        for _, depId in ipairs({ "ports/nlohmann-json--nlohmann", "ports/stb--nothings" }) do
            local d = ctx.dep(depId)
            if d and d.includes then
                for _, p in ipairs(d.includes) do incs[#incs + 1] = p end
            end
        end
        return {
            includes = incs,
            libdirs = {},
            libs = {},
            linkage = "header-only",
        }
    end,
}
