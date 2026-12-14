local common = load_local("../_common.lua")
return common.atom_lib {
    atom_name = "codec-ppmd",
    lib_name = "7z_codec_ppmd",
    languages = "CXX",
    sources = {
        "CPP/7zip/Compress/PpmdDecoder.cpp",
        "CPP/7zip/Compress/PpmdEncoder.cpp",
        "CPP/7zip/Compress/PpmdRegister.cpp",
    },
    optional_sources = {
        "CPP/7zip/Compress/PpmdZip.cpp",
    },
}
