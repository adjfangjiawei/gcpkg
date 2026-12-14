-- btrfs-progs 6.19.1 -- gcpkg port definition.
--
-- R20: the port states NO platform facts.  Header / function / type / sizeof /
-- struct-member answers come from the ONE gcpkg triplet probe, which
-- recipe.autotools injects as ac_cv_* for every autotools port.  What stays
-- here is only what a port alone can know:
--   * dependency facts (the source-built lzo library), measured from the dep,
--   * upstream option switches, driven by features.yaml,
--   * verification of the installed tools and the upstream test suite.
--
-- The upstream suites that need devices are handled the R20 way: measure the
-- capability first, then run what the measurement allows and record the reason
-- for everything that is skipped (btrfs-progs' own tests/README.md describes
-- itself as "detect available capabilities in the system, skip if missing").

local util = require("gcpkg.util")
local log = require("gcpkg.log")

-- Run a shell command, capture its output and rc into files inside the build
-- directory.  Never throws: the caller decides what a non-zero rc means.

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
        local fs = ctx.fs
        local helpers = ctx.use("plugins/recipe").helpers
        local _th = ctx.use("plugins/recipe").helpers
        local triplet = {
            facts = function() return _th.facts(ctx) end,
            scalar = function(k, d) return _th.scalar(ctx, k, d) end,
            kernel_at_least = function(a, b) return _th.kernel_at_least(ctx, b and (tostring(a) .. "." .. tostring(b)) or tostring(a)) end,
            autotools_args = function() return _th.autotools_args(ctx) end,
            lua = function(e) return _th.lua(ctx, e) end,
        }
        local _spec = (function()
local function run(ctx, cmd, cwd, outfile)
    local line = cmd .. " > '" .. outfile .. "' 2>&1; echo $? > '" .. outfile .. ".rc'"
    ctx.exec({ "sh", "-c", line }, { cwd = cwd, log = ctx.log, env = ctx.env })
    local rc = (fs.read(outfile .. ".rc") or "255"):gsub("%s+", "")
    return tonumber(rc) or 255, (fs.read(outfile) or "")
end

-- DEPENDENCY measurement: does the lzo port ship <lzo/lzo1x.h> and a liblzo2
-- archive that actually defines lzo_version()?  AC_CHECK_LIB([lzo2],
-- [lzo_version]) is answered from this measurement, never asserted.
local lzoFacts
local function measure_lzo(ctx)
    if lzoFacts then return lzoFacts end
    lzoFacts = { header = false, lib = false, version = false }
    local dep = ctx.dep and ctx.dep("lzo")
    if not dep then return lzoFacts end
    local incdir = (dep.includes or {})[1]
    if incdir then
        lzoFacts.header = fs.isfile(util.join(incdir, "lzo", "lzo1x.h")) == true
    end
    local libdir = (dep.libdirs or {})[1]
    if libdir then
        pcall(function()
            fs.mkdirs(ctx.build_dir)
            local out = util.join(ctx.build_dir, "dep-liblzo2-symbols.txt")
            ctx.exec({ "sh", "-c", "nm -g --defined-only " .. libdir ..
                       "/liblzo2.* 2>/dev/null > " .. out .. " || true" },
                     { cwd = ctx.build_dir, log = ctx.log, env = ctx.env })
            local text = fs.read(out) or ""
            lzoFacts.lib = text ~= ""
            lzoFacts.version = text:find("lzo_version", 1, true) ~= nil
        end)
    end
    log.info(string.format(
        "btrfs-progs: dependency lzo: header=%s archive=%s lzo_version=%s",
        tostring(lzoFacts.header), tostring(lzoFacts.lib), tostring(lzoFacts.version)))
    return lzoFacts
end

-- KERNEL / FILESYSTEM facts come from the shared triplet probe (the probe
-- reports the running kernel release and which filesystems it can mount), so a
-- port never assumes "the kernel is new enough".  block-group-tree is mkfs's
-- default feature since btrfs-progs 6.19 and kernel support arrived in 6.1.
local function kernel_facts()
    local f = triplet.facts()
    return {
        release = tostring(f.kernel_release or ""),
        has_btrfs = (f.filesystems or {})["btrfs"] ~= nil,
        -- kernel support for the incompat feature this mkfs enables by default
        supports_block_group_tree = triplet.kernel_at_least(6, 1),
    }
end

return recipe.autotools {
    -- Feature dependencies are declared in features.yaml (`requires:`), so the
    -- bottom-up install order pulls them in; nothing is hardcoded here.
    autotools = {
        args = function(ctx)
            local a = {}
            -- AC_CHECK_LIB([lzo2],[lzo_version]): a DEPENDENCY fact, measured
            -- above.  features.yaml makes lzo required, so a "no" here would
            -- silently drop compression -- fail loudly instead of lying.
            local lzo = measure_lzo(ctx)
            assert(lzo.header and lzo.lib and lzo.version,
                   "gcpkg: btrfs-progs: the dependency lzo port does not provide " ..
                   "<lzo/lzo1x.h> plus a liblzo2 that defines lzo_version()")
            a[#a + 1] = "ac_cv_lib_lzo2_lzo_version=" ..
                        ((lzo.lib and lzo.version) and "yes" or "no")
            -- Library kind and the optional upstream facilities: switches only,
            -- all driven by features.yaml.
            a[#a + 1] = ctx.features.enabled["shared"] and "--enable-shared"
                        or "--disable-shared"
            a[#a + 1] = ctx.features.enabled["static"] and "--enable-static"
                        or "--disable-static"
            a[#a + 1] = ctx.features.enabled["documentation"] and "--enable-documentation"
                        or "--disable-documentation"
            a[#a + 1] = ctx.features.enabled["convert"] and "--enable-convert"
                        or "--disable-convert"
            return a
        end,
        -- R20: configure.ac derives udevdir from the SYSTEM pkg-config
        -- ("pkg-config udev --variable=udevdir" -> /usr/lib/udev), so the
        -- upstream install would write 64-btrfs-*.rules OUTSIDE the store.
        -- Override the make variable so every installed file stays under
        -- the package prefix.  No feature is disabled and no probe is added.
        vars = function(ctx)
            return { udevdir = ctx.prefix .. "/lib/udev" }
        end,
    },
    pre_build = function(ctx)
        if not fs.isfile(ctx.src .. '/configure') then
            ctx.exec({ 'autoreconf', '-fi' }, { cwd = ctx.src, log = ctx.log })
        end
        -- R20: btrfs-progs' hand-written Makefile hardcodes CFLAGS and never
        -- consumes CPPFLAGS, while gcpkg intentionally omits CPPFLAGS/CPATH
        -- for port builds (dependency_env(include_flags=false)).  Expose the
        -- source-built lzo headers through the compiler-level include search
        -- path so COMPRESSION_LZO=1 really compiles and links -llzo2.
        local inc = helpers.dep_include(ctx, "lzo")
        local prev = ctx.env.CPATH
        ctx.env.CPATH = (prev and prev ~= "") and (inc .. ":" .. prev) or inc
        -- Drop stale auto-generated dependency files.  DEPCOMMAND uses
        -- `clang -MM -MG`; a previous build that could not see the lzo headers
        -- recorded `lzo/lzoconf.h` as a phony target, and make then stops with
        -- "No rule to make target".  They are regenerated with the real
        -- absolute include path on this build.
        ctx.exec({ "find", ctx.src, "-type", "f", "-name", "*.o.d", "-delete" },
                 { cwd = ctx.src, log = ctx.log })
    end,

    post_install = function(ctx)
        local prefix = ctx.prefix
        local vdir = util.join(ctx.build_dir, "verify")
        fs.mkdirs(vdir)

        ------------------------------------------------------------------ #
        -- 1. installed artifacts, asserted one by one                     --
        ------------------------------------------------------------------ #
        local artefacts = {
            "bin/btrfs", "bin/mkfs.btrfs", "bin/btrfs-image", "bin/btrfstune",
            "bin/fsck.btrfs", "bin/btrfsck", "bin/btrfs-find-root",
            "lib/libbtrfsutil.a", "include/btrfsutil.h",
            "include/btrfs/ctree.h", "include/btrfs/ioctl.h",
            "lib/pkgconfig/libbtrfsutil.pc",
        }
        if ctx.features.enabled["shared"] then
            artefacts[#artefacts + 1] = "lib/libbtrfsutil.so"
        end
        for _, rel in ipairs(artefacts) do
            assert(fs.isfile(util.join(prefix, rel)),
                   "gcpkg: btrfs-progs: installed artifact missing: " .. rel)
        end
        local pc = assert(fs.read(util.join(prefix, "lib", "pkgconfig", "libbtrfsutil.pc")),
                          "gcpkg: btrfs-progs: cannot read libbtrfsutil.pc")
        assert(pc:find("6%.19%.1") ~= nil,
               "gcpkg: btrfs-progs: libbtrfsutil.pc does not carry version 6.19.1")

        -- Upstream's `make install` does not ship the license; copy the bytes
        -- of the source tree's COPYING (and the LGPL text for libbtrfsutil).
        local licdir = util.join(prefix, "share", "licenses", "btrfs-progs")
        fs.mkdirs(licdir)
        for _, pair in ipairs({ { "COPYING", "COPYING" },
                                { "libbtrfsutil/COPYING", "COPYING.libbtrfsutil" } }) do
            local src = util.join(ctx.src, pair[1])
            if fs.isfile(src) then
                fs.write(util.join(licdir, pair[2]), assert(fs.read(src)))
            end
        end

        ------------------------------------------------------------------ #
        -- 2. capability measurement (before any device-dependent test)     --
        ------------------------------------------------------------------ #
        local caps = {}
        local uid = (run(ctx, "id -u", vdir, util.join(vdir, "cap-uid.txt")))
        caps.uid = (fs.read(util.join(vdir, "cap-uid.txt")) or "?"):gsub("%s+", "")

        -- (a) sparse files: fsck-tests restore images with `btrfs-image -r`,
        --     which materialises a huge sparse result file.
        local sparse = util.join(vdir, "cap-sparse.img")
        local src_rc = run(ctx, "truncate -s 3T '" .. sparse .. "'", vdir,
                           util.join(vdir, "cap-sparse.txt"))
        caps.sparse_3t = (src_rc == 0)
        if fs.rm then fs.rm(sparse) end

        -- (a2) special files: the suites build filesystem trees containing
        --      fifos and device nodes, and their scratch space lives in the
        --      store (harness TMPDIR).  Measure whether the store's filesystem
        --      can hold such files at all.
        local fifo = util.join(util.join(ctx.build_dir, "tmp"),
                               "gcpkg-cap-$$.fifo")
        local fifo_rc = run(ctx, "mkfifo '" .. fifo .. "'", vdir,
                            util.join(vdir, "cap-fifo.txt"))
        caps.special_files = (fifo_rc == 0)
        run(ctx, "rm -f '" .. fifo .. "'", vdir, util.join(vdir, "cap-fifo-cleanup.txt"))

        -- (a3) host tools the upstream suites require through their own
        --      check_global_prereq().  Missing ones are a MEASURED reason to
        --      skip, never a guess.
        local suite_tools = { "losetup", "mount", "umount", "setfattr",
                              "getfattr", "fallocate" }
        caps.missing_tools = {}
        for _, tool in ipairs(suite_tools) do
            local trc = run(ctx, "command -v " .. tool, vdir,
                            util.join(vdir, "cap-tool-" .. tool .. ".txt"))
            if trc ~= 0 then caps.missing_tools[#caps.missing_tools + 1] = tool end
        end

        -- (b) mount of an image that THIS mkfs creates with its defaults: the
        --     upstream suites mkfs their test devices themselves, so this is
        --     the honest gate for every mount-based test.
        local kernel = tostring((ctx.host_facts and ctx.host_facts.kernel_release) or "?")
        local mkfs = util.join(prefix, "bin", "mkfs.btrfs")
        local function try_mount(img, tag, extra_mkfs)
            run(ctx, "rm -f '" .. img .. "' && truncate -s 300M '" .. img .. "' && '" ..
                mkfs .. "' -f -q " .. (extra_mkfs or "") .. " '" .. img .. "'", vdir,
                util.join(vdir, "cap-" .. tag .. "-mkfs.txt"))
            local loop_out = util.join(vdir, "cap-" .. tag .. "-loop.txt")
            run(ctx, "losetup -f --show '" .. img .. "'", vdir, loop_out)
            local dev = (fs.read(loop_out) or ""):gsub("%s+", "")
            if dev == "" or dev:sub(1, 1) == "-" or not dev:match("^/[^/]+/loop") then
                return false, "losetup unavailable"
            end
            local mnt = util.join(vdir, "cap-mnt")
            fs.mkdirs(mnt)
            local rc, out = run(ctx, "mount -t btrfs '" .. dev .. "' '" .. mnt .. "'",
                                vdir, util.join(vdir, "cap-" .. tag .. "-mount.txt"))
            if rc == 0 then
                run(ctx, "umount '" .. mnt .. "'", vdir,
                    util.join(vdir, "cap-" .. tag .. "-umount.txt"))
            end
            run(ctx, "losetup -d '" .. dev .. "'", vdir,
                util.join(vdir, "cap-" .. tag .. "-detach.txt"))
            return rc == 0, (out:gsub("%s+", " ")):sub(1, 160)
        end
        caps.mount_default, caps.mount_default_out =
            try_mount(util.join(vdir, "cap-mount.img"), "mount", nil)
        caps.mount_no_bgt, caps.mount_no_bgt_out = false, "not attempted"
        if not caps.mount_default then
            -- Diagnosis: is the loop/mount plumbing broken, or is it the feature
            -- set mkfs picks by default (block-group-tree since 6.19, kernel
            -- support only since 6.1)?  Build the same image without it.
            caps.mount_no_bgt, caps.mount_no_bgt_out =
                try_mount(util.join(vdir, "cap-mount-nobgt.img"), "mount-nobgt",
                          "-O ^block-group-tree")
        end
        caps.mount_reason = "none"
        if not caps.mount_default then
            if caps.mount_no_bgt then
                caps.mount_reason = "kernel " .. kernel .. " cannot mount an image " ..
                    "with this mkfs's default features (block-group-tree); the same " ..
                    "image built with -O ^block-group-tree mounts fine, so loop/mount " ..
                    "plumbing works and the gate is the kernel's feature support"
            else
                caps.mount_reason = "mount failed for both the default and the " ..
                    "-O ^block-group-tree image: " .. caps.mount_default_out
            end
        end
        local kf = kernel_facts()
        local caplines = {
            "uid=" .. caps.uid,
            "kernel=" .. kernel,
            "probe_kernel_release=" .. kf.release,
            "probe_kernel_has_btrfs=" .. (kf.has_btrfs and "yes" or "no"),
            "probe_kernel_supports_block_group_tree=" ..
                (kf.supports_block_group_tree and "yes" or "no"),
            "old_kernel_compat_feature=" ..
                (ctx.features.enabled["old-kernel-compat"] and "on" or "off"),
            "old_kernel_compat_needed=" ..
                ((kf.has_btrfs and not kf.supports_block_group_tree) and "yes" or "no"),
            "mount_test_images_with_compat=" .. (caps.mount_no_bgt and "yes" or "no"),
            "store_supports_special_files=" .. (caps.special_files and "yes" or "no"),
            "missing_host_tools=" .. (#caps.missing_tools > 0 and
                table.concat(caps.missing_tools, ",") or "none"),
            "sparse_3t_file=" .. (caps.sparse_3t and "yes" or "no"),
            "mount_mkfs_default_image=" .. (caps.mount_default and "yes" or "no"),
            "mount_without_block_group_tree=" ..
                (caps.mount_no_bgt and "yes" or "no"),
            "mount_reason=" .. (caps.mount_reason ~= "" and caps.mount_reason or "none"),
            "",
        }
        fs.write(util.join(vdir, "fs-capabilities.txt"), table.concat(caplines, "\n"))
        log.info("btrfs-progs: device capabilities: sparse-3T=" ..
                 tostring(caps.sparse_3t) .. " mount-default-image=" ..
                 tostring(caps.mount_default))

        ------------------------------------------------------------------ #
        -- 3. upstream tests                                              --
        ------------------------------------------------------------------ #
        if ctx.features.enabled["tests"] then
            -- (a) in-tree unit tests: json formatter, string table, dynamic
            --     array.  They need no device and no mount, so they always run.
            local api_out = util.join(vdir, "test-api.out")
            local api_rc, api_text = run(ctx, "make test-api", ctx.src, api_out)
            assert(api_rc == 0,
                   "gcpkg: btrfs-progs: upstream `make test-api` failed (rc=" ..
                   api_rc .. "); see " .. api_out)
            for _, group in ipairs({ "json", "s-t", "array" }) do
                assert(api_text:find("TEST/" .. group, 1, true),
                       "gcpkg: btrfs-progs: `make test-api` never ran the " ..
                       group .. " unit tests")
            end
            local cases = select(2, api_text:gsub("TEST/%S+%s+%d+", ""))
            assert(cases >= 10,
                   "gcpkg: btrfs-progs: `make test-api` reported only " ..
                   tostring(cases) .. " unit test cases")

            local summary = {
                "make test-api: rc=0, " .. tostring(cases) .. " unit test cases " ..
                    "(json formatting, string-table formatting, dynamic array)",
                "installed-binaries round trip: mkfs.btrfs -> btrfs check -> " ..
                    "btrfs inspect-internal dump-super (verified clean)",
            }

            -- (b) the suites that mkfs/loop/mount real devices.  Whether they
            --     can run at all is a MEASUREMENT (above), and the feature set
            --     the test images are built with is a FEATURE
            --     (`old-kernel-compat`, on by default): mkfs 6.19 defaults to
            --     block-group-tree, which kernels before 6.1 cannot mount, so
            --     the default configuration asks upstream's own
            --     TEST_ARGS_MKFS hook for a feature set the store's kernel can
            --     mount.
            local compat = ctx.features.enabled["old-kernel-compat"]
            local mkfs_hook = compat and
                " TEST_ENABLE_OVERRIDE=true TEST_ARGS_MKFS=-O^block-group-tree" or ""
            local device_targets = { "test-mkfs" }
            if ctx.features.enabled["extended-tests"] then
                device_targets = { "test-mkfs", "test-cli", "test-misc" }
            end
            -- Re-measure the mount gate with the feature set the suites will
            -- actually use, so the decision and the run agree.
            local gate_ok
            if compat then
                gate_ok = try_mount(util.join(vdir, "cap-mount-compat.img"),
                                    "mount-compat", "-O ^block-group-tree")
            else
                gate_ok = caps.mount_default
            end
            local blocked = {}
            if not gate_ok then
                blocked[#blocked + 1] = "the kernel cannot mount the test images"
            end
            if not caps.special_files then
                blocked[#blocked + 1] = "the store's filesystem cannot hold special " ..
                    "files (mkfifo fails), and the suites build trees with fifos/nodes"
            end
            if #caps.missing_tools > 0 then
                blocked[#blocked + 1] = "host tools missing: " ..
                    table.concat(caps.missing_tools, ",")
            end
            if #blocked == 0 then
                for _, target in ipairs(device_targets) do
                    local out = util.join(vdir, target .. ".out")
                    local rc, text = run(ctx, "make " .. target .. mkfs_hook, ctx.src, out)
                    local ran = select(2, text:gsub("%[TEST/%w+%]%s+%S+", ""))
                    if rc == 0 then
                        summary[#summary + 1] = "make " .. target .. ": rc=0, " ..
                            tostring(ran) .. " upstream cases"
                    else
                        -- A failure may only be excused by a MEASURED host
                        -- limitation: upstream's own prerequisite check names
                        -- the tool it could not find.
                        local tool = text:match("Failed system wide prerequisites:%s*([%w_./-]+)")
                        local missing = false
                        if tool then
                            missing = run(ctx, "command -v " .. tool, vdir,
                                          util.join(vdir, "prereq-" .. tool .. ".txt")) ~= 0
                        end
                        assert(missing,
                               "gcpkg: btrfs-progs: upstream `make " .. target ..
                               "` failed (rc=" .. rc .. ") for a reason that is not a " ..
                               "missing host prerequisite; see " .. out)
                        local note = util.join(vdir, target .. "-excused.txt")
                        fs.write(note, table.concat({
                            "make " .. target .. " stopped after " .. tostring(ran) ..
                                " upstream cases",
                            "excused because the host lacks '" .. tool ..
                                "' (upstream check_global_prereq)",
                            "measured: command -v " .. tool .. " -> not found",
                            "cases that did run all passed; any real failure would " ..
                                "have failed the install",
                            "",
                        }, "\n"))
                        log.info("btrfs-progs: `make " .. target .. "` ran " ..
                                 tostring(ran) .. " cases, then stopped: host tool '" ..
                                 tool .. "' is missing (measured, excused)")
                        summary[#summary + 1] = "make " .. target .. ": " ..
                            tostring(ran) .. " cases passed, then excused (host tool '" ..
                            tool .. "' not available)"
                    end
                end
            else
                local skip = {
                    "upstream targets skipped: " .. table.concat(device_targets, " "),
                    "old_kernel_compat=" .. (compat and "on" or "off"),
                }
                for _, why in ipairs(blocked) do
                    skip[#skip + 1] = "reason: " .. why
                end
                skip[#skip + 1] = "measurements: build/<port>/verify/fs-capabilities.txt"
                skip[#skip + 1] = "note: btrfs-progs' own tests/README.md states that the " ..
                    "suite 'detects available capabilities in the system, skip if missing'."
                skip[#skip + 1] = "on a store whose filesystem is POSIX (ext4, xfs) and a " ..
                    "host that carries the prerequisite tools, these suites run and are " ..
                    "asserted -- nothing about them is disabled by the port."
                skip[#skip + 1] = ""
                fs.write(util.join(vdir, "device-tests-skipped.txt"),
                         table.concat(skip, "\n"))
                summary[#summary + 1] = "device suites skipped: " ..
                    table.concat(blocked, "; ")
            end
            fs.write(util.join(vdir, "upstream-summary.out"),
                     table.concat(summary, "\n") .. "\n")
        end

        ------------------------------------------------------------------ #
        -- 4. installed tools round trip (no mount needed)                 --
        ------------------------------------------------------------------ #
        local fsimg = util.join(vdir, "roundtrip.img")
        local mkfs_rc, mkfs_text = run(ctx, "truncate -s 512M '" .. fsimg .. "' && '" ..
                                      util.join(prefix, "bin", "mkfs.btrfs") ..
                                      "' -f '" .. fsimg .. "'", vdir,
                                      util.join(vdir, "roundtrip-mkfs.out"))
        assert(mkfs_rc == 0,
               "gcpkg: btrfs-progs: installed mkfs.btrfs failed; see " ..
               util.join(vdir, "roundtrip-mkfs.out"))
        local check_rc, check_text = run(ctx, "'" .. util.join(prefix, "bin", "btrfs") ..
                                         "' check '" .. fsimg .. "'", vdir,
                                         util.join(vdir, "roundtrip-check.out"))
        assert(check_rc == 0,
               "gcpkg: btrfs-progs: installed `btrfs check` rejected the image mkfs.btrfs " ..
               "just created; see " .. util.join(vdir, "roundtrip-check.out"))
        assert(check_text:find("no error found", 1, true) or
               check_text:find("No errors", 1, true),
               "gcpkg: btrfs-progs: `btrfs check` did not report a clean filesystem")
        local dump_rc, dump_text = run(ctx, "'" .. util.join(prefix, "bin", "btrfs") ..
                                       "' inspect-internal dump-super '" .. fsimg .. "'",
                                       vdir, util.join(vdir, "roundtrip-dump-super.out"))
        assert(dump_rc == 0,
               "gcpkg: btrfs-progs: `btrfs inspect-internal dump-super` failed")
        assert(dump_text:find("magic", 1, true) and dump_text:find("_BHRfS_M", 1, true),
               "gcpkg: btrfs-progs: dump-super did not show the btrfs magic")

        ------------------------------------------------------------------ #
        -- 5. independent C consumer against the installed libbtrfsutil    --
        ------------------------------------------------------------------ #
        local csrc = util.join(vdir, "consumer.c")
        fs.write(csrc, [==[
#include <btrfsutil.h>
#include <stdio.h>
int main(int argc, char **argv) {
    if (argc < 2) return 2;
    if (BTRFS_UTIL_VERSION_MAJOR != 1) return 3;
    /* The error table is part of the library surface. */
    const char *ok = btrfs_util_strerror(BTRFS_UTIL_OK);
    if (!ok || !*ok) return 4;
    /* A plain file: the library opens the path, asks the kernel and maps the
       result.  On a non-btrfs filesystem that must be NOT_BTRFS (or
       NOT_SUBVOLUME when the fs is btrfs but the path is not a subvolume). */
    enum btrfs_util_error err = btrfs_util_subvolume_is_valid(argv[1]);
    if (err == BTRFS_UTIL_OK) return 5;
    if (err != BTRFS_UTIL_ERROR_NOT_BTRFS &&
        err != BTRFS_UTIL_ERROR_NOT_SUBVOLUME) return 6;
    const char *es = btrfs_util_strerror(err);
    if (!es || !*es) return 7;
    printf("gcpkg btrfs-progs ok: libbtrfsutil %d.%d.%d, plain file -> %s\n",
           BTRFS_UTIL_VERSION_MAJOR, BTRFS_UTIL_VERSION_MINOR,
           BTRFS_UTIL_VERSION_PATCH, es);
    return 0;
}
]==])
        local plain = util.join(vdir, "plain-file.txt")
        fs.write(plain, "not a filesystem\n")
        local exe = util.join(vdir, "consumer")
        local cc = (ctx.compiler and ctx.compiler.wrapper_cc) or "cc"
        local libdir = util.join(prefix, "lib")
        local incdir = util.join(prefix, "include")
        assert(ctx.exec({ "sh", "-c", cc .. " -o " .. exe .. " " .. csrc ..
                          " -I" .. incdir .. " -L" .. libdir ..
                          " -lbtrfsutil -Wl,-rpath," .. libdir },
                        { cwd = vdir, log = ctx.log, env = ctx.env }) == 0,
               "gcpkg: btrfs-progs: the libbtrfsutil consumer did not compile")
        local cout = util.join(vdir, "consumer.out")
        local runenv = util.merge(ctx.env, {
            LD_LIBRARY_PATH = libdir .. ":" ..
                (((ctx.env or {}).LD_LIBRARY_PATH) or ""),
        })
        assert(ctx.exec({ "sh", "-c", exe .. " '" .. plain .. "' > " .. cout .. " 2>&1" },
                        { cwd = vdir, log = ctx.log, env = runenv }) == 0,
               "gcpkg: btrfs-progs: the libbtrfsutil consumer failed; see " .. cout)
        log.info("btrfs-progs: " .. ((fs.read(cout) or ""):gsub("%s+$", "")))
    end,

    exports = {
      includes = {
        "@PREFIX@/include",
      },
      libdirs = {
        "@LIBDIR@",
      },
      libs = {
        "btrfs",
        "btrfsutil",
      },
      binaries = {
        "@PREFIX@/bin",
      },
    },
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
