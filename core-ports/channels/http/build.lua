local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local meta = _G.GCPKG_PORT_META or {}
local portDir = _G.GCPKG_PORT_DIR

return recipe.define({
    name = meta.name,
    version = meta.version,
    license = meta.license,
    homepage = meta.homepage,
    description = meta.description,
    abi_surface = meta.abi_surface,
    compat_ring = meta.compat_ring,
    build = function(ctx)
        local dst = util.join(ctx.prefix, "share", "gcpkg", "channels", "http")
        fs.mkdirs(dst)
        for _, f in ipairs({ "features.yaml", "curl_provider.lua", "builtin_http.lua", "builtin_sha256.lua", "sha256sum_provider.lua" }) do
            local src = util.join(portDir, f)
            if fs.isfile(src) then fs.copy(src, util.join(dst, f)) end
        end
    end,
})
