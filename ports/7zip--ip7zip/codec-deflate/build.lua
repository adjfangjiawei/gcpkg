local common = load_local("../_common.lua")
return common.atom_lib {
    atom_name = "codec-deflate",
    lib_name = "7z_codec_deflate",
    languages = "C CXX",
    sources = {
        "C/HuffEnc.c",
        "CPP/7zip/Compress/BitlDecoder.cpp",
        "CPP/7zip/Compress/CopyCoder.cpp",
        "CPP/7zip/Compress/CopyRegister.cpp",
        "CPP/7zip/Compress/DeflateDecoder.cpp",
        "CPP/7zip/Compress/DeflateEncoder.cpp",
        "CPP/7zip/Compress/DeflateRegister.cpp",
        "CPP/7zip/Compress/Deflate64Register.cpp",
    },
    optional_sources = {
        "CPP/7zip/Compress/ImplodeDecoder.cpp",
        "CPP/7zip/Compress/ImplodeHuffmanDecoder.cpp",
        "CPP/7zip/Compress/ShrinkDecoder.cpp",
        "CPP/7zip/Compress/LzxDecoder.cpp",
        "CPP/7zip/Compress/QuantumDecoder.cpp",
        "CPP/7zip/Compress/ZDecoder.cpp",
    },
}
