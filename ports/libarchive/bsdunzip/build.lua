local common = load_local("../_common.lua")
return {
    build = function(ctx)
        return common.build_cli(ctx, "bsdunzip", "unzip", "bsdunzip_SOURCES")
    end,
}
