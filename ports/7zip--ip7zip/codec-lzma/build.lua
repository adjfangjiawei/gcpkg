local common = load_local("../_common.lua")
return common.atom_lib {
    atom_name = "codec-lzma",
    lib_name = "7z_codec_lzma",
    languages = "CXX",
    sources = {
        "CPP/7zip/Compress/LzmaDecoder.cpp",
        "CPP/7zip/Compress/LzmaEncoder.cpp",
        "CPP/7zip/Compress/LzmaRegister.cpp",
        "CPP/7zip/Compress/Lzma2Decoder.cpp",
        "CPP/7zip/Compress/Lzma2Encoder.cpp",
        "CPP/7zip/Compress/Lzma2Register.cpp",
        "CPP/7zip/Compress/LzOutWindow.cpp",
    },
    optional_sources = {
        "CPP/7zip/Compress/RangeCoderBit.cpp",
    },
}
