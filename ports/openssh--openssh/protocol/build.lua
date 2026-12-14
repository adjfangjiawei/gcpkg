return dofile(assert(debug.getinfo(1, "S").source:match("^@?(.*)[/\\][^/\\]+$")) .. "/../_common.lua").atom({
    atom_name = "protocol",
    lib_name = "ssh_proto",
    sources = {
        "ssh_api.c", "packet.c", "dispatch.c", "channels.c", "nchan.c",
        "authfd.c", "authfile.c", "hostfile.c", "dns.c", "gss-genr.c",
        "ssh-pkcs11.c", "progressmeter.c", "ssh-sk-client.c",
    },
})
