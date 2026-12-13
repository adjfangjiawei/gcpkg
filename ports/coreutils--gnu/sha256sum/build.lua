-- Atomic `ports/coreutils--gnu/sha256sum` (compiles/installs ONLY `src/sha256sum` in source mode!).
local util = require("gcpkg.util")
return {
    build = function(ctx)
        if ctx.mode == "external" then
            local ext = ctx.use("plugins/channels/external")
            return ext.bind_external(ctx, ctx.mode_def and ctx.mode_def.probe or {})
        end
        if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
            local ch = ctx.use(ctx.mode_def.channel.provider)
            return ch.install(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
        end
        local acq = ctx.use("plugins/acquire/source-acquire")
        local auto = ctx.use("plugins/systems/autotools")
        local src = acq.prepare(ctx.mode_def.source, ctx.src_dir, {
            scope = { has = function(_, c) return ctx.has(c) end, use = function(_, c) return ctx.use(c) end },
            cache_dir = ctx.cache_dir, port_dir = ctx.port_dir, log = ctx.log,
            offline = ctx.offline,
        })
        local env = util.merge(ctx.env or {}, { FORCE_UNSAFE_CONFIGURE = "1" })
        auto.configure({
            src = src,
            cwd = ctx.build_dir,
            prefix = ctx.prefix,
            exec = ctx.exec,
            ctx_dep = ctx.dep,
            host_facts = ctx.host_facts,
            log = ctx.log,
            args = {
                "--disable-nls", "--without-selinux", "--without-gmp",
                "--enable-no-install-program=arch,b2sum,base32,base64,basename,basenc,cat,chcon,chgrp,chmod,chown,chroot,cksum,comm,cp,csplit,cut,date,dd,df,dir,dircolors,dirname,du,echo,env,expand,expr,factor,false,fmt,fold,groups,head,hostid,id,install,join,kill,link,ln,logname,ls,md5sum,mkdir,mkfifo,mknod,mktemp,mv,nice,nl,nohup,nproc,numfmt,od,paste,pathchk,pinky,pr,printenv,printf,ptx,pwd,readlink,realpath,rm,rmdir,runcon,seq,sha1sum,sha224sum,sha384sum,sha512sum,shred,shuf,sleep,sort,split,stat,stdbuf,stty,sum,sync,tac,tail,tee,test,timeout,touch,tr,true,truncate,tsort,tty,uname,unexpand,uniq,unlink,uptime,users,vdir,wc,who,whoami,yes",
            },
            env = env,
        })
        local makeBin = (ctx.tools and ctx.tools.make) or assert(ctx.dep("ports/gmake--gnu")).prefix .. "/bin/make"
        ctx.exec({ makeBin, "-j" .. tostring(ctx.jobs or 4), "src/sha256sum" }, { cwd = ctx.build_dir, env = env, log = ctx.log })
        local binDir = util.join(ctx.prefix, "bin")
        ctx.fs.mkdirs(binDir)
        local outBin = util.join(ctx.build_dir, "src", "sha256sum")
        assert(ctx.fs.isfile(outBin), "ports/coreutils--gnu/sha256sum: build did not produce " .. outBin)
        ctx.fs.copy(outBin, util.join(binDir, "sha256sum"))
        pcall(ctx.fs.chmod, util.join(binDir, "sha256sum"), 493)
        return { binaries = { binDir } }
    end,
}
