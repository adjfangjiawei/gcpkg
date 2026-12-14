-- nv-codec-sdk 12.2 -- gcpkg port definition.
-- Login-walled archive. Headers (nvEncodeAPI.h, cuviddec.h, nvcuvid.h) plus driver stub libs; depends on the 'nvidia' platform port.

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
        env = "GCPKG_NV_CODEC_SDK_HOME",
        default = "/opt/nvidia/video-codec-sdk",
        url = "https://developer.nvidia.com/video-codec-sdk",
        description = "NVIDIA Video Codec SDK (NVENC/NVDEC headers + driver stubs)",
        alt_env = {
            "NV_CODEC_SDK_HOME",
          },
        probe = {
            "include/nvEncodeAPI.h",
          },
        includes = {
            "include",
          },
        libdirs = {
            "Lib/linux/stubs/x86_64",
          },
        binaries = {},
        libs = {
            "nvidia-encode",
            "nvcuvid",
          },
    },
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
