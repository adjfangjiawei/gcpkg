local common = load_local("../_common.lua")
return common.atom {
    atom_name = "hpack",
    lib_name = "nghttp2_hpack",
    cmake_package = "nghttp2_hpack",
    cmake_target = "nghttp2::hpack",
    pc_name = "nghttp2_hpack",
    description = "nghttp2 atomic HPACK/Huffman codec and buffer primitives",
}
