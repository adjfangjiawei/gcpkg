local common = load_local("../_common.lua")
return common.atom_lib {
    atom_name = "codec-bcj",
    lib_name = "7z_codec_bcj",
    languages = "CXX",
    sources = {
        "CPP/7zip/Compress/Bcj2Coder.cpp",
        "CPP/7zip/Compress/Bcj2Register.cpp",
        "CPP/7zip/Compress/BcjCoder.cpp",
        "CPP/7zip/Compress/BcjRegister.cpp",
        "CPP/7zip/Compress/BranchMisc.cpp",
        "CPP/7zip/Compress/BranchRegister.cpp",
        "CPP/7zip/Compress/ByteSwap.cpp",
        "CPP/7zip/Compress/DeltaFilter.cpp",
    },
}
