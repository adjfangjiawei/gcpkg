local common = load_local("../_common.lua")
return common.atom {
    atom_name = "frame",
    lib_name = "nghttp2_frame",
    cmake_package = "nghttp2_frame",
    cmake_target = "nghttp2::frame",
    pc_name = "nghttp2_frame",
    description = "nghttp2 atomic HTTP/2 framing, HTTP semantics, and RFC 8941 sfparse",
}
