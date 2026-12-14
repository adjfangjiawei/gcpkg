local common = load_local("../_common.lua")
return common.atom {
    atom_name = "agent",
    lib_name = "ssh2_agent",
    cmake_package = "libssh2_agent",
    cmake_target = "libssh2::agent",
    pc_name = "libssh2_agent",
    description = "libssh2 atomic SSH agent and forwarding component",
}
