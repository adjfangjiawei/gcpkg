-- alsa-lib 1.2.9 -- gcpkg port definition.
--
-- R20 new standard: all features supported on the active triplet are ON by
-- default.  Their independent libraries are SOURCE-BUILT gcpkg ports pulled
-- in by features.yaml `requires:` (python) and installed
-- bottom-up.  Platform/toolchain facts come from the shared triplet probe;
-- `patch-configure.py` removes the generated configure's remaining compile,
-- link, CPP, ld and python3-config probes.
--
-- Upstream-off modes that are NOT enabled: python2 (no source port),
-- static (mutually exclusive with shared).  softfloat is ON too: the patched
-- configure no longer lets it silently disable alisp or PCM plugins.

return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        if ctx.mode and ctx.mode ~= "source" and ctx.mode ~= "builtin" then
            if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
                local _ch = ctx.use(ctx.mode_def.channel.provider)
                return (_ch.install or _ch.install_pkg)(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
            elseif ctx.mode == "external" then
                return ctx.use("plugins/channels/external").bind_external(ctx, (ctx.mode_def and ctx.mode_def.probe) or {})
            end
        end
        local recipe = ctx.use("plugins/recipe")
        local helpers = ctx.use("plugins/recipe").helpers
        local fs = ctx.fs
        local _spec = (function()
return recipe.autotools {
    -- Feature deps are NOT hardcoded: see features.yaml requires.
    autotools = {
        -- AC_CHECK_LIB(resmgr, rsm_open_device): gcpkg has no libresmgr port, and
        -- the answer is DERIVED, not asserted -- see `resmgr` in features.yaml.
        -- The triplet probe reports whether rsm_open_device exists anywhere on
        -- the platform; it does not, so the shared facts table answers "no" and
        -- configure keeps the upstream fallback instead of ever looking for a
        -- host libresmgr.
        lib_facts = { { "resmgr", "rsm_open_device" } },
        args = function(ctx)
            local triplet = ctx.use("plugins/recipe").helpers
            local tf = triplet.facts()
            local gnu = (tf.compiler_id == "clang" or tf.compiler_id == "gcc") and "yes" or "no"
            local x86 = (tf.arch == "x86_64" or tf.arch == "x86")
            local a = {
                -- Keep runtime socket files inside the store boundary.
                "--with-tmpdir=" .. ctx.store.root .. "/.gcpkg/tmp",
                -- Results consumed by alsa-lib's patched configure (port-local, not microkernel).
                "gcc_have_atomics=" .. gnu,
                "gcpkg_have_lfs=" .. ((tf.os == "linux") and "yes" or "no"),
                "gcpkg_have___thread=" .. gnu,
                "gcpkg_have_mmx=" .. ((x86 and gnu == "yes") and "yes" or "no"),
                "gcpkg_symbol_prefix=" .. triplet.scalar(tf.symbol_prefix or ""),
            }
            -- Feature gate + active triplet: lockless dmix is an x86 default,
            -- so non-x86 triplets keep the option ON in features but do not
            -- ask configure for an x86-only default.
            if ctx.features.enabled["lockless-dmix"] then
                local arch = tostring(ctx.arch or "")
                if arch == "x86_64" or arch == "x86" or arch == "i386" or arch == "i686" then
                    a[#a + 1] = "--enable-lockless-dmix"
                else
                    a[#a + 1] = "--disable-lockless-dmix"
                end
            else
                a[#a + 1] = "--disable-lockless-dmix"
            end
            if ctx.features.enabled["softfloat"] then
                a[#a + 1] = "--with-softfloat=yes"
            else
                a[#a + 1] = "--without-softfloat"
            end
            -- Python binding: point straight at the source-built python port;
            -- patch-configure.py removes the python3-config subprocesses.
            local py = ctx.dep("toolchains/python")
            if py then
                local libdir = (py.libdirs or {})[1] or (py.prefix .. "/lib")
                local inc = (py.includes or {})[1] or
                            (py.prefix .. "/include/python3.12")
                local lib = (py.libs or {})[1] or "python3.12"
                a[#a + 1] = "--with-pythonlibs=-L" .. libdir ..
                            " -l" .. lib .. " -ldl -lm -lpthread"
                a[#a + 1] = "--with-pythonincludes=-I" .. inc
            end
            return a
        end,
    },
    pre_build = function(ctx)
        -- 1. Short-circuit the generated configure's unconditional probes.
        --    This file lives in the port directory and writes ONLY to ctx.src
        --    (inside the store); no network, no /tmp, no system files.
        local py = ctx.dep("toolchains/python")
        local pybin = py and (py.binaries or {})[1] or nil
        local python = pybin and (pybin .. "/python3") or
                       (py and (py.prefix .. "/bin/python3") or "python3")
        ctx.exec({ python, ctx.port_dir .. "/patch-configure.py",
                   ctx.src .. "/configure" },
                 { cwd = ctx.src, log = ctx.log })
        -- The 1.2.9 release tarball omits the ALISP data files that its own
        -- Makefile.am installs when --enable-alisp is used.  Create the four
        -- placeholders inside the source tree rather than turning the
        -- feature off; they are data, not generated sources.
        for _, rel in ipairs({
            "src/conf/cards/aliases.alisp",
            "src/conf/cards/SI7018/sndoc-mixer.alisp",
            "src/conf/cards/SI7018/sndop-mixer.alisp",
            "src/conf/sndo-mixer.alisp",
            "src/conf/smixer.conf",
        }) do
            local p = ctx.src .. "/" .. rel
            if not fs.isfile(p) then fs.write(p, "") end
        end
        -- Framework preprocessor fact; AC_PROG_CPP cache var is injected by
        -- the shared triplet facts, this keeps the real CPP command aligned.
        ctx.env.CPP = ctx.compiler.wrapper_cc .. " -E"
        -- 2. libpython wiring needs the same "add only what is missing"
        --    helpers that the (removed) libresmgr wiring used.
        local function add_flag(key, flag)
            local prev = ctx.env[key]
            if not prev or prev == "" then ctx.env[key] = flag; return end
            for token in prev:gmatch("%S+") do
                if token == flag then return end
            end
            ctx.env[key] = prev .. " " .. flag
        end
        local function add_path(key, path)
            local prev = ctx.env[key]
            if not prev or prev == "" then ctx.env[key] = path; return end
            for entry in prev:gmatch("[^:]+") do
                if entry == path then return end
            end
            ctx.env[key] = path .. ":" .. prev
        end
        -- 3. Source-built libpython is a shared library; keep the Python
        --    mixer module loadable at link time and at runtime.  The direct
        --    dependency already provides -L/LIBRARY_PATH, so only add the
        --    loader path and the store-local rpath here.
        if py then
            local pylib = (py.libdirs or {})[1]
            if pylib then
                add_path("LD_LIBRARY_PATH", pylib)
                add_flag("LDFLAGS", "-Wl,-rpath," .. pylib)
            end
        end
    end,
    post_install = function(ctx)
        -- alsa-lib ships no test suite of its own, so the evidence is real:
        -- installed artifacts asserted one by one, then an independent C
        -- consumer compiled against the installed headers/library and RUN.
        local util = require("gcpkg.util")
        local prefix = ctx.prefix
        local libdir = util.join(prefix, "lib")
        local incdir = util.join(prefix, "include")
        local vdir = util.join(ctx.build_dir, "verify")
        fs.mkdirs(vdir)

        for _, rel in ipairs({ "include/asoundlib.h", "include/alsa/asoundlib.h",
                               "lib/libasound.so", "lib/pkgconfig/alsa.pc" }) do
            assert(fs.isfile(util.join(prefix, rel)),
                   "gcpkg: alsa-lib: installed artifact missing: " .. rel)
        end
        local asoundlib = assert(fs.read(util.join(incdir, "alsa", "asoundlib.h")),
                                 "gcpkg: alsa-lib: cannot read asoundlib.h")
        assert(asoundlib:find("SOUND_VERSION", 1, true) or
               asoundlib:find("asoundlib", 1, true),
               "gcpkg: alsa-lib: asoundlib.h does not look like ALSA's header")

        -- Upstream `make install` ships no license/doc file, so place the
        -- source tree's own COPYING under share/licenses.  The bytes are
        -- upstream's; nothing is generated.
        local licdir = util.join(prefix, "share", "licenses", "alsa-lib")
        fs.mkdirs(licdir)
        local copying = assert(fs.read(util.join(ctx.src, "COPYING")),
                               "gcpkg: alsa-lib: source tree has no COPYING")
        fs.write(util.join(licdir, "COPYING"), copying)

        local src = util.join(vdir, "consumer.c")
        -- The consumer exercises the library itself, never the machine: it
        -- builds an in-memory configuration and queries format facts.  Reading
        -- /usr/share/alsa or opening a device would test the HOST, not this
        -- source build (snd_config_update() also fails on a box without the
        -- matching system config, which says nothing about libasound).
        fs.write(src, table.concat({
            "#include <alsa/asoundlib.h>",
            "#include <stdio.h>",
            "#include <string.h>",
            "int main(void) {",
            "    const char *v = snd_asoundlib_version();",
            "    if (!v || strcmp(v, \"1.2.9\")) return 2;",
            "    snd_config_t *top = NULL;",
            "    if (snd_config_top(&top) < 0 || !top) return 3;",
            "    snd_config_t *node = NULL;",
            "    if (snd_config_make_integer(&node, \"gcpkg\") < 0 || !node) return 4;",
            "    if (snd_config_set_integer(node, 4711) < 0) return 5;",
            "    long got = 0;",
            "    if (snd_config_get_integer(node, &got) < 0 || got != 4711) return 6;",
            "    if (snd_pcm_format_width(SND_PCM_FORMAT_S16_LE) != 16) return 7;",
            "    if (snd_pcm_format_physical_width(SND_PCM_FORMAT_S32_LE) != 32) return 8;",
            "    if (snd_pcm_format_size(SND_PCM_FORMAT_S16_LE, 1024) != 2048) return 9;",
            "    if (strcmp(snd_pcm_format_name(SND_PCM_FORMAT_S16_LE), \"S16_LE\")) return 10;",
            "    if (strcmp(snd_strerror(0), \"Success\")) return 11;",
            "    printf(\"gcpkg alsa-lib ok: %s config=in-memory s16=16 s32=32\\n\", v);",
            "    snd_config_delete(top);",
            "    return 0;",
            "}",
            "",
        }, "\n"))
        local exe = util.join(vdir, "consumer")
        local cc = ctx.compiler and ctx.compiler.wrapper_cc or "cc"
        local compile = table.concat({
            cc, "-o", exe, src,
            "-I" .. incdir,
            "-L" .. libdir, "-lasound",
            "-Wl,-rpath," .. libdir,
        }, " ")
        assert(ctx.exec({ "sh", "-c", compile }, { cwd = vdir, log = ctx.log }) == 0,
               "gcpkg: alsa-lib: consumer did not compile against the installed library")
        local out = util.join(vdir, "consumer.out")
        local runenv = util.merge(ctx.env, {
            LD_LIBRARY_PATH = libdir .. ":" .. ((ctx.env or {}).LD_LIBRARY_PATH or ""),
        })
        assert(ctx.exec({ "sh", "-c", exe .. " > " .. out .. " 2>&1" },
                        { cwd = vdir, log = ctx.log, env = runenv }) == 0,
               "gcpkg: alsa-lib: consumer run failed")
        local text = assert(fs.read(out), "gcpkg: alsa-lib: missing consumer output")
        assert(text:find("gcpkg alsa%-lib ok: 1%.2%.9", 1) ~= nil,
               "gcpkg: alsa-lib: consumer did not report the installed 1.2.9: " .. text)
        gcpkg.log.info("alsa-lib: installed artifacts + consumer run ok")
    end,
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "asound" },
        binaries = { "@PREFIX@/bin" },
    },
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
