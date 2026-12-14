local common = load_local("../_common.lua")
return common.atom {
    atom_name = "session",
    lib_name = "nghttp2_session",
    cmake_package = "nghttp2_session",
    cmake_target = "nghttp2::session",
    pc_name = "nghttp2_session",
    description = "nghttp2 atomic stream state machine, priority queues, and flow control",
}
