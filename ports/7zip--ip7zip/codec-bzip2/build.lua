local common = load_local("../_common.lua")
return common.atom_lib {
    atom_name = "codec-bzip2",
    lib_name = "7z_codec_bzip2",
    languages = "C CXX",
    sources = {
        "C/BwtSort.c",
        "CPP/7zip/Compress/BZip2Crc.cpp",
        "CPP/7zip/Compress/BZip2Decoder.cpp",
        "CPP/7zip/Compress/BZip2Encoder.cpp",
        "CPP/7zip/Compress/BZip2Register.cpp",
    },
}
