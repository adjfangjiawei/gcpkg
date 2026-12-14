return dofile(assert(debug.getinfo(1, "S").source:match("^@?(.*)[/\\][^/\\]+$")) .. "/../_common.lua").atom({
    atom_name = "sshbuf",
    lib_name = "ssh_buf",
    sources = {
        "ssherr.c", "sshbuf.c", "sshbuf-getput-basic.c", "sshbuf-misc.c",
        "sshbuf-getput-crypto.c", "sshbuf-io.c", "bitmap.c", "krl.c",
        "xmalloc.c", "atomicio.c", "misc.c", "utf8.c", "log.c", "fatal.c",
        "cleanup.c", "match.c", "addr.c", "addrmatch.c", "canohost.c",
        "compat.c", "msg.c", "readpass.c", "ttymodes.c", "monitor_fdpass.c",
        "platform-pledge.c", "platform-tracing.c", "platform-misc.c", "sftp-realpath.c",
    },
})
