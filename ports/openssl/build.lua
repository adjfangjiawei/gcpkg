-- Pure zero-rebuild umbrella composition for `ports/openssl` (forwards ssl + crypto exports for downstream compatibility).
local util = require("gcpkg.util")

return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
            local ch = ctx.use(ctx.mode_def.channel.provider)
            local fn = ch.install or ch.install_pkg
            return fn(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
        end
        local res = ctx.use("plugins/recipe").meta({}).build(ctx)
        local ssl = ctx.dep("ports/openssl/ssl")
        local crypto = ctx.dep("ports/openssl/crypto")
        local incs, libdirs, libs, pcs = {}, {}, {}, {}
        if ssl then
            for _, d in ipairs(ssl.includes or {}) do incs[#incs + 1] = d end
            for _, d in ipairs(ssl.libdirs or {}) do libdirs[#libdirs + 1] = d end
            for _, l in ipairs(ssl.libs or {}) do libs[#libs + 1] = l end
            if ssl.prefix then pcs[#pcs + 1] = util.join(ssl.prefix, "lib", "pkgconfig") end
            res.linkage = ssl.linkage
        end
        if crypto then
            for _, d in ipairs(crypto.includes or {}) do incs[#incs + 1] = d end
            for _, d in ipairs(crypto.libdirs or {}) do libdirs[#libdirs + 1] = d end
            for _, l in ipairs(crypto.libs or {}) do libs[#libs + 1] = l end
            if crypto.prefix then pcs[#pcs + 1] = util.join(crypto.prefix, "lib", "pkgconfig") end
            res.linkage = res.linkage or crypto.linkage
        end
        if #incs > 0 then res.includes = util.uniq(incs) end
        if #libdirs > 0 then res.libdirs = util.uniq(libdirs) end
        if #libs > 0 then res.libs = util.uniq(libs) end
        if #pcs > 0 then res.pkgconfig_dirs = util.uniq(pcs) end
        return res
    end,
}
