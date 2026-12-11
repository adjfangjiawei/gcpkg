-- x264 snapshot-0480cb05 -- gcpkg port definition.
-- Static x264 snapshot for FFmpeg; CLI and external input libraries disabled.
-- License files are installed under share/doc/x264 by gcpkg.port_helpers.
local helpers = require("gcpkg.port_helpers")
local util = require("gcpkg.util")

return {
    name = "x264--videolan",
    version = "snapshot-0480cb05",
    license = "GPL-2.0-or-later",
    homepage = "https://www.videolan.org/developers/x264.html",
    description = "x264 static encoder pinned to latest upstream snapshot, source-built for FFmpeg",
    source = { url = "https://code.videolan.org/videolan/x264/-/archive/0480cb05fa188d37ae87e8f4fd8f1aea3711f7ee/x264-0480cb05fa188d37ae87e8f4fd8f1aea3711f7ee.tar.gz", sha256 = "d0967a1348c85dfde363bb52610403be898171493100561efa0dd05d5fd1ae50", strip = 1 },
    dependencies = {},
    build = function(ctx)
        local optionsMod = require("gcpkg.options")
        local opt = ctx.options or {}
        local mo = ctx.manifest_options or {}
        local linkage = ctx.linkage and ctx.linkage() or "static"
        local cflags, ldflags = helpers.flags(ctx)
        local baseFlags = {
            "--prefix=" .. ctx.prefix,
            "--libdir=" .. util.join(ctx.prefix, "lib"),
            "--includedir=" .. util.join(ctx.prefix, "include"),
            "--extra-cflags=" .. cflags, "--extra-ldflags=" .. ldflags,
        }
        if linkage == "shared" then
            baseFlags[#baseFlags + 1] = "--enable-shared"
        elseif linkage == "both" then
            baseFlags[#baseFlags + 1] = "--enable-static"
            baseFlags[#baseFlags + 1] = "--enable-shared"
        else
            baseFlags[#baseFlags + 1] = "--enable-static"
        end
        local cfg = util.concat({ util.join(ctx.src, "configure") },
                                optionsMod.dedup_configure_args(ctx.all_args(baseFlags)))
        ctx.exec(cfg, { cwd = ctx.src, log = ctx.log })
        local j = tostring(ctx.jobs or 4)
        local vars = util.merge({ CC = ctx.compiler.wrapper_cc }, mo.vars or {}, opt.vars or {})
        local makeVars = {}
        for _, k in ipairs(util.keys(vars)) do makeVars[#makeVars + 1] = k .. "=" .. tostring(vars[k]) end
        ctx.exec(util.concat({ "make", "-j" .. j }, makeVars, opt.targets or {}),
                 { cwd = ctx.src, log = ctx.log })
        ctx.exec(util.concat({ "make", opt.install_target or "install" }, makeVars),
                 { cwd = ctx.src, log = ctx.log })
        if opt.skip_post_install ~= true then
            helpers.license(ctx, { "COPYING" })
        end
        return {
            includes = { util.join(ctx.prefix, "include") },
            libdirs = { util.join(ctx.prefix, "lib") },
            libs = { "x264" },
            binaries = {},
            link_flags = { "-lpthread", "-lm", "-ldl" },
            compdb_files = {},
        }
    end,
}
