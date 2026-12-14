local util = require("gcpkg.util")
local common = load_local("../_common.lua")

return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_atom({
        name = "stream",
        lib_name = "lzma_stream",
        cmake_package = "xz_stream",
        cmake_target = "stream",
        pc_name = "liblzma-stream",
        pc_description = "Atomic liblzma stream, block, index, and filter-chain framing layer",
        needs_pthread = true,
        collect_sources = function(_ctx, atomic, src)
            local out = atomic.collect_files(util.join(src, "src", "liblzma", "common"), { "%.c$" })
            out[#out + 1] = util.join(src, "src", "liblzma", "check", "check.c")
            return out
        end,
        defines = {
            "HAVE_ENCODERS", "HAVE_DECODERS", "HAVE_LZIP_DECODER",
            "HAVE_CHECK_CRC32", "HAVE_CHECK_CRC64", "HAVE_CHECK_SHA256",
            "HAVE_MF_HC3", "HAVE_MF_HC4", "HAVE_MF_BT2", "HAVE_MF_BT3", "HAVE_MF_BT4",
            "HAVE_ENCODER_LZMA1", "HAVE_DECODER_LZMA1",
            "HAVE_ENCODER_LZMA2", "HAVE_DECODER_LZMA2",
            "HAVE_ENCODER_DELTA", "HAVE_DECODER_DELTA",
            "HAVE_ENCODER_X86", "HAVE_DECODER_X86",
            "HAVE_ENCODER_ARM", "HAVE_DECODER_ARM",
            "HAVE_ENCODER_ARM64", "HAVE_DECODER_ARM64",
            "HAVE_ENCODER_ARMTHUMB", "HAVE_DECODER_ARMTHUMB",
            "HAVE_ENCODER_POWERPC", "HAVE_DECODER_POWERPC",
            "HAVE_ENCODER_RISCV", "HAVE_DECODER_RISCV",
            "HAVE_ENCODER_IA64", "HAVE_DECODER_IA64",
            "HAVE_ENCODER_SPARC", "HAVE_DECODER_SPARC",
        },
        deps = {
            { id = "ports/xz--tukaani-project/common",       lib = "lzma_common",       cmake_package = "xz_common",       cmake_target = "LibLZMA::common",       pc_name = "liblzma-common" },
            { id = "ports/xz--tukaani-project/check-crc32",  lib = "lzma_check_crc32",  cmake_package = "xz_check_crc32",  cmake_target = "LibLZMA::check_crc32",  pc_name = "liblzma-check-crc32" },
            { id = "ports/xz--tukaani-project/check-crc64",  lib = "lzma_check_crc64",  cmake_package = "xz_check_crc64",  cmake_target = "LibLZMA::check_crc64",  pc_name = "liblzma-check-crc64" },
            { id = "ports/xz--tukaani-project/check-sha256", lib = "lzma_check_sha256", cmake_package = "xz_check_sha256", cmake_target = "LibLZMA::check_sha256", pc_name = "liblzma-check-sha256" },
            { id = "ports/xz--tukaani-project/lzma2",        lib = "lzma_lzma2",        cmake_package = "xz_lzma2",        cmake_target = "LibLZMA::lzma2",        pc_name = "liblzma-lzma2" },
            { id = "ports/xz--tukaani-project/delta",        lib = "lzma_delta",        cmake_package = "xz_delta",        cmake_target = "LibLZMA::delta",        pc_name = "liblzma-delta" },
            { id = "ports/xz--tukaani-project/bcj-x86",      lib = "lzma_bcj_x86",      cmake_package = "xz_bcj_x86",      cmake_target = "LibLZMA::bcj_x86",      pc_name = "liblzma-bcj-x86" },
            { id = "ports/xz--tukaani-project/bcj-arm",      lib = "lzma_bcj_arm",      cmake_package = "xz_bcj_arm",      cmake_target = "LibLZMA::bcj_arm",      pc_name = "liblzma-bcj-arm" },
            { id = "ports/xz--tukaani-project/bcj-arm64",    lib = "lzma_bcj_arm64",    cmake_package = "xz_bcj_arm64",    cmake_target = "LibLZMA::bcj_arm64",    pc_name = "liblzma-bcj-arm64" },
            { id = "ports/xz--tukaani-project/bcj-armthumb", lib = "lzma_bcj_armthumb", cmake_package = "xz_bcj_armthumb", cmake_target = "LibLZMA::bcj_armthumb", pc_name = "liblzma-bcj-armthumb" },
            { id = "ports/xz--tukaani-project/bcj-powerpc",  lib = "lzma_bcj_powerpc",  cmake_package = "xz_bcj_powerpc",  cmake_target = "LibLZMA::bcj_powerpc",  pc_name = "liblzma-bcj-powerpc" },
            { id = "ports/xz--tukaani-project/bcj-riscv",    lib = "lzma_bcj_riscv",    cmake_package = "xz_bcj_riscv",    cmake_target = "LibLZMA::bcj_riscv",    pc_name = "liblzma-bcj-riscv" },
            { id = "ports/xz--tukaani-project/bcj-ia64",     lib = "lzma_bcj_ia64",     cmake_package = "xz_bcj_ia64",     cmake_target = "LibLZMA::bcj_ia64",     pc_name = "liblzma-bcj-ia64" },
            { id = "ports/xz--tukaani-project/bcj-sparc",    lib = "lzma_bcj_sparc",    cmake_package = "xz_bcj_sparc",    cmake_target = "LibLZMA::bcj_sparc",    pc_name = "liblzma-bcj-sparc" },
        },
    }),
}
