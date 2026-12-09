-- Unit tests for gcpkg.options and gcpkg.version (zero network, zero compiler).
local root = os.getenv("GCPKG_LUA_ROOT") or "."
package.path = root .. "/?.lua;" .. root .. "/?/init.lua;" .. package.path

gcpkg = { sys = {}, args = {}, version = "unit" }
function gcpkg.sys.getenv() return nil end
function gcpkg.sys.cwd() return "." end

local options = require("gcpkg.options")
local version = require("gcpkg.version")

local function assertf(cond, msg)
    if not cond then error("ASSERTION FAILED: " .. tostring(msg), 0) end
end

--------------------------------------------------------------------------------
-- 1. options.lua: CLI parsing, normalization, precedence, variant_hash, args

local cli = {}
options.add_cli(cli, "*:build_type=Debug")
options.add_cli(cli, "opencv:shared=true")
options.add_cli(cli, "opencv:defines.BUILD_LIST=core,imgproc,dnn")
options.add_cli(cli, "opencv:defines.WITH_EIGEN=ON")
options.add_cli(cli, "ffmpeg:args+=--enable-network")
options.add_cli(cli, "ffmpeg:remove_args+=--disable-network")
options.add_cli(cli, "zlib:version=1.2.13")

assertf(cli["*"].build_type == "Debug", "global build_type")
assertf(cli.opencv.linkage == "shared", "opencv linkage=shared")
assertf(cli.opencv.defines.BUILD_LIST == "core,imgproc,dnn", "opencv BUILD_LIST")
assertf(cli.opencv.defines.WITH_EIGEN == "ON", "opencv WITH_EIGEN")
assertf(cli.ffmpeg.args[1] == "--enable-network", "ffmpeg args")
assertf(cli.ffmpeg.remove_args[1] == "--disable-network", "ffmpeg remove_args")
assertf(cli.zlib.version == "1.2.13", "zlib version")

local projYaml = {
    options = {
        ["*"] = { build_type = "Release", pic = true },
        opencv = {
            shared = false,
            defines = { BUILD_LIST = "core", WITH_CUDA = "OFF" },
        },
    },
    dependencies = {
        fmt = { version = "10.2.1", defines = { FMT_DOC = "OFF" } },
    },
}
local merged = options.from_project(projYaml, nil, cli)
local cv = options.for_port(merged, "opencv")
assertf(cv.build_type == "Debug", "CLI global build_type overrides yaml global")
assertf(cv.pic == true, "global pic inherited")
assertf(cv.linkage == "shared", "CLI shared overrides yaml shared=false")
assertf(cv.defines.BUILD_LIST == "core,imgproc,dnn", "CLI define overrides yaml define")
assertf(cv.defines.WITH_CUDA == "OFF", "yaml define preserved")
assertf(cv.defines.WITH_EIGEN == "ON", "CLI define merged")

local fmtOpt = options.for_port(merged, "fmt")
assertf(fmtOpt.version == "10.2.1", "inline dep version")
assertf(fmtOpt.defines.FMT_DOC == "OFF", "inline dep define")

-- Variant hashing: default/empty -> nil; distinct options -> distinct hashes.
assertf(options.variant_hash({}) == nil, "empty options -> nil variant hash")
assertf(options.variant_hash({ jobs = 4, configure_budget = 60 }) == nil,
        "non-build-affecting options -> nil variant hash")
local h1 = options.variant_hash({ linkage = "shared", defines = { A = "1", B = "2" } })
local h2 = options.variant_hash({ linkage = "shared", defines = { B = "2", A = "1" } })
local h3 = options.variant_hash({ linkage = "static", defines = { A = "1", B = "2" } })
assertf(h1 ~= nil and h1 == h2, "variant hash must be deterministic across key order")
assertf(h1 ~= h3, "distinct options must produce distinct variant hashes")

-- Arg filtering and configure dedup
local baseArgs = { "--enable-static", "--disable-shared", "--disable-network", "--enable-gpl", "--prefix=/tmp" }
local applied = options.apply_args(baseArgs, {
    remove_args = { "--disable-network" },
    args = { "--enable-shared", "--disable-static", "--enable-network" },
})
local deduped = options.dedup_configure_args(applied)
local joined = table.concat(deduped, " ")
assertf(joined:find("--enable-shared", 1, true), "enable-shared kept: " .. joined)
assertf(joined:find("--disable-static", 1, true), "disable-static kept: " .. joined)
assertf(not joined:find("--disable-shared", 1, true), "disable-shared replaced: " .. joined)
assertf(not joined:find("--enable-static", 1, true), "enable-static replaced: " .. joined)
assertf(not joined:find("--disable-network", 1, true), "disable-network removed: " .. joined)
assertf(joined:find("--enable-network", 1, true), "enable-network added: " .. joined)

--------------------------------------------------------------------------------
-- 2. version.lua: templates, auto-derivation, git refs, priority, strict mode

-- Template expansion
assertf(version.expand_template("https://archives.boost.io/release/{version_bare}/source/boost_{version_underscore}.tar.gz", "1.85.0")
        == "https://archives.boost.io/release/1.85.0/source/boost_1_85_0.tar.gz", "boost template")
assertf(version.expand_template("https://example.com/{version_v}/foo-{version_bare}.tar.gz", "1.2.3")
        == "https://example.com/v1.2.3/foo-1.2.3.tar.gz", "v prefix added once")
assertf(version.expand_template("https://example.com/{version_v}/foo-{version_bare}.tar.gz", "v1.2.3")
        == "https://example.com/v1.2.3/foo-1.2.3.tar.gz", "v prefix not doubled")

-- Auto-derivation across real port URL shapes
local cases = {
    { "fmt", "11.2.0", "https://codeload.github.com/fmtlib/fmt/tar.gz/refs/tags/11.2.0",
      "10.2.1", "https://codeload.github.com/fmtlib/fmt/tar.gz/refs/tags/10.2.1" },
    { "zlib", "1.3.1", "https://github.com/madler/zlib/releases/download/v1.3.1/zlib-1.3.1.tar.gz",
      "1.3", "https://github.com/madler/zlib/releases/download/v1.3/zlib-1.3.tar.gz" },
    { "ffmpeg", "9.0.2", "https://codeload.github.com/FFmpeg/FFmpeg/tar.gz/refs/tags/n9.0.2",
      "7.1", "https://codeload.github.com/FFmpeg/FFmpeg/tar.gz/refs/tags/n7.1" },
    { "sdl3", "3.4.20", "https://codeload.github.com/libsdl-org/SDL/tar.gz/refs/tags/release-3.4.20",
      "3.2.8", "https://codeload.github.com/libsdl-org/SDL/tar.gz/refs/tags/release-3.2.8" },
    { "boost", "1.81.0", "https://archives.boost.io/release/1.81.0/source/boost_1_81_0.tar.gz",
      "1.86.0", "https://archives.boost.io/release/1.86.0/source/boost_1_86_0.tar.gz" },
    { "openssl", "3.4.1", "https://github.com/openssl/openssl/releases/download/openssl-3.4.1/openssl-3.4.1.tar.gz",
      "3.3.2", "https://github.com/openssl/openssl/releases/download/openssl-3.3.2/openssl-3.3.2.tar.gz" },
    { "curl", "8.13.0", "https://curl.se/download/curl-8.13.0.tar.gz",
      "8.11.1", "https://curl.se/download/curl-8.11.1.tar.gz" },
}
for _, c in ipairs(cases) do
    local res = version.resolve(c[1], {
        name = c[1], version = c[2],
        source = { url = c[3], sha256 = "deadbeef", strip = 1 },
    }, {}, c[4], {}, {})
    assertf(res.version == c[4], c[1] .. " version mismatch")
    assertf(res.source.url == c[5], c[1] .. " derived url mismatch: got " .. tostring(res.source.url) .. ", expected " .. c[5])
    assertf(res.source.sha256 == nil, c[1] .. " derived url must clear old sha256")
    assertf(res.derived == true and res.origin == "derived", c[1] .. " origin=derived")
end

-- GitHub branch & commit ref resolution
local resBranch = version.resolve("fmt", {
    name = "fmt", version = "11.2.0",
    source = { url = "https://codeload.github.com/fmtlib/fmt/tar.gz/refs/tags/11.2.0" },
}, {}, "branch:master", {}, {})
assertf(resBranch.source.url == "https://codeload.github.com/fmtlib/fmt/tar.gz/refs/heads/master",
        "branch resolution: " .. tostring(resBranch.source.url))

local sha = "0123456789abcdef0123456789abcdef01234567"
local resCommit = version.resolve("fmt", {
    name = "fmt", version = "11.2.0",
    source = { url = "https://codeload.github.com/fmtlib/fmt/tar.gz/refs/tags/11.2.0" },
}, {}, sha, {}, {})
assertf(resCommit.source.url == "https://codeload.github.com/fmtlib/fmt/tar.gz/" .. sha,
        "commit resolution: " .. tostring(resCommit.source.url))

-- Priority: explicit project source beats features.yaml & derivation
local resProj = version.resolve("zlib", {
    name = "zlib", version = "1.3.1",
    source = { url = "https://github.com/madler/zlib/releases/download/v1.3.1/zlib-1.3.1.tar.gz", sha256 = "old" },
}, {
    versions = { ["1.2.13"] = { source = { url = "https://pinned", sha256 = "pinnedsha" } } },
}, "1.2.13", {
    source = { url = "https://my-mirror.internal/zlib-1.2.13.tar.gz" },
}, {})
assertf(resProj.origin == "project" and resProj.source.url == "https://my-mirror.internal/zlib-1.2.13.tar.gz",
        "project source must override features.yaml")
assertf(resProj.source.sha256 == nil, "overridden url clears old sha256")

-- Strict mode rejects undeclared versions
local okStrict = pcall(version.resolve, "zlib", {
    name = "zlib", version = "1.3.1",
    source = { url = "https://github.com/madler/zlib/releases/download/v1.3.1/zlib-1.3.1.tar.gz" },
}, { versions = { ["1.2.13"] = { url = "https://x" } } }, "9.9.9", {}, { strict_versions = true })
assertf(not okStrict, "strict_versions must reject undeclared version")

-- 5. Manifest `options:` schema resolution (CMake/Meson/Autotools/Make/GN/requires)
local fspec = {
    options = {
        use_ssl = { type = "bool", default = false, define = "USE_SSL", requires = { "openssl" }, description = "Enable TLS" },
        mode = { type = "enum", default = "fast", values = { "fast", "small", "debug" }, meson = "opt_mode", flag = "--mode={value}" },
        threads = { type = "bool", default = true, enable = "threads" },
        workers = { type = "int", default = 4, var = "WORKERS" },
        cxx_def = { type = "bool", default = false, defines_cpp = { "MY_EXTRA=1" } },
    },
}
local mDef = options.resolve_manifest(fspec, "demo", {})
assertf(mDef.values.use_ssl == false, "default bool false")
assertf(mDef.defines.USE_SSL == "OFF", "default define OFF")
assertf(mDef.meson_options.opt_mode == "fast", "default meson enum")
assertf(mDef.vars.WORKERS == "4", "default make var")
assertf(#mDef.requires == 0, "inactive requires should not be pulled")
assertf(next(mDef.override_defines) == nil, "no overrides on default resolve")

local po2 = options.normalize_port({ use_ssl = true, mode = "small", threads = false, workers = 16, cxx_def = true })
local mOv = options.resolve_manifest(fspec, "demo", po2)
assertf(mOv.values.use_ssl == true, "overridden bool true")
assertf(mOv.defines.USE_SSL == "ON" and mOv.override_defines.USE_SSL == "ON", "overridden define ON")
assertf(mOv.meson_options.opt_mode == "small" and mOv.override_meson_options.opt_mode == "small", "overridden meson enum")
assertf(mOv.vars.WORKERS == "16" and mOv.override_vars.WORKERS == "16", "overridden make var")
assertf(#mOv.requires == 1 and mOv.requires[1] == "openssl", "enabled option must pull conditional requires")
assertf(#mOv.cpp_defines == 1 and mOv.cpp_defines[1] == "MY_EXTRA=1", "enabled option must emit cpp_defines")
local hasDisableThreads, hasModeSmall = false, false
for _, a in ipairs(mOv.override_args) do
    if a == "--disable-threads" then hasDisableThreads = true end
    if a == "--mode=small" then hasModeSmall = true end
end
assertf(hasDisableThreads, "false enable option must emit --disable-threads")
assertf(hasModeSmall, "enum flag option must emit --mode=small")

-- Invalid enum value must fail loudly
local okBadEnum = pcall(options.resolve_manifest, fspec, "demo", options.normalize_port({ mode = "bogus" }))
assertf(not okBadEnum, "invalid enum value must error")

print("flexibility unit OK (options + manifest + version)")
