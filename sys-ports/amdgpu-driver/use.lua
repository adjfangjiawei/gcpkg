-- Activate host AMDGPU driver projection in runtime environment.
return {
    activate = function(ctx, env, m)
        if type(m.libdirs) == "table" and #m.libdirs > 0 then
            ctx.env_set("LD_LIBRARY_PATH", table.concat(m.libdirs, ":"), "prepend")
        end
    end,
}
