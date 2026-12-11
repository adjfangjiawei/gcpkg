-- tar 1.35 -- unified cross-platform GNU tar tool port supporting source,
-- binary, and OS package manager modes (apt/dnf/pacman/apk/brew/winget/choco/scoop/pkg).
-- Compatible upstream range: GNU tar 1.34..1.35+.
local recipe = require("gcpkg.recipe")
local syspkg = require("gcpkg.syspkg")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

local TAR_URL = "https://ftp.gnu.org/gnu/tar/tar-1.35.tar.xz"
local TAR_SHA = "4d62ff37342ec7aed748535323930c7cf94acf71c3591882b26a7ea50f3edc16"

local TAR_SYSPKGS = {
    apt      = "tar",
    dnf      = "tar",
    pacman   = "tar",
    apk      = "tar",
    zypper   = "tar",
    nix      = "nixpkgs.gnutar",
    brew     = "gnu-tar",
    macports = "gnutar",
    winget   = "GnuWin32.Tar",
    choco    = "gnuwin32-tar.install",
    scoop    = "tar",
    pkg      = "gtar",
    default  = "tar",
}

local function selected_syspkg_mode(on)
    for _, m in ipairs({ "apt", "dnf", "pacman", "apk", "brew", "winget", "choco", "scoop", "pkg" }) do
        if on[m] then return m end
    end
    if on["system"] then return "auto" end
    return nil
end

return recipe.define {
    name = "tar--gnu",
    version = "1.35",
    license = "GPL-3.0-or-later",
    homepage = "https://www.gnu.org/software/tar/",
    description = "GNU tar archiver (unified cross-platform source / binary / system[apt|brew|winget|...] tool port)",
    source = function(o)
        local on = o.features and o.features.enabled or {}
        if on["binary"] or selected_syspkg_mode(on) then
            fs.mkdirs(o.dir)
            return
        end
        local net = require("gcpkg.net")
        local cacheDir = o.cache_dir or util.join(util.dirname(util.dirname(o.dir)), "cache")
        net.prepare({
            url = TAR_URL,
            sha256 = TAR_SHA,
            strip = 1,
        }, o.dir, { cache_dir = cacheDir, log = o.log })
    end,
    dependencies = {},
    build = function(ctx)
        local on = ctx.features and ctx.features.enabled or {}
        local bindir = util.join(ctx.prefix, "bin")
        fs.mkdirs(bindir)

        local sysMgr = selected_syspkg_mode(on)
        if sysMgr then
            local hostTar = nil
            for _, cand in ipairs({ "/usr/bin/tar", "/bin/tar", "/opt/homebrew/bin/gtar", "/usr/local/bin/gtar" }) do
                if fs.isfile(cand) then hostTar = cand; break end
            end
            local res = syspkg.install(sysMgr, TAR_SYSPKGS, {
                exec = ctx.exec,
                log = ctx.log,
                env = ctx.env,
                skip_install = (hostTar ~= nil),
            })
            local effects = util.deepcopy(res.system_effects or {})
            if hostTar then
                ctx.exec({ "ln", "-sf", hostTar, util.join(bindir, "tar") }, { log = ctx.log })
                effects[#effects + 1] = hostTar
            end
            return {
                scope = "system",
                system_effects = effects,
                includes = {}, libdirs = {}, libs = {},
                binaries = { bindir },
            }
        end

        if on["binary"] then
            local srcBin = os.getenv("GCPKG_TAR_BINARY")
            if not srcBin or not fs.isfile(srcBin) then
                for _, dep in ipairs(ctx.all_dependencies or {}) do
                    for _, b in ipairs(dep.binaries or {}) do
                        if fs.isfile(util.join(b, "bsdtar")) then
                            srcBin = util.join(b, "bsdtar")
                            break
                        end
                    end
                end
            end
            if not srcBin or not fs.isfile(srcBin) then
                for _, cand in ipairs({ "/usr/bin/tar", "/bin/tar", "/opt/homebrew/bin/gtar" }) do
                    if fs.isfile(cand) then srcBin = cand; break end
                end
            end
            assert(srcBin and fs.isfile(srcBin), "gcpkg: tar[binary]: no source tar binary found")
            ctx.exec({ "cp", "-fL", srcBin, util.join(bindir, "tar") }, { log = ctx.log })
            ctx.exec({ "chmod", "+x", util.join(bindir, "tar") }, { log = ctx.log })
            return {
                scope = "store",
                includes = {}, libdirs = {}, libs = {},
                binaries = { bindir },
            }
        end

        local autotools = require("gcpkg.build.autotools")
        local env = util.merge(ctx.env or {}, {
            FORCE_UNSAFE_CONFIGURE = "1",
        })
        autotools.all {
            src = ctx.src,
            build_dir = ctx.build_dir,
            prefix = ctx.prefix,
            args = {
                "--disable-nls",
                "--without-selinux",
                "--without-posix-acls",
                "--without-xattrs",
            },
            env = env,
            jobs = ctx.jobs,
            exec = ctx.exec,
            log = ctx.log,
        }
        assert(fs.isfile(util.join(bindir, "tar")), "gcpkg: tar[source]: bin/tar missing after build")
        return {
            scope = "store",
            includes = {}, libdirs = {}, libs = {},
            binaries = { bindir },
        }
    end,
    exports = {
        binaries = { "@PREFIX@/bin" },
    },
}
