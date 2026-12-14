-- NVIDIA CUDA Toolkit Build-Time Port (`ports/cuda-toolkit--nvidia`) (Boundaries #10, #24, #55).
-- Provides `nvcc`, CUDA headers, and CUDA toolkit libraries cleanly separated from the
-- Ring-3 host GPU driver (`sys-ports/nvidia-driver`) and lightweight runtime (`cudart`).
local util = require("gcpkg.util")
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local ext = ctx.use("plugins/channels/external")
        local res = ext.bind_external(ctx, ctx.mode_def and ctx.mode_def.probe or {})
        -- Expose link-time driver stub (`libcuda.so`) for headless build hosts when [stubs] is active.
        if ctx.features and ctx.features.stubs == true and res.sdk_root then
            local stubSrc = util.join(res.sdk_root, "lib64", "stubs")
            if ctx.fs.isdir(stubSrc) then
                local stubDst = util.join(ctx.prefix, "lib", "stubs")
                ctx.fs.mkdirs(util.dirname(stubDst))
                if not ctx.fs.exists(stubDst) then
                    ctx.fs.symlink(stubSrc, stubDst, { allow_external_target = true })
                end
                res.libdirs = res.libdirs or {}
                res.libdirs[#res.libdirs + 1] = stubDst
            end
        end
        return res
    end,
}
