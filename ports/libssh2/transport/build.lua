local common = load_local("../_common.lua")
return common.atom {
    atom_name = "transport",
    lib_name = "ssh2_transport",
    cmake_package = "libssh2_transport",
    cmake_target = "libssh2::transport",
    pc_name = "libssh2_transport",
    description = "libssh2 atomic session, packet transport, channel, and compression component",
}
