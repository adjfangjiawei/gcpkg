-- unreal-engine 5.5 -- Unreal Engine SDK/source port (future mega-ecosystem governance item).
-- Supports local UE installation via $GCPKG_UE_HOME / $UE_ROOT; modular UBT/engine atomization queued for future governance.
local external = require("gcpkg.build.external")

return external.declare {
    name = "unreal-engine--epicgames",
    version = "5.5",
    license = "Proprietary",
    homepage = "https://www.unrealengine.com",
    description = "Epic Games Unreal Engine 5 SDK & UnrealBuildTool (future mega-ecosystem governance item)",
    abi_surface = "tool",
    dependencies = {},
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
