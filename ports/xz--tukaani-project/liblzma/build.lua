-- Thin Assembly Port for `ports/xz--tukaani-project/liblzma`
-- Merges all 19 pre-built liblzma functional atoms with ZERO C recompilation and ZERO upstream CMakeLists.txt!
local util = require("gcpkg.util")
local common = load_local("../_common.lua")

return {
    build = function(ctx)
        if ctx.mode and ctx.mode ~= "source" then
            if ctx.mode_def and type(ctx.mode_def.channel) == "table" and ctx.mode_def.channel.provider then
                local ch = ctx.use(ctx.mode_def.channel.provider)
                local installFn = ch.install or ch.install_pkg
                return installFn(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
            end
            error("E_CHANNEL_UNCONFIGURED: mode '" .. tostring(ctx.mode) .. "' has no declared channel.provider")
        end
        local recipe = ctx.use("plugins/recipe")
        local tc = ctx.use("plugins/toolchain/c-toolchain")
        local atomic = recipe.atomic
        local prof = tc.target_profile(ctx.target_facts)
        local isShared = ctx.active_features and ctx.active_features.shared == true

        local cfgDep = assert(ctx.dep("ports/xz--tukaani-project/config"), "missing ports/xz--tukaani-project/config")
        local cfgInc = (cfgDep.includes and cfgDep.includes[1]) or util.join(cfgDep.prefix, "include")
        local comDep = assert(ctx.dep("ports/xz--tukaani-project/common"), "missing ports/xz--tukaani-project/common")
        local comLib = assert(atomic.find_dep_lib(comDep, { "lzma_common" }), "missing liblzma_common")

        local archives = {}
        for _, sp in ipairs({
            { id = "ports/xz--tukaani-project/check-crc32",  lib = "lzma_check_crc32" },
            { id = "ports/xz--tukaani-project/check-crc64",  lib = "lzma_check_crc64" },
            { id = "ports/xz--tukaani-project/check-sha256", lib = "lzma_check_sha256" },
            { id = "ports/xz--tukaani-project/rangecoder",   lib = "lzma_rangecoder" },
            { id = "ports/xz--tukaani-project/lz",           lib = "lzma_lz" },
            { id = "ports/xz--tukaani-project/lzma-dec",     lib = "lzma_lzma_dec" },
            { id = "ports/xz--tukaani-project/lzma-enc",     lib = "lzma_lzma_enc" },
            { id = "ports/xz--tukaani-project/lzma2",        lib = "lzma_lzma2" },
            { id = "ports/xz--tukaani-project/delta",        lib = "lzma_delta" },
            { id = "ports/xz--tukaani-project/bcj-core",     lib = "lzma_bcj_core" },
            { id = "ports/xz--tukaani-project/bcj-x86",      lib = "lzma_bcj_x86" },
            { id = "ports/xz--tukaani-project/bcj-arm",      lib = "lzma_bcj_arm" },
            { id = "ports/xz--tukaani-project/bcj-arm64",    lib = "lzma_bcj_arm64" },
            { id = "ports/xz--tukaani-project/bcj-armthumb", lib = "lzma_bcj_armthumb" },
            { id = "ports/xz--tukaani-project/bcj-powerpc",  lib = "lzma_bcj_powerpc" },
            { id = "ports/xz--tukaani-project/bcj-riscv",    lib = "lzma_bcj_riscv" },
            { id = "ports/xz--tukaani-project/bcj-ia64",     lib = "lzma_bcj_ia64" },
            { id = "ports/xz--tukaani-project/bcj-sparc",    lib = "lzma_bcj_sparc" },
            { id = "ports/xz--tukaani-project/stream",       lib = "lzma_stream" },
        }) do
            local d = assert(ctx.dep(sp.id), "missing atomic dependency " .. sp.id)
            local arc = assert(atomic.find_dep_lib(d, { sp.lib }, { static_only = true }),
                "missing static archive for " .. sp.id)
            archives[#archives + 1] = arc
        end

        local linkLibs = { comLib }
        local pcLibsPriv = {}
        if prof.os ~= "windows" and prof.os ~= "macos" and prof.os ~= "darwin" then
            linkLibs[#linkLibs + 1] = "pthread"
            pcLibsPriv[#pcLibsPriv + 1] = "-pthread"
        end

        local verInfo = atomic.parse_semver(ctx.version) or { version = ctx.version, major = 5 }
        atomic.assemble_library(ctx, {
            lib_name = "lzma",
            atom_archives = archives,
            shared = isShared,
            version = verInfo.version,
            soversion = tostring(verInfo.major or 5),
            languages = "C",
            link_libs = linkLibs,
            dep_keys = { comDep.key },
            cmake_defines = (isShared and prof.os == "windows") and { CMAKE_WINDOWS_EXPORT_ALL_SYMBOLS = "ON" } or nil,
        })

        return common.export_lib_metadata(ctx, atomic, prof, {
            lib_name = "lzma",
            cmake_package = "LibLZMA",
            cmake_target = "LibLZMA::LibLZMA",
            pc_name = "liblzma",
            pc_file = "liblzma",
            pc_description = "General purpose data compression library (thin-assembled)",
            pc_requires = { "liblzma-config", "liblzma-common" },
            pc_libs_private = pcLibsPriv,
            version = verInfo.version,
            soversion = tostring(verInfo.major or 5),
            shared = isShared,
            static_define = "LZMA_API_STATIC",
            hdr_inc = cfgInc,
            find_deps = {
                { package = "LibLZMAConfig", key = cfgDep.key, target = "LibLZMA::config" },
                { package = "xz_common",     key = comDep.key, target = "LibLZMA::common" },
            },
            link_libraries = { "LibLZMA::config", "LibLZMA::common" },
        })
    end,
}
