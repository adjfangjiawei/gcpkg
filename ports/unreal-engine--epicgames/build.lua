-- unreal-engine 5.5 -- Unreal Engine SDK/source port (future mega-ecosystem governance item).
-- Supports local UE installation via $GCPKG_UE_HOME / $UE_ROOT; modular UBT/engine atomization queued for future governance.

return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    probe_binding = function(ctx)
        return ctx.use("plugins/channels/external").probe_binding(ctx, (ctx.mode_def and ctx.mode_def.probe) or {})
    end,
    build = function(ctx)
        local external = ctx.use("plugins/channels/external")
        local _spec = (function()
return external.declare {
    sdk = {
        env = "GCPKG_UE_HOME",
        alt_env = { "UE_ROOT", "UNREAL_ENGINE_ROOT" },
        default = "/opt/UnrealEngine",
        url = "https://github.com/EpicGames/UnrealEngine",
        description = "Unreal Engine 5 (link Epic Games GitHub account or point GCPKG_UE_HOME to local Engine install)",
        probe = { "Engine/Build/Build.version" },
        includes = { "Engine/Source/Runtime/Core/Public" },
        libdirs = { "Engine/Binaries/Linux", "Engine/Binaries/Win64" },
        binaries = { "Engine/Binaries/Linux", "Engine/Binaries/DotNET/UnrealBuildTool" },
        libs = {},
    },
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
