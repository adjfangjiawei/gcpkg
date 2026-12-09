-- i2c-tools 4.4 -- gcpkg port definition.
-- I2C bus tools/library; hand-written Makefile.


return {
    name = "i2c-tools",
    version = "4.4",
    license = "GPL-2.0",
    homepage = "https://i2c.wiki.kernel.org",
    description = "I2C bus tools and libi2c",
    source = {
        url = "https://mirrors.edge.kernel.org/pub/software/utils/i2c-tools/i2c-tools-4.4.tar.xz",
        sha256 = "8b15f0a880ab87280c40cfd7235cfff28134bf14d5646c07518b1ff6642a2473",
        strip = 1,
    },
    dependencies = {},
    build = function(ctx)
        local util = require("gcpkg.util")
        local j = tostring(ctx.jobs or 4)
        local work = ctx.src
        local p = ctx.prefix
        local opts = ctx.options or {}
        local mo = ctx.manifest_options or {}
        -- Many kernel-tool Makefiles hardcode CC=gcc; a command-line override
        -- keeps the gcpkg-intercept wrapper in place so compdb is produced.
        local cmd = { "make", "-j" .. j, "CC=" .. ctx.env.CC }
        local vars = util.merge(mo.vars or {}, opts.vars or {})
        local link = ctx.linkage and ctx.linkage() or nil
        if link == "shared" then
            if vars.BUILD_DYNAMIC_LIB == nil then vars.BUILD_DYNAMIC_LIB = "1" end
            if vars.BUILD_STATIC_LIB == nil then vars.BUILD_STATIC_LIB = "0" end
        elseif link == "static" then
            if vars.BUILD_DYNAMIC_LIB == nil then vars.BUILD_DYNAMIC_LIB = "0" end
            if vars.BUILD_STATIC_LIB == nil then vars.BUILD_STATIC_LIB = "1" end
            if vars.USE_STATIC_LIB == nil then vars.USE_STATIC_LIB = "1" end
        end
        for _, k in ipairs(util.keys(vars)) do
            cmd[#cmd + 1] = k .. "=" .. tostring(vars[k])
        end
        for _, a in ipairs(ctx.all_args and ctx.all_args() or {}) do
            cmd[#cmd + 1] = a
        end
        for _, t in ipairs(opts.targets or {}) do
            cmd[#cmd + 1] = tostring(t)
        end
        ctx.exec(cmd, { cwd = work, log = ctx.log })
        -- Hand-written kernel-tool Makefiles install into /sbin or /usr, which
        -- a non-root build cannot do. Collect the built archives, headers and
        -- binaries into the gcpkg prefix instead (upstream is not patched).
        local cp = "mkdir -p '" .. p .. "/lib' '" .. p .. "/include' '" .. p .. "/sbin' && " ..
                   "cp -af *.a *.so* '" .. p .. "/lib/' 2>/dev/null || true; " ..
                   "cp -af lib/*.a lib/*.so* '" .. p .. "/lib/' 2>/dev/null || true; " ..
                   "cp -f *.h '" .. p .. "/include/' 2>/dev/null || true; " ..
                   "cp -f lib/*.h '" .. p .. "/include/' 2>/dev/null || true; " ..
                   "cp -rf include/* '" .. p .. "/include/' 2>/dev/null || true; " ..
                   "cp -f tools/i2cdetect tools/i2cget tools/i2cset tools/i2cdump tools/i2ctransfer i2cdetect i2cget i2cset i2cdump '" .. p .. "/sbin/' 2>/dev/null || true"
        ctx.exec({ "sh", "-c", cp }, { cwd = work, log = ctx.log })
        return {
            includes = { p .. "/include" },
            libdirs = { p .. "/lib" },
            libs = {
            "i2c",
          },
            binaries = { p .. "/sbin" },
        }
    end,
}
