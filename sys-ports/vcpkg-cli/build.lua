return {
    build = function(ctx)
        local ext = ctx.use("plugins/channels/external")
        return ext.bind_external(ctx, {
            binaries = { "vcpkg" },
            env = { "VCPKG_ROOT" },
            version_cmd = { "vcpkg", "version" },
            version_pattern = "(%d%d%d%d%-%d%d%-%d%d)",
        })
    end,
}
