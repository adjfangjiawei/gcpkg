-- Unified Lightweight Atomic Build Engine for `ports/openssl/*` (Redline 6 / §7.3).
-- Architecture (ZERO monolithic 600-file crypto compile, ZERO duplicate crypto/packet.c in ssl):
--   L0 `ports/openssl/config`           : runs `perl Configure no-asm ...` ONCE (pure platform facts, 0 C compile),
--                                         renders all `.in`/DER/`buildinf.h`/`progs.{h,c}` and emits `sources.json`
--   L1 Base atoms (10)                  : `crypto-{base,bn,bio,asn1,x509,pem,pkcs,rand,evp,provider}`
--   L1 Per-algorithm-family atoms (12)  : `crypto-{sha,md,hmac,aes,chacha,des,modes,rsa,ec,dh,dsa,kdf}`
--   L2 Thin assembly `ports/openssl/crypto` : compiles ONLY 1 glue file (`providers/defltprov.c`, patched for disabled
--                                         optional algorithms) + thin-assembles all enabled `crypto-*` `.a` atoms
--   L3 `ports/openssl/ssl`              : compiles strictly `ssl/*.c` (filters out `crypto/*`, `ssl3_cbc.c`, `tls_pad.c`)
--   L4 `ports/openssl/cli`              : compiles strictly `apps/*.c` linking `ssl` + `crypto`
--   Root `ports/openssl`                : zero-rebuild umbrella meta port
local util = require("gcpkg.util")
local json = require("gcpkg.json")
local yaml = require("gcpkg.yaml")

local M = {}

local CRYPTO_ATOM_ORDER = {
    "crypto-provider",
    "crypto-evp",
    "crypto-x509",
    "crypto-pkcs",
    "crypto-pem",
    "crypto-asn1",
    "crypto-rsa",
    "crypto-ec",
    "crypto-dh",
    "crypto-dsa",
    "crypto-kdf",
    "crypto-aes",
    "crypto-chacha",
    "crypto-des",
    "crypto-modes",
    "crypto-hmac",
    "crypto-sha",
    "crypto-md",
    "crypto-rand",
    "crypto-bn",
    "crypto-bio",
    "crypto-base",
}

local CRYPTO_BASE_DIRS = {
    async = true, buffer = true, comp = true, conf = true, dso = true,
    encode_decode = true, engine = true, err = true, hashtable = true,
    http = true, lhash = true, objects = true, property = true,
    srp = true, stack = true, store = true, thread = true,
    txt_db = true, ui = true,
}

local function classify_crypto_source(rel)
    rel = tostring(rel):gsub("\\", "/")
    if rel == "providers/defltprov.c" then
        return "_assembly_glue"
    end
    if rel == "ssl/record/methods/ssl3_cbc.c" or rel == "ssl/record/methods/tls_pad.c" then
        return "crypto-provider"
    end
    if rel:match("^crypto/[^/]+%.c$") then
        return "crypto-base"
    end
    local cdir = rel:match("^crypto/([^/]+)/")
    if cdir then
        if CRYPTO_BASE_DIRS[cdir] then return "crypto-base" end
        if cdir == "bn" or cdir == "ffc" then return "crypto-bn" end
        if cdir == "bio" then return "crypto-bio" end
        if cdir == "asn1" then return "crypto-asn1" end
        if cdir == "x509" or cdir == "ocsp" or cdir == "ct" or cdir == "cmp" or cdir == "crmf" or cdir == "ts" then return "crypto-x509" end
        if cdir == "pem" then return "crypto-pem" end
        if cdir == "pkcs7" or cdir == "pkcs12" or cdir == "cms" or cdir == "ess" then return "crypto-pkcs" end
        if cdir == "rand" then return "crypto-rand" end
        if cdir == "evp" or cdir == "hpke" then return "crypto-evp" end
        if cdir == "sha" or cdir == "sm3" or cdir == "ripemd" or cdir == "whrlpool" then return "crypto-sha" end
        if cdir == "md2" or cdir == "md4" or cdir == "md5" or cdir == "mdc2" then return "crypto-md" end
        if cdir == "hmac" or cdir == "cmac" or cdir == "siphash" then return "crypto-hmac" end
        if cdir == "aes" or cdir == "aria" or cdir == "camellia" or cdir == "sm4" or cdir == "seed" then return "crypto-aes" end
        if cdir == "chacha" or cdir == "poly1305" then return "crypto-chacha" end
        if cdir == "des" or cdir == "bf" or cdir == "cast" or cdir == "idea" or cdir == "rc2" or cdir == "rc4" or cdir == "rc5" then return "crypto-des" end
        if cdir == "modes" then return "crypto-modes" end
        if cdir == "rsa" then return "crypto-rsa" end
        if cdir == "ec" or cdir == "sm2" then return "crypto-ec" end
        if cdir == "dh" then return "crypto-dh" end
        if cdir == "dsa" then return "crypto-dsa" end
        if cdir == "kdf" then return "crypto-kdf" end
        error("E_RECIPE_SOURCE_DRIFT: openssl unclassified crypto subdir " .. rel)
    end
    if rel:match("^providers/[^/]+%.c$") or rel:match("^providers/common/") then
        return "crypto-provider"
    end
    local pcat, pfile = rel:match("^providers/implementations/([^/]+)/(.+)$")
    if pcat and pfile then
        if pcat == "rands" then return "crypto-rand" end
        if pcat == "encode_decode" or pcat == "storemgmt" then return "crypto-provider" end
        if pcat == "kdfs" then return "crypto-kdf" end
        if pcat == "asymciphers" then
            if pfile:match("^rsa") then return "crypto-rsa" end
            if pfile:match("^sm2") then return "crypto-ec" end
        elseif pcat == "digests" then
            if pfile == "digestcommon.c" or pfile == "null_prov.c" then return "crypto-provider" end
            if pfile:match("^md") then return "crypto-md" end
            if pfile:match("^sha") or pfile:match("^sm3") or pfile:match("^blake2") or pfile:match("^ripemd") or pfile:match("^wp") then return "crypto-sha" end
        elseif pcat == "macs" then
            if pfile:match("^poly1305") then return "crypto-chacha" end
            return "crypto-hmac"
        elseif pcat == "ciphers" then
            if pfile:match("^ciphercommon") or pfile == "cipher_null.c" or pfile == "cipher_cts.c" then return "crypto-provider" end
            if pfile:match("^cipher_chacha") then return "crypto-chacha" end
            if pfile:match("^cipher_aes") or pfile:match("^cipher_aria") or pfile:match("^cipher_camellia") or pfile:match("^cipher_sm4") or pfile:match("^cipher_seed") then return "crypto-aes" end
            if pfile:match("^cipher_des") or pfile:match("^cipher_tdes") or pfile:match("^cipher_blowfish") or pfile:match("^cipher_cast") or pfile:match("^cipher_idea") or pfile:match("^cipher_rc") then return "crypto-des" end
        elseif pcat == "exchange" then
            if pfile:match("^dh_") then return "crypto-dh" end
            if pfile:match("^ec") then return "crypto-ec" end
            if pfile:match("^kdf_") then return "crypto-kdf" end
        elseif pcat == "kem" then
            if pfile == "kem_util.c" then return "crypto-provider" end
            if pfile:match("^rsa") then return "crypto-rsa" end
            if pfile:match("^ec") then return "crypto-ec" end
        elseif pcat == "keymgmt" then
            if pfile:match("^dh_") then return "crypto-dh" end
            if pfile:match("^dsa_") then return "crypto-dsa" end
            if pfile:match("^ec") then return "crypto-ec" end
            if pfile:match("^rsa_") then return "crypto-rsa" end
            if pfile:match("^kdf_") then return "crypto-kdf" end
            if pfile:match("^mac_") then return "crypto-hmac" end
        elseif pcat == "signature" then
            if pfile:match("^dsa_") then return "crypto-dsa" end
            if pfile:match("^ec") or pfile:match("^ed") or pfile:match("^sm2") then return "crypto-ec" end
            if pfile:match("^rsa_") then return "crypto-rsa" end
            if pfile:match("^mac_") then return "crypto-hmac" end
        end
    end
    error("E_RECIPE_SOURCE_DRIFT: openssl unclassified libcrypto source " .. rel)
end

local function openssl_target_for_profile(prof)
    local osName = tostring((prof and prof.os) or "linux")
    local arch = tostring((prof and prof.arch) or "x86_64")
    if osName == "macos" or osName == "darwin" then
        return (arch == "aarch64" or arch == "arm64") and "darwin64-arm64-cc" or "darwin64-x86_64-cc"
    elseif osName == "windows" then
        if arch == "aarch64" or arch == "arm64" then return "VC-WIN64-ARM"
        elseif arch == "x86" or arch == "i686" then return "VC-WIN32"
        end
        return "VC-WIN64A"
    elseif osName == "android" then
        if arch == "aarch64" or arch == "arm64" then return "android-arm64"
        elseif arch == "armv7" or arch == "arm" then return "android-arm"
        elseif arch == "riscv64" then return "android-riscv64"
        elseif arch == "x86" or arch == "i686" then return "android-x86"
        end
        return "android-x86_64"
    elseif osName == "freebsd" or osName == "openbsd" or osName == "netbsd" then
        if arch == "aarch64" or arch == "arm64" then return "BSD-aarch64"
        elseif arch == "x86_64" or arch == "amd64" then return "BSD-x86_64"
        elseif arch == "riscv64" then return "BSD-riscv64"
        end
        return (tonumber(prof and prof.bits) == 32) and "BSD-generic32" or "BSD-generic64"
    else
        if arch == "aarch64" or arch == "arm64" then return "linux-aarch64"
        elseif arch == "riscv64" then return "linux64-riscv64"
        elseif arch == "ppc64le" then return "linux-ppc64le"
        elseif arch == "ppc64" then return "linux-ppc64"
        elseif arch == "loongarch64" then return "linux64-loongarch64"
        elseif arch == "s390x" then return "linux64-s390x"
        elseif arch == "armv7" or arch == "arm" then return "linux-armv4"
        elseif arch == "x86" or arch == "i686" then return "linux-x86"
        end
        return "linux-x86_64"
    end
end

local function resolve_source_inputs(ctx)
    if ctx.mode ~= "source" then return nil end
    return ctx.use("plugins/recipe").resolve_inputs(ctx)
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

local function common_defines(ctx, fs, atomic, prof)
    local pmRaw = yaml.parse(assert(fs.read(util.join(ctx.port_dir, "..", "platform_macros.yaml")))) or {}
    local resolvedPm = atomic.resolve_platform_macros(pmRaw.macros or {}, prof)
    local endianMacro = (resolvedPm.B_ENDIAN == 1 or prof.endian == "big") and "B_ENDIAN" or "L_ENDIAN"
    local osslFinalPrefix = (ctx.final_prefix or ctx.logical_prefix or "/opt/openssl"):gsub("\\", "/")
    return {
        "OPENSSL_BUILDING_OPENSSL",
        "OPENSSL_NO_ASM",
        "OPENSSL_PIC",
        endianMacro,
        'OPENSSLDIR="' .. osslFinalPrefix .. '/ssl"',
        'ENGINESDIR="' .. osslFinalPrefix .. '/lib/engines-3"',
        'MODULESDIR="' .. osslFinalPrefix .. '/lib/ossl-modules"',
    }
end

local function common_inc_dirs(genTree, srcDir, extra)
    local dirs = {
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
    }
    for _, d in ipairs(extra or {}) do dirs[#dirs + 1] = d end
    return util.uniq(dirs)
end

local function resolve_rel_path(fs, genTree, srcDir, rel, label)
    local genCand = util.join(genTree, rel)
    if fs.isfile(genCand) then return genCand end
    local srcCand = util.join(srcDir, rel)
    if fs.isfile(srcCand) then return srcCand end
    error("openssl/" .. tostring(label) .. ": missing source file " .. tostring(rel))
end

function M.config()
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            local fs = ctx.fs
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or "3.4.1")
            atomic.check_version_range(ctx.name, ver, "3.0.0", "3.99.99")
            local perlBin = resolve_perl_bin(ctx)
            local srcDir = recipe.acquire_source(ctx)

            local osslTarget = openssl_target_for_profile(prof)
            local ccDesc = (type(tc.compiler) == "function" and tc.compiler("cc") or "cc") .. " -O2"
            local cfgFinalPrefix = ctx.final_prefix or ctx.logical_prefix or "/opt/openssl"
            ctx.exec({
                perlBin, "Configure", osslTarget,
                "no-asm", "no-tests", "no-docs", "no-shared", "no-module",
                "no-dso", "no-legacy", "no-engine", "no-comp", "no-zlib",
                "--prefix=" .. cfgFinalPrefix, "--openssldir=" .. util.join(cfgFinalPrefix, "ssl"),
            }, { cwd = srcDir, log = ctx.log })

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

my ($src_dir, $inc_out, $gen_out, $platform, $compiler_desc) = @ARGV;
$compiler_desc ||= "cc -O2";
my $ui = \%unified_info;
my $gen = $ui->{generate} || {};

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

{
    make_path("crypto");
    open(my $fh, ">", "crypto/buildinf.h") or die "buildinf.h: $!";
    open(my $pipe, "-|", $^X, "util/mkbuildinf.pl", $compiler_desc, $platform) or die "mkbuildinf.pl: $!";
    while (<$pipe>) { print $fh $_; }
    close($pipe) or die "mkbuildinf.pl failed";
    close($fh);
    push @generated_files, "crypto/buildinf.h";
}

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

{
    make_path("apps");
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

            ctx.exec({ perlBin, "-I" .. srcDir, genScript, srcDir, incOutDir, genOutDir, osslTarget, ccDesc }, {
                cwd = srcDir, log = ctx.log,
            })

            assert(fs.isfile(util.join(incOutDir, "openssl", "configuration.h")), "openssl/config: missing configuration.h")
            assert(fs.isfile(util.join(incOutDir, "openssl", "opensslv.h")), "openssl/config: missing opensslv.h")
            assert(fs.isfile(util.join(genOutDir, "sources.json")), "openssl/config: missing sources.json")

            atomic.write_cmake_config({
                prefix = ctx.prefix, package = "OpenSSLConfigHeaders", target = "OpenSSL::ConfigHeaders",
                version = ver, kind = "INTERFACE", artifact_key = ctx.key,
            })
            atomic.write_pc({
                prefix = ctx.prefix, name = "openssl_config", file = "openssl_config",
                description = "OpenSSL L0 canonical pure-platform configuration headers",
                version = ver, libs = {},
            })
            return {
                includes = { incOutDir }, libdirs = {}, libs = {},
                cmake_package = "OpenSSLConfigHeaders", cmake_target = "OpenSSL::ConfigHeaders", pc_name = "openssl_config",
            }
        end,
    }
end

function M.crypto_atom(spec)
    assert(type(spec) == "table" and spec.atom_name and spec.lib_name, "openssl/_common: missing crypto_atom spec")
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            local fs = ctx.fs
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or "3.4.1")
            atomic.check_version_range(ctx.name, ver, "3.0.0", "3.99.99")

            local cfgDep = assert(ctx.dep("ports/openssl/config"), "missing ports/openssl/config")
            local genRoot = util.join(cfgDep.prefix, "share", "openssl-gen")
            local genTree = util.join(genRoot, "generated")
            local srcMeta = json.decode(assert(fs.read(util.join(genRoot, "sources.json")), "missing openssl sources.json"))
            local srcDir = recipe.acquire_source(ctx)

            local sources = {}
            for _, rel in ipairs(srcMeta.crypto or {}) do
                local owner = classify_crypto_source(rel)
                if owner == spec.atom_name then
                    sources[#sources + 1] = resolve_rel_path(fs, genTree, srcDir, rel, spec.atom_name)
                end
            end
            assert(#sources > 0, "openssl/" .. spec.atom_name .. ": resolved 0 source files")

            fs.mkdirs(util.join(ctx.prefix, "include"))
            atomic.build_atomic_lib(ctx, {
                lib_name = spec.lib_name,
                version = ver,
                shared = false,
                sources = sources,
                include_dirs = common_inc_dirs(genTree, srcDir),
                defines = common_defines(ctx, fs, atomic, prof),
                c_standard = "11",
            })

            local libNames = atomic.shared_lib_names(spec.lib_name, ver, "3", prof.os)
            atomic.write_cmake_config({
                prefix = ctx.prefix,
                package = spec.cmake_package,
                target = spec.cmake_target,
                version = ver,
                kind = "STATIC",
                location = "lib/" .. libNames.static,
                artifact_key = ctx.key,
            })
            atomic.write_pc({
                prefix = ctx.prefix,
                name = spec.pc_name,
                file = spec.pc_name,
                description = spec.description or ("OpenSSL atomic component: " .. spec.atom_name),
                version = ver,
                libs = { "-l" .. spec.lib_name },
            })
            return {
                linkage = "static",
                includes = { util.join(cfgDep.prefix, "include") },
                libdirs = { util.join(ctx.prefix, "lib") },
                libs = { spec.lib_name },
                cmake_package = spec.cmake_package,
                cmake_target = spec.cmake_target,
                pc_name = spec.pc_name,
            }
        end,
    }
end

function M.crypto_assembly()
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
                return ctx.use("plugins/recipe").install_channel(ctx)
            end

            local fs = ctx.fs
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or "3.4.1")
            local maj = ver:match("^(%d+)") or "3"
            local isShared = (ctx.active_features and ctx.active_features.shared == true)
            atomic.check_version_range(ctx.name, ver, "3.0.0", "3.99.99")

            local cfgDep = assert(ctx.dep("ports/openssl/config"), "missing ports/openssl/config")
            local genRoot = util.join(cfgDep.prefix, "share", "openssl-gen")
            local genTree = util.join(genRoot, "generated")
            local srcDir = recipe.acquire_source(ctx)

            -- Compile ONLY the single 1-file provider registration glue (`providers/defltprov.c`)
            -- with optional algorithm exclusion defines if any optional algorithm atom is disabled.
            local glueDefs = common_defines(ctx, fs, atomic, prof)
            local optChecks = {
                { atom = "crypto-des",    no_macro = "OPENSSL_NO_DES" },
                { atom = "crypto-chacha", no_macro = "OPENSSL_NO_CHACHA" },
                { atom = "crypto-dsa",    no_macro = "OPENSSL_NO_DSA" },
                { atom = "crypto-dh",     no_macro = "OPENSSL_NO_DH" },
                { atom = "crypto-md",     no_macro = "OPENSSL_NO_MD5" },
            }
            for _, oc in ipairs(optChecks) do
                if not ctx.dep("ports/openssl/" .. oc.atom) then
                    glueDefs[#glueDefs + 1] = oc.no_macro
                end
            end

            local glueSrc = resolve_rel_path(fs, genTree, srcDir, "providers/defltprov.c", "crypto-glue")
            local glueWork = util.join(ctx.build_dir, "glue-src", "defltprov.c")
            local patchRules = {}
            if not ctx.dep("ports/openssl/crypto-chacha") then
                patchRules[#patchRules + 1] = {
                    desc = "disable poly1305 provider entry",
                    find = '{ PROV_NAMES_POLY1305, "provider=default", ossl_poly1305_functions },',
                    replace = "/* gcpkg: crypto-chacha disabled */",
                    min_matches = 1,
                    max_matches = 1,
                }
            end
            if #patchRules > 0 then
                atomic.patch_file_anchors(glueSrc, glueWork, patchRules, { port = ctx.name })
                glueSrc = glueWork
            end

            -- Collect prebuilt atomic `.a` archives (ZERO recompilation of any crypto-* atom!)
            local atomLibs = {}
            for _, atomName in ipairs(CRYPTO_ATOM_ORDER) do
                local dm = ctx.dep("ports/openssl/" .. atomName)
                if dm then
                    local libBase = "ossl_" .. atomName:gsub("%-", "_")
                    atomLibs[#atomLibs + 1] = assert(atomic.find_dep_lib(dm, { libBase }, { static_only = true }), "missing archive for " .. atomName)
                end
            end

            local sysLibs = {}
            if prof.os == "windows" then
                sysLibs[#sysLibs + 1] = "ws2_32"
                sysLibs[#sysLibs + 1] = "crypt32"
                sysLibs[#sysLibs + 1] = "advapi32"
            elseif prof.posix and prof.os ~= "macos" then
                sysLibs[#sysLibs + 1] = "pthread"
                sysLibs[#sysLibs + 1] = "dl"
            end

            atomic.assemble_library(ctx, {
                lib_name = "crypto",
                version = ver,
                soversion = maj,
                shared = isShared,
                atom_archives = atomLibs,
                glue_sources = { glueSrc },
                include_dirs = common_inc_dirs(genTree, srcDir),
                defines = glueDefs,
                link_libs = sysLibs,
                dep_keys = {},
            })
            local names = atomic.shared_lib_names("crypto", ver, maj, prof.os)

            -- Install public headers (upstream static + generated from L0 config)
            local incRoot = util.join(ctx.prefix, "include")
            local dstOssl = util.join(incRoot, "openssl")
            fs.mkdirs(dstOssl)
            local srcOssl = util.join(srcDir, "include", "openssl")
            for _, rel in ipairs(fs.walk_files(srcOssl) or {}) do
                if rel:match("%.h$") then
                    local dstF = util.join(dstOssl, rel)
                    fs.mkdirs(util.dirname(dstF))
                    fs.copy(util.join(srcOssl, rel), dstF)
                end
            end
            local cfgOssl = util.join(cfgDep.prefix, "include", "openssl")
            for _, rel in ipairs(fs.walk_files(cfgOssl) or {}) do
                if rel:match("%.h$") then
                    local dstF = util.join(dstOssl, rel)
                    fs.mkdirs(util.dirname(dstF))
                    fs.copy(util.join(cfgOssl, rel), dstF)
                end
            end

            atomic.write_cmake_config({
                prefix = ctx.prefix,
                package = "OpenSSLCrypto",
                target = "OpenSSL::Crypto",
                version = ver,
                kind = isShared and "SHARED" or "STATIC",
                location = "lib/" .. (isShared and names.real or names.static),
                soname = isShared and names.soname or nil,
                link_libraries = sysLibs,
                artifact_key = ctx.key,
            })
            atomic.write_pc({
                prefix = ctx.prefix,
                name = "libcrypto",
                file = "libcrypto",
                description = "OpenSSL cryptography library (thin-assembled from 22 functional atoms)",
                version = ver,
                libs = { "-lcrypto" },
                libs_private = (prof.posix and prof.os ~= "macos") and { "-lpthread", "-ldl" } or {},
            })
            return {
                linkage = isShared and "shared" or "static",
                includes = { incRoot },
                libdirs = { util.join(ctx.prefix, "lib") },
                libs = { "crypto" },
                cmake_package = "OpenSSLCrypto",
                cmake_target = "OpenSSL::Crypto",
                pc_name = "libcrypto",
            }
        end,
    }
end

function M.ssl()
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
                return ctx.use("plugins/recipe").install_channel(ctx)
            end

            local fs = ctx.fs
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or "3.4.1")
            local maj = ver:match("^(%d+)") or "3"
            local isShared = (ctx.active_features and ctx.active_features.shared == true)
            atomic.check_version_range(ctx.name, ver, "3.0.0", "3.99.99")

            local cfgDep = assert(ctx.dep("ports/openssl/config"), "missing ports/openssl/config")
            local cryptoDep = assert(ctx.dep("ports/openssl/crypto"), "missing ports/openssl/crypto")
            local genRoot = util.join(cfgDep.prefix, "share", "openssl-gen")
            local genTree = util.join(genRoot, "generated")
            local srcMeta = json.decode(assert(fs.read(util.join(genRoot, "sources.json")), "missing openssl sources.json"))
            local srcDir = recipe.acquire_source(ctx)

            -- Strictly compile ONLY ssl/*.c: exclude crypto/* and ssl3_cbc.c/tls_pad.c already owned by crypto!
            local sources = {}
            for _, rel in ipairs(srcMeta.ssl or {}) do
                local norm = tostring(rel):gsub("\\", "/")
                if not norm:match("^crypto/")
                    and norm ~= "ssl/record/methods/ssl3_cbc.c"
                    and norm ~= "ssl/record/methods/tls_pad.c"
                then
                    sources[#sources + 1] = resolve_rel_path(fs, genTree, srcDir, norm, "ssl")
                end
            end
            assert(#sources > 0, "openssl/ssl: resolved 0 ssl source files")

            local cryptoLib = assert(atomic.find_dep_lib(cryptoDep, { "crypto" }), "openssl/ssl: missing libcrypto")
            local rpathDeps, findDeps, linkTargets, pcReqs = {}, {}, {}, {}
            if cryptoDep.scope ~= "system" and cryptoDep.key then
                rpathDeps[#rpathDeps + 1] = cryptoDep.key
                findDeps[#findDeps + 1] = {
                    package = cryptoDep.cmake_package or "OpenSSLCrypto",
                    target = cryptoDep.cmake_target or "OpenSSL::Crypto",
                    key = cryptoDep.key,
                }
                linkTargets[#linkTargets + 1] = cryptoDep.cmake_target or "OpenSSL::Crypto"
            else
                linkTargets[#linkTargets + 1] = "crypto"
            end
            pcReqs[#pcReqs + 1] = cryptoDep.pc_name or "libcrypto"

            local sysLibs = {}
            if prof.posix and prof.os ~= "macos" then
                sysLibs[#sysLibs + 1] = "pthread"
                sysLibs[#sysLibs + 1] = "dl"
            elseif prof.os == "windows" then
                sysLibs[#sysLibs + 1] = "ws2_32"
            end

            local sslLinkLibs = { cryptoLib }
            for _, s in ipairs(sysLibs) do sslLinkLibs[#sslLinkLibs + 1] = s end
            atomic.build_atomic_lib(ctx, {
                lib_name = "ssl",
                version = ver,
                soversion = maj,
                shared = isShared,
                sources = sources,
                include_dirs = common_inc_dirs(genTree, srcDir, cryptoDep.includes),
                defines = common_defines(ctx, fs, atomic, prof),
                link_libs = sslLinkLibs,
                dep_keys = rpathDeps,
            })

            local incRoot = util.join(ctx.prefix, "include")
            local dstOssl = util.join(incRoot, "openssl")
            fs.mkdirs(dstOssl)
            for _, h in ipairs({ "ssl.h", "ssl2.h", "ssl3.h", "tls1.h", "dtls1.h", "srtp.h", "quic.h" }) do
                local genH = util.join(cfgDep.prefix, "include", "openssl", h)
                local srcH = util.join(srcDir, "include", "openssl", h)
                if fs.isfile(genH) then
                    fs.copy(genH, util.join(dstOssl, h))
                elseif fs.isfile(srcH) then
                    fs.copy(srcH, util.join(dstOssl, h))
                end
            end

            local libNames = atomic.shared_lib_names("ssl", ver, maj, prof.os)
            for _, s in ipairs(sysLibs) do linkTargets[#linkTargets + 1] = s end
            atomic.write_cmake_config({
                prefix = ctx.prefix,
                package = "OpenSSLSSL",
                target = "OpenSSL::SSL",
                version = ver,
                kind = isShared and "SHARED" or "STATIC",
                location = "lib/" .. (isShared and libNames.real or libNames.static),
                soname = isShared and libNames.soname or nil,
                find_deps = findDeps,
                link_libraries = linkTargets,
                artifact_key = ctx.key,
            })
            atomic.write_pc({
                prefix = ctx.prefix,
                name = "libssl",
                file = "libssl",
                description = "Secure Sockets Layer and cryptography libraries",
                version = ver,
                requires = util.uniq(pcReqs),
                libs = { "-lssl" },
                libs_private = (prof.posix and prof.os ~= "macos") and { "-lpthread", "-ldl" } or {},
            })
            return {
                linkage = isShared and "shared" or "static",
                includes = { incRoot },
                libdirs = { util.join(ctx.prefix, "lib") },
                libs = { "ssl" },
                cmake_package = "OpenSSLSSL",
                cmake_target = "OpenSSL::SSL",
                pc_name = "libssl",
            }
        end,
    }
end

function M.cli()
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            local fs = ctx.fs
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or "3.4.1")
            atomic.check_version_range(ctx.name, ver, "3.0.0", "3.99.99")

            local cfgDep = assert(ctx.dep("ports/openssl/config"), "missing ports/openssl/config")
            local sslDep = assert(ctx.dep("ports/openssl/ssl"), "missing ports/openssl/ssl")
            local cryptoDep = assert(ctx.dep("ports/openssl/crypto"), "missing ports/openssl/crypto")
            local genRoot = util.join(cfgDep.prefix, "share", "openssl-gen")
            local genTree = util.join(genRoot, "generated")
            local srcMeta = json.decode(assert(fs.read(util.join(genRoot, "sources.json")), "missing openssl sources.json"))
            local srcDir = recipe.acquire_source(ctx)

            local sources = {}
            for _, rel in ipairs(srcMeta.cli or {}) do
                sources[#sources + 1] = resolve_rel_path(fs, genTree, srcDir, rel, "cli")
            end
            assert(#sources > 0, "openssl/cli: resolved 0 cli source files")

            local sslLib = assert(atomic.find_dep_lib(sslDep, { "ssl" }), "openssl/cli: missing libssl")
            local cryptoLib = assert(atomic.find_dep_lib(cryptoDep, { "crypto" }), "openssl/cli: missing libcrypto")
            local rpathDeps = {}
            if sslDep.scope ~= "system" and sslDep.key then rpathDeps[#rpathDeps + 1] = sslDep.key end
            if cryptoDep.scope ~= "system" and cryptoDep.key then rpathDeps[#rpathDeps + 1] = cryptoDep.key end

            local cliLinkLibs = { sslLib, cryptoLib }
            if prof.posix and prof.os ~= "macos" then
                cliLinkLibs[#cliLinkLibs + 1] = "pthread"
                cliLinkLibs[#cliLinkLibs + 1] = "dl"
            elseif prof.os == "windows" then
                cliLinkLibs[#cliLinkLibs + 1] = "ws2_32"
                cliLinkLibs[#cliLinkLibs + 1] = "crypt32"
            end

            atomic.build_atomic_exe(ctx, {
                exe_name = "openssl",
                version = ver,
                sources = sources,
                include_dirs = common_inc_dirs(genTree, srcDir, util.concat(sslDep.includes or {}, cryptoDep.includes or {})),
                defines = common_defines(ctx, fs, atomic, prof),
                link_libs = cliLinkLibs,
                dep_keys = rpathDeps,
            })
            return { binaries = { util.join(ctx.prefix, "bin") }, exports_link_artifacts = false }
        end,
    }
end

return M
