-- Unified Lightweight Atomic Build Engine for `ports/openssl/*` (Boundary #48).
-- Architecture:
--   L0 `ports/openssl/config` (runs `perl Configure no-asm ...` ONCE, 0 C compilation, renders all
--      `.h.in` / `der_*.c` / `buildinf.h` / `progs.{h,c}` templates and exports exact `%unified_info`
--      source lists into `share/openssl-gen/sources.json`);
--   L1 `ports/openssl/crypto` (ZERO Perl! Compiles strictly libcrypto's exact C sources via Ninja);
--   L2 `ports/openssl/ssl`    (ZERO Perl! Compiles strictly libssl's ~90 C sources linking crypto);
--   L3 `ports/openssl/cli`    (ZERO Perl! Compiles strictly openssl CLI linking ssl + crypto);
--   Umbrella `ports/openssl`  (pure zero-rebuild meta port).
local util = require("gcpkg.util")
local json = require("gcpkg.json")

local M = {}

local function openssl_target_for_profile(prof)
    local osName = tostring((prof and prof.os) or "linux")
    local arch = tostring((prof and prof.arch) or "x86_64")
    if osName == "macos" or osName == "darwin" then
        return (arch == "aarch64" or arch == "arm64") and "darwin64-arm64-cc" or "darwin64-x86_64-cc"
    elseif osName == "windows" then
        return (arch == "aarch64" or arch == "arm64") and "VC-WIN64-ARM" or "VC-WIN64A"
    elseif osName == "freebsd" then
        return (arch == "aarch64" or arch == "arm64") and "BSD-aarch64" or "BSD-x86_64"
    else
        if arch == "aarch64" or arch == "arm64" then return "linux-aarch64"
        elseif arch == "riscv64" then return "linux64-riscv64"
        elseif arch == "ppc64le" then return "linux-ppc64le"
        elseif arch == "x86" or arch == "i686" then return "linux-x86"
        end
        return "linux-x86_64"
    end
end

local function resolve_perl_bin(ctx)
    local pDep = ctx.dep("ports/perl")
    if pDep and type(pDep.bin_map) == "table" and pDep.bin_map.perl then
        return pDep.bin_map.perl
    end
    if pDep and pDep.prefix then
        for _, n in ipairs({ "perl", "perl.exe" }) do
            local cand = util.join(pDep.prefix, "bin", n)
            if ctx.fs.isfile(cand) then return cand end
        end
    end
    error("E_HOST_TOOL_FORBIDDEN: perl executable missing from installed ports/perl")
end

function M.config()
    return {
        build = function(ctx)
            local fs = ctx.fs
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local acq = ctx.use("plugins/acquire/source-acquire")
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or "3.4.1")
            local perlBin = resolve_perl_bin(ctx)

            local srcDir = acq.prepare(ctx.mode_def.source, ctx.src_dir, {
                scope = { has = function(_, c) return ctx.has(c) end, use = function(_, c) return ctx.use(c) end },
                cache_dir = ctx.cache_dir, port_dir = ctx.port_dir, log = ctx.log,
                offline = ctx.offline,
            })

            local osslTarget = openssl_target_for_profile(prof)
            ctx.exec({
                perlBin, "Configure", osslTarget,
                "no-asm", "no-tests", "no-docs", "no-shared", "no-module",
                "no-dso", "no-legacy", "no-engine", "no-comp", "no-zlib",
                "--prefix=/opt/openssl", "--openssldir=/etc/ssl",
            }, { cwd = srcDir, log = ctx.log })

            -- Render all template headers/C files and export exact target source lists from `configdata.pm`.
            local genScript = util.join(ctx.build_dir, "gcpkg_ossl_gen.pl")
            local genOutDir = util.join(ctx.prefix, "share", "openssl-gen")
            local incOutDir = util.join(ctx.prefix, "include")
            fs.mkdirs(genOutDir)
            fs.mkdirs(incOutDir)

            fs.write(genScript, [[
use strict;
use warnings;
use File::Basename qw(dirname);
use File::Path qw(make_path);
use File::Copy qw(copy);
use JSON::PP qw(encode_json);
use configdata;

my ($src_dir, $inc_out, $gen_out, $platform) = @ARGV;
my $ui = \%unified_info;
my $gen = $ui->{generate} || {};

sub run_dofile {
    my ($tmpl, $dst) = @_;
    make_path(dirname($dst));
    my $rc = system($^X, "-I.", "-Mconfigdata", "util/dofile.pl", "-oMakefile", $tmpl);
    die "dofile failed for $tmpl" if $rc != 0;
}

# 1. Render every .in template needed for headers, providers DER, and crypto params
my @generated_files;
for my $out (sort keys %$gen) {
    next if $out =~ /^(test|fuzz|doc|util|exporters)/;
    next unless $out =~ /\.(h|c)$/;
    my $args = $gen->{$out} || [];
    my $first = $args->[0] // '';
    if ($first =~ /\.in$/) {
        make_path(dirname($out));
        open(my $fh, ">", $out) or die "cannot open $out: $!";
        open(my $pipe, "-|", $^X, "-I.", "-Iutil/perl", "-Iproviders/common/der", "-Mconfigdata", "-Moids_to_c", "-MOpenSSL::paramnames", "util/dofile.pl", "-oMakefile", @$args)
            or die "dofile pipe failed for $out: $!";
        while (<$pipe>) { print $fh $_; }
        close($pipe) or die "dofile failed for $out";
        close($fh);
        push @generated_files, $out;
    }
}

# 2. Generate crypto/buildinf.h
{
    make_path("crypto");
    open(my $fh, ">", "crypto/buildinf.h") or die "buildinf.h: $!";
    open(my $pipe, "-|", $^X, "util/mkbuildinf.pl", "clang -O2", $platform) or die "mkbuildinf.pl: $!";
    while (<$pipe>) { print $fh $_; }
    close($pipe) or die "mkbuildinf.pl failed";
    close($fh);
    push @generated_files, "crypto/buildinf.h";
}

# 3. Collect exact source lists for libcrypto, libssl, and apps/openssl (+ apps/libapps.a)
sub collect_sources {
    my (@roots) = @_;
    my $s = $ui->{sources} || {};
    my @q = @roots;
    my (%seen, %seen_c, @out);
    while (@q) {
        my $x = shift @q;
        next if $seen{$x}++;
        for my $dep (@{ $s->{$x} || [] }) {
            if ($dep =~ /\.c$/) {
                push @out, $dep unless $seen_c{$dep}++;
            } elsif ($s->{$dep}) {
                push @q, $dep;
            }
        }
    }
    return \@out;
}

my $crypto_srcs = collect_sources("libcrypto");
my $ssl_srcs    = collect_sources("libssl");
my $cli_srcs    = collect_sources("apps/openssl", "apps/libapps.a");

# 4. Generate apps/progs.h and apps/progs.c
{
    make_path("apps");
    my @app_srcs = grep { m{^apps/[^/]+\.c$} && $_ ne "apps/progs.c" } @$cli_srcs;
    for my $pair (["-H", "apps/progs.h"], ["-C", "apps/progs.c"]) {
        my ($flag, $out) = @$pair;
        open(my $fh, ">", $out) or die "$out: $!";
        open(my $pipe, "-|", $^X, "-I.", "-Mconfigdata", "apps/progs.pl", $flag, "apps/openssl")
            or die "progs.pl $flag failed: $!";
        while (<$pipe>) { print $fh $_; }
        close($pipe) or die "progs.pl $flag failed";
        close($fh);
        push @generated_files, $out;
    }
}

# 5. Copy generated public headers into $inc_out and all generated files into $gen_out/generated/
push @generated_files, "include/openssl/configuration.h" if -f "include/openssl/configuration.h";
for my $rel (@generated_files) {
    my $dst_gen = "$gen_out/generated/$rel";
    make_path(dirname($dst_gen));
    copy($rel, $dst_gen) or die "copy $rel -> $dst_gen failed: $!";
    if ($rel =~ m{^include/(.+)$}) {
        my $dst_inc = "$inc_out/$1";
        make_path(dirname($dst_inc));
        copy($rel, $dst_inc) or die "copy $rel -> $dst_inc failed: $!";
    }
}

open(my $jf, ">", "$gen_out/sources.json") or die "sources.json: $!";
print $jf encode_json({
    platform  => $platform,
    crypto    => $crypto_srcs,
    ssl       => $ssl_srcs,
    cli       => $cli_srcs,
    generated => \@generated_files,
});
close($jf);
]])

            ctx.exec({ perlBin, "-I" .. srcDir, genScript, srcDir, incOutDir, genOutDir, osslTarget }, {
                cwd = srcDir, log = ctx.log,
            })

            assert(fs.isfile(util.join(incOutDir, "openssl", "configuration.h")), "openssl/config: missing configuration.h")
            assert(fs.isfile(util.join(incOutDir, "openssl", "opensslv.h")), "openssl/config: missing opensslv.h")
            assert(fs.isfile(util.join(genOutDir, "sources.json")), "openssl/config: missing sources.json")

            atomic.write_cmake_config({
                prefix = ctx.prefix, package = "OpenSSLConfigHeaders", target = "OpenSSL::ConfigHeaders",
                version = ver, kind = "INTERFACE",
            })
            atomic.write_pc({
                prefix = ctx.prefix, name = "openssl_config", description = "OpenSSL canonical configuration headers",
                version = ver, libs = {},
            })
            return {
                includes = { incOutDir }, libdirs = {}, libs = {},
                cmake_package = "OpenSSLConfigHeaders", cmake_target = "OpenSSL::ConfigHeaders", pc_name = "openssl_config",
            }
        end,
    }
end

function M.component(spec)
    assert(type(spec) == "table" and spec.lib_name, "openssl/_common.lua: missing lib_name")
    return {
        build = function(ctx)
            if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
                local ch = ctx.use(ctx.mode_def.channel.provider)
                local fn = ch.install or ch.install_pkg
                return fn(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
            end

            local fs = ctx.fs
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local acq = ctx.use("plugins/acquire/source-acquire")
            local cmakeSys = ctx.use("plugins/systems/cmake")
            local prof = tc.target_profile(ctx.target_facts)

            local ver = tostring(ctx.version or "3.4.1")
            local maj = ver:match("^(%d+)") or "3"
            local cfgDep = assert(ctx.dep("ports/openssl/config"), "missing ports/openssl/config")
            local genRoot = util.join(cfgDep.prefix, "share", "openssl-gen")
            local genTree = util.join(genRoot, "generated")
            local srcMeta = json.decode(assert(fs.read(util.join(genRoot, "sources.json")), "missing openssl sources.json"))

            local srcDir = acq.prepare(ctx.mode_def.source, ctx.src_dir, {
                scope = { has = function(_, c) return ctx.has(c) end, use = function(_, c) return ctx.use(c) end },
                cache_dir = ctx.cache_dir, port_dir = ctx.port_dir, log = ctx.log,
                offline = ctx.offline,
            })

            local tcEnv = tc.build_env(ctx)
            ctx.env = util.merge(ctx.env or {}, tcEnv, { PATH = (ctx.env and ctx.env.PATH) or tcEnv.PATH })

            -- Resolve exact C sources from `config`'s `%unified_info` (generated files from `genTree`, upstream from `srcDir`).
            local relList = assert(srcMeta[spec.target_key or spec.lib_name],
                "openssl: missing source list for " .. tostring(spec.target_key or spec.lib_name))
            local sources = {}
            for _, rel in ipairs(relList) do
                local genCand = util.join(genTree, rel)
                local srcCand = util.join(srcDir, rel)
                if fs.isfile(genCand) then
                    sources[#sources + 1] = genCand
                elseif fs.isfile(srcCand) then
                    sources[#sources + 1] = srcCand
                else
                    error("openssl/" .. spec.lib_name .. ": missing source file " .. tostring(rel))
                end
            end

            local depIncs, depLibDirs, depLibs, depKeys, findDeps, pcReqs = {}, {}, {}, {}, {}, {}
            for _, dm in ipairs(ctx.deps() or {}) do
                if dm.exports_link_artifacts ~= false then
                    for _, d in ipairs(dm.includes or {}) do depIncs[#depIncs + 1] = d end
                    for _, d in ipairs(dm.libdirs or {}) do depLibDirs[#depLibDirs + 1] = d end
                    for _, l in ipairs(dm.libs or {}) do depLibs[#depLibs + 1] = l end
                    if dm.key then depKeys[#depKeys + 1] = dm.key end
                    if dm.cmake_package and dm.cmake_target and dm.key then
                        findDeps[#findDeps + 1] = { package = dm.cmake_package, target = dm.cmake_target, key = dm.key }
                    end
                    if dm.pc_name then pcReqs[#pcReqs + 1] = dm.pc_name end
                end
            end

            local isShared = (ctx.active_features and ctx.active_features.shared == true)
            local isExe = (spec.kind == "executable")
            local rpathCmake = table.concat(atomic.rpath_for_deps(prof, depKeys), ";")

            local incDirs = util.uniq(util.concat({
                util.join(genTree, "include"),
                util.join(genTree, "providers", "common", "include"),
                util.join(genTree, "crypto"),
                util.join(genTree, "apps"),
                genTree,
                util.join(srcDir, "include"),
                util.join(srcDir, "providers", "common", "include"),
                util.join(srcDir, "providers", "implementations", "include"),
                util.join(srcDir, "providers", "fips", "include"),
                util.join(srcDir, "apps", "include"),
                util.join(srcDir, "apps"),
                util.join(srcDir, "crypto"),
                util.join(srcDir, "ssl"),
                srcDir,
            }, depIncs))

            local cmakeWork = util.join(ctx.build_dir, "atomic-cmake")
            local cmakeBuild = util.join(ctx.build_dir, "atomic-build")
            fs.mkdirs(cmakeWork)
            fs.mkdirs(cmakeBuild)

            local function esc(p) return tostring(p):gsub("\\", "/") end
            local srcLines, incLines, ldLines, libLines = {}, {}, {}, {}
            for _, s in ipairs(sources) do srcLines[#srcLines + 1] = '  "' .. esc(s) .. '"' end
            for _, d in ipairs(incDirs) do incLines[#incLines + 1] = '  "' .. esc(d) .. '"' end
            for _, d in ipairs(util.uniq(depLibDirs)) do ldLines[#ldLines + 1] = '  "' .. esc(d) .. '"' end
            for i = #depLibs, 1, -1 do libLines[#libLines + 1] = "  " .. depLibs[i] end
            if prof.posix and prof.os ~= "macos" then
                libLines[#libLines + 1] = "  pthread"
                libLines[#libLines + 1] = "  dl"
            end

            local cm = {
                "cmake_minimum_required(VERSION 3.20)",
                string.format("project(openssl_%s VERSION %s LANGUAGES C)", spec.lib_name, ver),
                "set(CMAKE_C_STANDARD 11)",
                "set(CMAKE_POSITION_INDEPENDENT_CODE ON)",
                "set(CMAKE_INSTALL_RPATH_USE_LINK_PATH OFF)",
                "set(CMAKE_BUILD_RPATH_USE_ORIGIN ON)",
            }
            if isExe then
                cm[#cm + 1] = "add_executable(" .. spec.lib_name .. "\n" .. table.concat(srcLines, "\n") .. "\n)"
                cm[#cm + 1] = 'set_target_properties(' .. spec.lib_name .. ' PROPERTIES INSTALL_RPATH "' .. rpathCmake .. '")'
            else
                cm[#cm + 1] = "add_library(" .. spec.lib_name .. " " .. (isShared and "SHARED" or "STATIC") .. "\n" .. table.concat(srcLines, "\n") .. "\n)"
                cm[#cm + 1] = string.format('set_target_properties(%s PROPERTIES VERSION "%s" SOVERSION "%s" INSTALL_RPATH "%s")', spec.lib_name, ver, maj, rpathCmake)
            end
            cm[#cm + 1] = "target_include_directories(" .. spec.lib_name .. " PRIVATE\n" .. table.concat(incLines, "\n") .. "\n)"
            cm[#cm + 1] = 'target_compile_definitions(' .. spec.lib_name .. ' PRIVATE OPENSSL_BUILDING_OPENSSL OPENSSL_NO_ASM OPENSSL_PIC L_ENDIAN OPENSSLDIR="/etc/ssl" ENGINESDIR="/lib/engines-3" MODULESDIR="/lib/ossl-modules")'
            if #ldLines > 0 then cm[#cm + 1] = "target_link_directories(" .. spec.lib_name .. " PRIVATE\n" .. table.concat(ldLines, "\n") .. "\n)" end
            if #libLines > 0 then cm[#cm + 1] = "target_link_libraries(" .. spec.lib_name .. " PRIVATE\n" .. table.concat(libLines, "\n") .. "\n)" end
            if isExe then
                cm[#cm + 1] = "install(TARGETS " .. spec.lib_name .. " RUNTIME DESTINATION bin)"
            else
                cm[#cm + 1] = "install(TARGETS " .. spec.lib_name .. " ARCHIVE DESTINATION lib LIBRARY DESTINATION lib RUNTIME DESTINATION bin)"
            end
            fs.write(util.join(cmakeWork, "CMakeLists.txt"), table.concat(cm, "\n") .. "\n")

            cmakeSys.all({
                src = cmakeWork, build_dir = cmakeBuild, prefix = ctx.prefix,
                exec = ctx.exec, ctx_dep = ctx.dep, host_facts = ctx.host_facts,
                profile = prof, env = ctx.env, log = ctx.log, jobs = ctx.jobs,
                defines = { CMAKE_BUILD_TYPE = "Release", BUILD_SHARED_LIBS = isShared and "ON" or "OFF" },
            })

            if isExe then
                return { binaries = { util.join(ctx.prefix, "bin") }, exports_link_artifacts = false }
            end

            -- Install public headers (upstream static `.h` + generated `.h` from `config` so single `-I` works cleanly!)
            local incRoot = util.join(ctx.prefix, "include")
            for _, hdr in ipairs(spec.install_headers or {}) do
                local s = util.join(srcDir, hdr.src)
                local d = util.join(incRoot, hdr.dst)
                if fs.isdir(s) then
                    fs.mkdirs(d)
                    for _, rel in ipairs(fs.walk_files(s) or {}) do
                        if rel:match("%.h$") then
                            local dstF = util.join(d, rel)
                            fs.mkdirs(util.dirname(dstF))
                            fs.copy(util.join(s, rel), dstF)
                        end
                    end
                elseif fs.isfile(s) then
                    fs.mkdirs(util.dirname(d)); fs.copy(s, d)
                end
            end
            local cfgOsslInc = util.join(cfgDep.prefix, "include", "openssl")
            if spec.lib_name == "crypto" and fs.isdir(cfgOsslInc) then
                fs.mkdirs(util.join(incRoot, "openssl"))
                for _, rel in ipairs(fs.walk_files(cfgOsslInc) or {}) do
                    if rel:match("%.h$") then
                        local dstF = util.join(incRoot, "openssl", rel)
                        fs.mkdirs(util.dirname(dstF))
                        fs.copy(util.join(cfgOsslInc, rel), dstF)
                    end
                end
            elseif spec.lib_name == "ssl" and fs.isfile(util.join(cfgOsslInc, "ssl.h")) then
                fs.mkdirs(util.join(incRoot, "openssl"))
                fs.copy(util.join(cfgOsslInc, "ssl.h"), util.join(incRoot, "openssl", "ssl.h"))
            end

            local libNames = atomic.shared_lib_names(spec.lib_name, ver, maj, prof.os)
            local linkTargets = {}
            for _, fd in ipairs(findDeps) do linkTargets[#linkTargets + 1] = fd.target end
            if prof.posix and prof.os ~= "macos" then
                linkTargets[#linkTargets + 1] = "pthread"
                linkTargets[#linkTargets + 1] = "dl"
            end
            atomic.write_cmake_config({
                prefix = ctx.prefix, package = spec.cmake_package, target = spec.cmake_target,
                version = ver, kind = isShared and "SHARED" or "STATIC",
                location = "lib/" .. (isShared and libNames.real or libNames.static),
                soname = isShared and libNames.soname or nil,
                find_deps = findDeps,
                link_libraries = linkTargets,
            })
            atomic.write_pc({
                prefix = ctx.prefix, name = spec.pc_name,
                description = spec.description or ("OpenSSL " .. spec.lib_name),
                version = ver, requires = util.uniq(pcReqs),
                libs = { "-l" .. spec.lib_name },
                libs_private = (prof.posix and prof.os ~= "macos") and { "-lpthread", "-ldl" } or {},
            })
            return {
                linkage = isShared and "shared" or "static",
                includes = fs.isdir(incRoot) and { incRoot } or {},
                libdirs = { util.join(ctx.prefix, "lib") },
                libs = { spec.lib_name },
                cmake_package = spec.cmake_package,
                cmake_target = spec.cmake_target,
                pc_name = spec.pc_name,
            }
        end,
    }
end

return M
