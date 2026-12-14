-- Unified Ultra-Fine Atomic Build Engine for `ports/git--git/*` (v2.48.1, Redline 6 / §7.0 / §7.3).
-- Architecture (ZERO upstream `Makefile`, ZERO `./configure`, ZERO `meson`, ZERO shell/perl/python!):
--   L0 `config`               : pure-platform `gcpkg-git-platform.h`, pure-Lua `version-def.h`,
--                               `command-list.h`, `config-list.h`, `hook-list.h`, headers & templates
--   L1 Primitive & Engines    : `compat`, `strings`, `containers`, `cli-runtime`, `trace2`,
--                               `ewah`, `xdiff`, `reftable`, `fs-config`, `hash-zlib`
--   L2 Git Domain Engines     : `odb-objects`, `odb-pack`, `refs`, `index-tree`, `commit-rev`,
--                               `diff-grep`, `merge-apply`, `transport`
--   L3 Builtin Command Groups : `builtins-worktree`, `builtins-history`, `builtins-diff-merge`,
--                               `builtins-remote`, `builtins-odb-admin`
--   L4 Executables & Helpers  : `remote-http`, `http-push`, `cli`
--   Root `ports/git--git`     : Stage-0 external / OS channels (`apt`/`dnf`/`brew`/`pacman`) or
--                               zero-rebuild umbrella forwarding `ports/git--git/cli[mode=source]`.
-- Owning third-party libraries (ZERO vendored copies!):
--   `ports/openssl/crypto` (`SHA1_OPENSSL` + `SHA256_OPENSSL`), `ports/openssl/ssl`,
--   `ports/zlib--madler/libz`, `ports/pcre2--pcre2project/pcre2-8`, `ports/curl/libcurl`,
--   `ports/expat--libexpat/libexpat` (isolated strictly to `http-push`).
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local M = {}

local ATOM_SOURCES = {
    ["compat"] = {
        "compat/nonblock.c", "compat/obstack.c", "compat/terminal.c", "compat/zlib-uncompress2.c",
        "compat/qsort_s.c", "compat/simple-ipc/ipc-shared.c",
    },
    ["strings"] = {
        "strbuf.c", "strvec.c", "string-list.c", "strmap.c", "ctype.c", "utf8.c", "quote.c",
        "wildmatch.c", "kwset.c", "levenshtein.c", "versioncmp.c", "ws.c", "base85.c",
        "varint.c", "json-writer.c", "color.c", "column.c", "date.c",
    },
    ["containers"] = {
        "alloc.c", "mem-pool.c", "wrapper.c", "write-or-die.c", "usage.c", "advice.c",
        "cbtree.c", "hashmap.c", "decorate.c", "oid-array.c", "oidmap.c", "oidset.c",
        "oidtree.c", "prio-queue.c", "stable-qsort.c", "linear-assignment.c",
        "thread-utils.c", "progress.c",
    },
    ["cli-runtime"] = {
        "parse.c", "parse-options.c", "parse-options-cb.c", "help.c", "pager.c",
        "editor.c", "prompt.c", "gettext.c", "alias.c", "version.c", "hook.c",
        "exec-cmd.c", "run-command.c", "sigchain.c", "sub-process.c", "diagnose.c",
    },
    ["trace2"] = {
        "trace.c", "trace2.c", "trace2/tr2_cfg.c", "trace2/tr2_cmd_name.c",
        "trace2/tr2_ctr.c", "trace2/tr2_dst.c", "trace2/tr2_sid.c", "trace2/tr2_sysenv.c",
        "trace2/tr2_tbuf.c", "trace2/tr2_tgt_event.c", "trace2/tr2_tgt_normal.c",
        "trace2/tr2_tgt_perf.c", "trace2/tr2_tls.c", "trace2/tr2_tmr.c",
    },
    ["ewah"] = {
        "ewah/bitmap.c", "ewah/ewah_bitmap.c", "ewah/ewah_io.c", "ewah/ewah_rlw.c",
    },
    ["xdiff"] = {
        "xdiff/xdiffi.c", "xdiff/xemit.c", "xdiff/xhistogram.c", "xdiff/xmerge.c",
        "xdiff/xpatience.c", "xdiff/xprepare.c", "xdiff/xutils.c", "xdiff-interface.c",
    },
    ["reftable"] = {
        "reftable/basics.c", "reftable/error.c", "reftable/block.c", "reftable/blocksource.c",
        "reftable/iter.c", "reftable/merged.c", "reftable/pq.c", "reftable/reader.c",
        "reftable/record.c", "reftable/stack.c", "reftable/system.c", "reftable/tree.c",
        "reftable/writer.c",
    },
    ["fs-config"] = {
        "abspath.c", "path.c", "pathspec.c", "dir.c", "dir-iterator.c", "chdir-notify.c",
        "copy.c", "symlinks.c", "lockfile.c", "tempfile.c", "statinfo.c", "config.c",
        "environment.c", "setup.c", "repository.c", "repo-settings.c", "ident.c",
        "worktree.c", "fsmonitor.c", "fsmonitor-ipc.c", "fsmonitor-settings.c",
    },
    ["hash-zlib"] = {
        "hash-lookup.c", "hex.c", "hex-ll.c", "csum-file.c", "chunk-format.c",
        "git-zlib.c", "streaming.c",
    },
    ["odb-objects"] = {
        "object.c", "object-file.c", "object-file-convert.c", "object-name.c", "blob.c",
        "loose.c", "bulk-checkin.c", "tmp-objdir.c", "replace-object.c", "fsck.c",
        "connected.c", "archive.c", "archive-tar.c", "archive-zip.c",
    },
    ["odb-pack"] = {
        "packfile.c", "pack-write.c", "pack-check.c", "pack-objects.c", "pack-revindex.c",
        "pack-mtimes.c", "pack-bitmap.c", "pack-bitmap-write.c", "midx.c", "midx-write.c",
        "diff-delta.c", "patch-delta.c", "delta-islands.c", "prune-packed.c",
        "pseudo-merge.c", "list-objects.c", "list-objects-filter.c",
        "list-objects-filter-options.c", "reachable.c", "server-info.c",
    },
    ["refs"] = {
        "refs.c", "refs/debug.c", "refs/files-backend.c", "refs/reftable-backend.c",
        "refs/iterator.c", "refs/packed-backend.c", "refs/ref-cache.c", "refspec.c",
        "ref-filter.c", "reflog.c", "reflog-walk.c", "branch.c",
    },
    ["index-tree"] = {
        "read-cache.c", "cache-tree.c", "name-hash.c", "preload-index.c", "resolve-undo.c",
        "split-index.c", "sparse-index.c", "entry.c", "checkout.c", "parallel-checkout.c",
        "reset.c", "tree.c", "tree-walk.c", "tree-diff.c", "match-trees.c",
        "unpack-trees.c", "attr.c", "convert.c", "wt-status.c",
    },
    ["commit-rev"] = {
        "commit.c", "commit-graph.c", "commit-reach.c", "bloom.c", "revision.c",
        "graph.c", "log-tree.c", "pretty.c", "tag.c", "shallow.c", "bisect.c", "blame.c",
        "line-log.c", "line-range.c", "mailmap.c", "mailinfo.c", "notes.c",
        "notes-cache.c", "notes-merge.c", "notes-utils.c", "gpg-interface.c", "trailer.c",
    },
    ["diff-grep"] = {
        "diff.c", "diff-lib.c", "diff-merges.c", "diff-no-index.c", "diffcore-break.c",
        "diffcore-delta.c", "diffcore-order.c", "diffcore-pickaxe.c", "diffcore-rename.c",
        "diffcore-rotate.c", "combine-diff.c", "range-diff.c", "patch-ids.c",
        "userdiff.c", "grep.c",
    },
    ["merge-apply"] = {
        "apply.c", "add-interactive.c", "add-patch.c", "merge.c", "merge-blobs.c",
        "merge-ll.c", "merge-ort.c", "merge-ort-wrappers.c", "merge-recursive.c",
        "fmt-merge-msg.c", "rerere.c", "sequencer.c", "rebase.c", "rebase-interactive.c",
    },
    ["transport"] = {
        "remote.c", "url.c", "urlmatch.c", "connect.c", "transport.c",
        "transport-helper.c", "pkt-line.c", "sideband.c", "protocol.c",
        "protocol-caps.c", "ls-refs.c", "serve.c", "fetch-pack.c", "send-pack.c",
        "upload-pack.c", "fetch-negotiator.c", "negotiator/default.c",
        "negotiator/noop.c", "negotiator/skipping.c", "promisor-remote.c",
        "bundle.c", "bundle-uri.c", "credential.c", "walker.c",
        "submodule.c", "submodule-config.c",
    },
    ["builtins-worktree"] = {
        "builtin/add.c", "builtin/check-attr.c", "builtin/check-ignore.c",
        "builtin/checkout.c", "builtin/checkout--worker.c", "builtin/checkout-index.c",
        "builtin/clean.c", "builtin/ls-files.c", "builtin/mv.c", "builtin/read-tree.c",
        "builtin/reset.c", "builtin/rm.c", "builtin/sparse-checkout.c", "builtin/stash.c",
        "builtin/update-index.c", "builtin/worktree.c", "builtin/write-tree.c",
        "builtin/mktree.c", "builtin/ls-tree.c", "builtin/fsmonitor--daemon.c",
    },
    ["builtins-history"] = {
        "builtin/annotate.c", "builtin/bisect.c", "builtin/blame.c", "builtin/branch.c",
        "builtin/check-mailmap.c", "builtin/commit.c", "builtin/commit-tree.c",
        "builtin/describe.c", "builtin/fmt-merge-msg.c", "builtin/log.c",
        "builtin/mktag.c", "builtin/name-rev.c", "builtin/notes.c", "builtin/reflog.c",
        "builtin/refs.c", "builtin/check-ref-format.c", "builtin/for-each-ref.c",
        "builtin/pack-refs.c", "builtin/show-branch.c", "builtin/show-ref.c",
        "builtin/symbolic-ref.c", "builtin/update-ref.c", "builtin/rev-list.c",
        "builtin/rev-parse.c", "builtin/shortlog.c", "builtin/tag.c",
        "builtin/verify-commit.c", "builtin/verify-tag.c",
    },
    ["builtins-diff-merge"] = {
        "builtin/am.c", "builtin/apply.c", "builtin/diff.c", "builtin/diff-files.c",
        "builtin/diff-index.c", "builtin/diff-tree.c", "builtin/difftool.c",
        "builtin/grep.c", "builtin/interpret-trailers.c", "builtin/mailinfo.c",
        "builtin/mailsplit.c", "builtin/merge.c", "builtin/merge-base.c",
        "builtin/merge-file.c", "builtin/merge-index.c", "builtin/merge-ours.c",
        "builtin/merge-recursive.c", "builtin/merge-tree.c", "builtin/patch-id.c",
        "builtin/range-diff.c", "builtin/rebase.c", "builtin/replay.c",
        "builtin/rerere.c", "builtin/revert.c", "builtin/stripspace.c",
    },
    ["builtins-remote"] = {
        "builtin/archive.c", "builtin/bundle.c", "builtin/clone.c",
        "builtin/credential.c", "builtin/credential-cache.c",
        "builtin/credential-cache--daemon.c", "builtin/credential-store.c",
        "builtin/fast-export.c", "builtin/fast-import.c", "builtin/fetch.c",
        "builtin/fetch-pack.c", "builtin/ls-remote.c", "builtin/pull.c",
        "builtin/push.c", "builtin/receive-pack.c", "builtin/remote.c",
        "builtin/remote-ext.c", "builtin/remote-fd.c", "builtin/send-pack.c",
        "builtin/submodule--helper.c", "builtin/update-server-info.c",
        "builtin/upload-archive.c", "builtin/upload-pack.c",
    },
    ["builtins-odb-admin"] = {
        "builtin/bugreport.c", "builtin/cat-file.c", "builtin/column.c",
        "builtin/commit-graph.c", "builtin/config.c", "builtin/count-objects.c",
        "builtin/diagnose.c", "builtin/for-each-repo.c", "builtin/fsck.c",
        "builtin/gc.c", "builtin/get-tar-commit-id.c", "builtin/hash-object.c",
        "builtin/help.c", "builtin/hook.c", "builtin/index-pack.c",
        "builtin/init-db.c", "builtin/multi-pack-index.c", "builtin/pack-objects.c",
        "builtin/pack-redundant.c", "builtin/prune.c", "builtin/prune-packed.c",
        "builtin/repack.c", "builtin/replace.c", "builtin/show-index.c",
        "builtin/unpack-file.c", "builtin/unpack-objects.c", "builtin/var.c",
        "builtin/verify-pack.c",
    },
}

local LIBGIT_ATOM_ORDER = {
    { id = "ports/git--git/transport",   lib = "git_transport" },
    { id = "ports/git--git/merge-apply", lib = "git_merge_apply" },
    { id = "ports/git--git/diff-grep",   lib = "git_diff_grep" },
    { id = "ports/git--git/commit-rev",  lib = "git_commit_rev" },
    { id = "ports/git--git/index-tree",  lib = "git_index_tree" },
    { id = "ports/git--git/refs",        lib = "git_refs" },
    { id = "ports/git--git/odb-pack",    lib = "git_odb_pack" },
    { id = "ports/git--git/odb-objects", lib = "git_odb_objects" },
    { id = "ports/git--git/hash-zlib",   lib = "git_hash_zlib" },
    { id = "ports/git--git/fs-config",   lib = "git_fs_config" },
    { id = "ports/git--git/reftable",    lib = "git_reftable" },
    { id = "ports/git--git/xdiff",       lib = "git_xdiff" },
    { id = "ports/git--git/ewah",        lib = "git_ewah" },
    { id = "ports/git--git/trace2",      lib = "git_trace2" },
    { id = "ports/git--git/cli-runtime", lib = "git_cli_runtime" },
    { id = "ports/git--git/containers",  lib = "git_containers" },
    { id = "ports/git--git/strings",     lib = "git_strings" },
    { id = "ports/git--git/compat",      lib = "git_compat" },
}

local BUILTIN_ATOM_ORDER = {
    { id = "ports/git--git/builtins-worktree",   lib = "git_builtins_worktree" },
    { id = "ports/git--git/builtins-history",    lib = "git_builtins_history" },
    { id = "ports/git--git/builtins-diff-merge", lib = "git_builtins_diff_merge" },
    { id = "ports/git--git/builtins-remote",     lib = "git_builtins_remote" },
    { id = "ports/git--git/builtins-odb-admin",  lib = "git_builtins_odb_admin" },
}

local function resolve_source_inputs(ctx)
    if ctx.mode ~= "source" then return nil end
    return ctx.use("plugins/recipe").resolve_inputs(ctx)
end

local function c_escape(s)
    return (tostring(s or ""):gsub("\\", "\\\\"):gsub('"', '\\"'))
end

-- Pure-Lua generator matching upstream `version-def.h.in`.
local function generate_version_def_h(fs, outPath, ver)
    local content = string.format([[
#ifndef VERSION_DEF_H
#define VERSION_DEF_H

#define GIT_VERSION "%s"
#define GIT_BUILT_FROM_COMMIT ""
#define GIT_USER_AGENT "git/%s"

#endif /* VERSION_DEF_H */
]], c_escape(ver), c_escape(ver))
    fs.write(outPath, content)
end

-- Pure-Lua generator matching upstream `generate-hooklist.sh`.
local function generate_hook_list_h(fs, srcDir, outPath)
    local txt = fs.read(util.join(srcDir, "Documentation", "githooks.txt")) or ""
    local hooks, prev = {}, nil
    for _, raw in ipairs(util.split(txt:gsub("\r\n", "\n"), "\n")) do
        if raw:match("^~~~~+$") and prev and prev ~= "" then
            hooks[#hooks + 1] = util.trim(prev)
        end
        prev = raw
    end
    table.sort(hooks)
    local lines = {
        "/* Automatically generated in pure Lua (gcpkg ports/git--git/config) */",
        "",
        "static const char *hook_name_list[] = {",
    }
    for _, h in ipairs(hooks) do
        lines[#lines + 1] = '\t"' .. c_escape(h) .. '",'
    end
    lines[#lines + 1] = "\tNULL,"
    lines[#lines + 1] = "};"
    fs.write(outPath, table.concat(lines, "\n") .. "\n")
end

-- Pure-Lua generator matching upstream `generate-configlist.sh`.
local function generate_config_list_h(fs, srcDir, outPath)
    local docDir = util.join(srcDir, "Documentation")
    local files = {}
    if fs.isdir(docDir) then
        for _, rel in ipairs(fs.walk_files(docDir) or {}) do
            local norm = rel:gsub("\\", "/")
            if norm:match("^[^/]*config%.txt$") or norm:match("^config/[^/]+%.txt$") then
                files[#files + 1] = util.join(docDir, norm)
            end
        end
    end
    table.sort(files)
    local names = {}
    for _, fp in ipairs(files) do
        local txt = fs.read(fp) or ""
        for _, raw in ipairs(util.split(txt:gsub("\r\n", "\n"), "\n")) do
            if raw:match("^[A-Za-z].*%..*::$") and not raw:find("deprecated", 1, true) then
                local stripped = raw:sub(1, -3)
                for part in (stripped .. ","):gmatch("([^,]+),%s*") do
                    local tr = util.trim(part)
                    if tr ~= "" then names[#names + 1] = tr end
                end
            end
        end
    end
    table.sort(names)
    local lines = {
        "/* Automatically generated in pure Lua (gcpkg ports/git--git/config) */",
        "",
        "static const char *config_name_list[] = {",
    }
    for _, n in ipairs(names) do
        lines[#lines + 1] = '\t"' .. c_escape(n) .. '",'
    end
    lines[#lines + 1] = "\tNULL,"
    lines[#lines + 1] = "};"
    fs.write(outPath, table.concat(lines, "\n") .. "\n")
end

-- Pure-Lua generator matching upstream `generate-cmdlist.sh`.
local function generate_command_list_h(fs, srcDir, outPath)
    local raw = assert(fs.read(util.join(srcDir, "command-list.txt")), "git--git/config: missing command-list.txt")
    local entries = {}
    local catSet = {}
    for _, line in ipairs(util.split(raw:gsub("\r\n", "\n"), "\n")) do
        local tr = util.trim(line)
        if tr ~= "" and tr:sub(1, 1) ~= "#" then
            local toks = {}
            for tok in tr:gmatch("%S+") do toks[#toks + 1] = tok end
            local cmd = toks[1]
            if cmd and cmd ~= "" then
                local cats = {}
                for i = 2, #toks do
                    cats[#cats + 1] = toks[i]
                    catSet[toks[i]] = true
                end
                entries[#entries + 1] = { cmd = cmd, cats = cats }
            end
        end
    end
    local categories = util.keys(catSet)
    table.sort(categories)
    assert(#categories <= 32, "git--git/config: command-list.txt exceeded 32 categories")

    local lines = {
        "/* Automatically generated in pure Lua (gcpkg ports/git--git/config) */",
        "struct cmdname_help {",
        "\tconst char *name;",
        "\tconst char *help;",
        "\tuint32_t category;",
        "};",
        "",
        "/* Command categories */",
    }
    for idx, cat in ipairs(categories) do
        lines[#lines + 1] = string.format("#define CAT_%s (1UL << %d)", cat, idx - 1)
    end
    lines[#lines + 1] = ""
    lines[#lines + 1] = "/* Category names */"
    lines[#lines + 1] = "static const char *category_names[] = {"
    for idx, cat in ipairs(categories) do
        lines[#lines + 1] = string.format('\t"%s", /* (1UL << %d) */', cat, idx - 1)
    end
    lines[#lines + 1] = "\tNULL"
    lines[#lines + 1] = "};"
    lines[#lines + 1] = ""
    lines[#lines + 1] = "static struct cmdname_help command_list[] = {"
    for _, e in ipairs(entries) do
        local synopsis = ""
        local docPath = util.join(srcDir, "Documentation", e.cmd .. ".txt")
        if fs.isfile(docPath) then
            local docTxt = fs.read(docPath) or ""
            local pfx = e.cmd .. " - "
            for _, dl in ipairs(util.split(docTxt:gsub("\r\n", "\n"), "\n")) do
                if util.startswith(dl, pfx) then
                    synopsis = dl:sub(#pfx + 1)
                    break
                end
            end
        end
        local catExpr = "0"
        for _, c in ipairs(e.cats) do
            catExpr = catExpr .. " | CAT_" .. c
        end
        lines[#lines + 1] = string.format('\t{ "%s", N_("%s"), %s },', c_escape(e.cmd), c_escape(synopsis), catExpr)
    end
    lines[#lines + 1] = "};"
    fs.write(outPath, table.concat(lines, "\n") .. "\n")
end

-- Platform-specific `compat/*.c` selection mirroring upstream `meson.build` lines 941-1326.
local function compat_platform_sources(fs, srcDir, prof)
    local extra = {}
    local function add_if(rel)
        local p = util.join(srcDir, rel)
        if fs.isfile(p) then extra[#extra + 1] = p end
    end
    if prof.os == "linux" then
        add_if("compat/linux/procinfo.c")
        add_if("compat/simple-ipc/ipc-unix-socket.c")
        add_if("unix-socket.c")
        add_if("unix-stream-server.c")
        add_if("compat/fopen.c")
        add_if("compat/strlcpy.c")
    elseif prof.os == "macos" or prof.os == "darwin" then
        add_if("compat/stub/procinfo.c")
        add_if("compat/simple-ipc/ipc-unix-socket.c")
        add_if("unix-socket.c")
        add_if("unix-stream-server.c")
        add_if("compat/precompose_utf8.c")
        add_if("compat/regcomp_enhanced.c")
        add_if("compat/fopen.c")
    elseif prof.os == "windows" then
        for _, rel in ipairs({
            "compat/mingw.c", "compat/winansi.c", "compat/win32/flush.c",
            "compat/win32/path-utils.c", "compat/win32/pthread.c", "compat/win32/syslog.c",
            "compat/win32/dirent.c", "compat/win32mmap.c", "compat/nedmalloc/nedmalloc.c",
            "compat/win32/trace2_win32_process_info.c", "compat/basename.c", "compat/pread.c",
            "compat/strcasestr.c", "compat/memmem.c", "compat/strlcpy.c", "compat/setenv.c",
            "compat/mkdtemp.c", "compat/poll/poll.c", "compat/regex/regex.c",
            "compat/simple-ipc/ipc-win32.c",
            "compat/fsmonitor/fsm-health-win32.c", "compat/fsmonitor/fsm-ipc-win32.c",
            "compat/fsmonitor/fsm-listen-win32.c", "compat/fsmonitor/fsm-path-utils-win32.c",
            "compat/fsmonitor/fsm-settings-win32.c",
        }) do
            add_if(rel)
        end
    else
        add_if("compat/stub/procinfo.c")
        add_if("compat/simple-ipc/ipc-unix-socket.c")
        add_if("unix-socket.c")
        add_if("unix-stream-server.c")
        add_if("compat/fopen.c")
    end
    return extra
end

local function git_common_compile(cfgDep, srcDir, prof, extraIncludes)
    local privDir = util.join(cfgDep.prefix, "share", "git-internal")
    local genDir = util.join(privDir, "generated")
    local hdrDir = util.join(privDir, "headers")
    local platH = util.join(genDir, "gcpkg-git-platform.h")
    local inc = { genDir, hdrDir, srcDir }
    if prof.os == "windows" then
        inc[#inc + 1] = util.join(hdrDir, "compat", "win32")
        inc[#inc + 1] = util.join(hdrDir, "compat", "poll")
        inc[#inc + 1] = util.join(hdrDir, "compat", "regex")
        if prof.compiler == "msvc" then
            inc[#inc + 1] = util.join(hdrDir, "compat", "vcbuild", "include")
        end
    end
    for _, d in ipairs(extraIncludes or {}) do
        if type(d) == "string" and d ~= "" then inc[#inc + 1] = d end
    end
    local cflags
    if prof.compiler == "msvc" then
        cflags = { "/FI" .. platH }
    else
        cflags = { "-include", platH }
    end
    return inc, cflags
end

local function dep_include_dirs(ctx, depIds)
    local out = {}
    for _, id in ipairs(depIds or {}) do
        local d = ctx.dep(id)
        if d then
            if type(d.includes) == "table" and #d.includes > 0 then
                for _, p in ipairs(d.includes) do out[#out + 1] = p end
            elseif d.prefix then
                out[#out + 1] = util.join(d.prefix, "include")
            end
        end
    end
    return out
end

local function collect_libgit_link_libs(ctx, atomic, prof, extraAtomLists, externalDeps)
    local linkLibs = {}
    local depKeys = {}
    local isMac = (prof.os == "macos" or prof.os == "darwin")
    local useGroup = (not isMac) and (prof.os ~= "windows")
    if useGroup then linkLibs[#linkLibs + 1] = "-Wl,--start-group" end
    for _, list in ipairs(extraAtomLists or {}) do
        for _, a in ipairs(list) do
            local dm = assert(ctx.dep(a.id), "git--git: missing atom dep " .. a.id)
            linkLibs[#linkLibs + 1] = assert(atomic.find_dep_lib(dm, { a.lib }, { static_only = true }),
                "git--git: missing static archive for " .. a.id)
        end
    end
    for _, a in ipairs(LIBGIT_ATOM_ORDER) do
        local dm = assert(ctx.dep(a.id), "git--git: missing libgit atom " .. a.id)
        linkLibs[#linkLibs + 1] = assert(atomic.find_dep_lib(dm, { a.lib }, { static_only = true }),
            "git--git: missing static archive for " .. a.id)
    end
    if useGroup then linkLibs[#linkLibs + 1] = "-Wl,--end-group" end

    for _, ext in ipairs(externalDeps or {}) do
        local dm = assert(ctx.dep(ext.id), "git--git: missing external dep " .. ext.id)
        linkLibs[#linkLibs + 1] = assert(atomic.find_dep_lib(dm, ext.names),
            "git--git: missing library for " .. ext.id)
        if dm.key then depKeys[#depKeys + 1] = dm.key end
    end

    if prof.os == "windows" then
        linkLibs[#linkLibs + 1] = "ws2_32"
        linkLibs[#linkLibs + 1] = "ntdll"
    elseif prof.os == "linux" then
        linkLibs[#linkLibs + 1] = "pthread"
        linkLibs[#linkLibs + 1] = "dl"
    elseif isMac then
        linkLibs[#linkLibs + 1] = "pthread"
    else
        linkLibs[#linkLibs + 1] = "pthread"
    end
    return linkLibs, depKeys
end

-- Build relocatable RPATH entries for binaries at arbitrary nesting depth under `<prefix>/`
-- (depth=2 for `<prefix>/bin/`, depth=3 for `<prefix>/libexec/git-core/`).
local function rpaths_for_depths(prof, depKeys, depths)
    if prof.os == "windows" then return {} end
    local token = (prof.os == "macos" or prof.os == "darwin") and "@loader_path" or "$ORIGIN"
    local out, seen = {}, {}
    for _, depth in ipairs(depths or { 2 }) do
        local ups = string.rep("../", depth)
        for _, k in ipairs(depKeys or {}) do
            if type(k) == "string" and k ~= "" then
                local rp = token .. "/" .. ups .. k .. "/lib"
                if not seen[rp] then
                    seen[rp] = true
                    out[#out + 1] = rp
                end
            end
        end
    end
    return out
end

function M.config()
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            local fs = ctx.fs
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or "2.48.1")
            atomic.check_version_range(ctx.name, ver, "2.20.0", "3.99.99")

            local srcDir = recipe.acquire_source(ctx)
            local pmRaw = yaml.parse(assert(fs.read(util.join(ctx.port_dir, "..", "platform_macros.yaml")))) or {}
            local macros = atomic.resolve_platform_macros(pmRaw.macros or {}, prof)
            local finalPref = (ctx.final_prefix or ctx.logical_prefix or "/usr/local"):gsub("\\", "/")
            macros.FALLBACK_RUNTIME_PREFIX = '"' .. c_escape(finalPref) .. '"'
            macros.GIT_EXEC_PATH = '"libexec/git-core"'
            macros.GIT_HOST_CPU = '"' .. c_escape(prof.arch or "x86_64") .. '"'

            local privDir = util.join(ctx.prefix, "share", "git-internal")
            local genDir = util.join(privDir, "generated")
            local hdrDir = util.join(privDir, "headers")
            local tmplDst = util.join(ctx.prefix, "share", "git-core", "templates")
            fs.mkdirs(genDir)
            fs.mkdirs(hdrDir)
            fs.mkdirs(tmplDst)
            fs.mkdirs(util.join(ctx.prefix, "include"))

            atomic.render_config_h({
                output = util.join(genDir, "gcpkg-git-platform.h"),
                macros = macros,
                guard = "GCPKG_GIT_PLATFORM_H",
            })
            generate_version_def_h(fs, util.join(genDir, "version-def.h"), ver)
            generate_hook_list_h(fs, srcDir, util.join(genDir, "hook-list.h"))
            generate_config_list_h(fs, srcDir, util.join(genDir, "config-list.h"))
            generate_command_list_h(fs, srcDir, util.join(genDir, "command-list.h"))

            for _, rel in ipairs(fs.walk_files(srcDir) or {}) do
                local norm = rel:gsub("\\", "/")
                if norm:match("%.h$") and not norm:match("^t/") and not norm:match("^contrib/") then
                    local dstF = util.join(hdrDir, norm)
                    fs.mkdirs(util.dirname(dstF))
                    fs.copy(util.join(srcDir, norm), dstF)
                end
            end

            local tmplSrc = util.join(srcDir, "templates")
            if fs.isdir(tmplSrc) then
                for _, rel in ipairs(fs.walk_files(tmplSrc) or {}) do
                    local norm = rel:gsub("\\", "/")
                    if not norm:match("^Makefile$") and not norm:match("^meson%.build$") and not norm:match("%.in$") then
                        local dstRel = norm:gsub("^this%-%-", ""):gsub("^info%-%-", "info/"):gsub("^hooks%-%-", "hooks/"):gsub("^branches%-%-", "branches/")
                        local dstF = util.join(tmplDst, dstRel)
                        fs.mkdirs(util.dirname(dstF))
                        fs.copy(util.join(tmplSrc, norm), dstF)
                    end
                end
            end

            atomic.write_cmake_config({
                prefix = ctx.prefix,
                package = "git_config",
                target = "Git::config",
                version = ver,
                kind = "INTERFACE",
                artifact_key = ctx.key,
            })
            return {
                includes = { genDir, hdrDir },
                libdirs = {},
                libs = {},
                cmake_package = "git_config",
                cmake_target = "Git::config",
            }
        end,
    }
end

function M.atom(spec)
    assert(type(spec) == "table" and spec.atom_name and spec.lib_name, "git--git/_common: missing atom spec")
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            local fs = ctx.fs
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or "2.48.1")
            atomic.check_version_range(ctx.name, ver, "2.20.0", "3.99.99")

            local cfgDep = assert(ctx.dep("ports/git--git/config"), "missing ports/git--git/config")
            local srcDir = recipe.acquire_source(ctx)
            local list = assert(ATOM_SOURCES[spec.atom_name], "unknown git atom: " .. spec.atom_name)
            local sources = {}
            for _, rel in ipairs(list) do
                local p = util.join(srcDir, rel)
                assert(fs.isfile(p), "git--git/" .. spec.atom_name .. ": missing " .. rel)
                sources[#sources + 1] = p
            end
            if spec.atom_name == "compat" then
                for _, p in ipairs(compat_platform_sources(fs, srcDir, prof)) do
                    sources[#sources + 1] = p
                end
            end

            local extraInc = dep_include_dirs(ctx, spec.include_deps or {})
            local incDirs, cflags = git_common_compile(cfgDep, srcDir, prof, extraInc)
            fs.mkdirs(util.join(ctx.prefix, "include"))
            atomic.build_atomic_lib(ctx, {
                lib_name = spec.lib_name,
                version = ver,
                shared = false,
                sources = sources,
                include_dirs = incDirs,
                cflags = cflags,
            })
            local names = atomic.shared_lib_names(spec.lib_name, ver, "0", prof.os)
            atomic.write_cmake_config({
                prefix = ctx.prefix,
                package = spec.cmake_package,
                target = spec.cmake_target,
                version = ver,
                kind = "STATIC",
                location = "lib/" .. names.static,
                artifact_key = ctx.key,
            })
            return {
                linkage = "static",
                includes = { util.join(cfgDep.prefix, "share", "git-internal", "generated") },
                libdirs = { util.join(ctx.prefix, "lib") },
                libs = { spec.lib_name },
                cmake_package = spec.cmake_package,
                cmake_target = spec.cmake_target,
            }
        end,
    }
end

function M.remote_http()
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            local fs = ctx.fs
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or "2.48.1")
            atomic.check_version_range(ctx.name, ver, "2.20.0", "3.99.99")

            local cfgDep = assert(ctx.dep("ports/git--git/config"), "missing ports/git--git/config")
            local srcDir = recipe.acquire_source(ctx)
            local commonMain = util.join(srcDir, "common-main.c")
            local httpC = util.join(srcDir, "http.c")
            local walkerC = util.join(srcDir, "http-walker.c")
            local remoteCurlC = util.join(srcDir, "remote-curl.c")
            local httpFetchC = util.join(srcDir, "http-fetch.c")
            for _, p in ipairs({ commonMain, httpC, walkerC, remoteCurlC, httpFetchC }) do
                assert(fs.isfile(p), "git--git/remote-http: missing " .. p)
            end

            local extraInc = dep_include_dirs(ctx, {
                "ports/curl/libcurl",
                "ports/openssl/ssl",
                "ports/openssl/crypto",
                "ports/zlib--madler/libz",
                "ports/pcre2--pcre2project/pcre2-8",
            })
            local incDirs, cflags = git_common_compile(cfgDep, srcDir, prof, extraInc)
            local linkLibs, depKeys = collect_libgit_link_libs(ctx, atomic, prof, nil, {
                { id = "ports/curl/libcurl",               names = { "curl", "libcurl" } },
                { id = "ports/openssl/ssl",                names = { "ssl", "libssl" } },
                { id = "ports/openssl/crypto",             names = { "crypto", "libcrypto" } },
                { id = "ports/zlib--madler/libz",          names = { "z", "zlib", "zlibstatic" } },
                { id = "ports/pcre2--pcre2project/pcre2-8", names = { "pcre2-8", "pcre2-8-static" } },
            })

            local execDir = util.join(ctx.prefix, "libexec", "git-core")
            fs.mkdirs(execDir)
            local ext = (prof.os == "windows") and ".exe" or ""
            local execRpaths = rpaths_for_depths(prof, depKeys, { 3 })

            atomic.build_atomic_exe(ctx, {
                exe_name = "git-remote-http",
                version = ver,
                sources = { commonMain, httpC, walkerC, remoteCurlC },
                include_dirs = incDirs,
                cflags = cflags,
                link_libs = linkLibs,
                dep_keys = depKeys,
                rpaths = execRpaths,
                work_subdir = "remote-http",
            })
            atomic.build_atomic_exe(ctx, {
                exe_name = "git-http-fetch",
                version = ver,
                sources = { commonMain, httpC, walkerC, httpFetchC },
                include_dirs = incDirs,
                cflags = cflags,
                link_libs = linkLibs,
                dep_keys = depKeys,
                rpaths = execRpaths,
                work_subdir = "http-fetch",
            })

            -- Relocate from `<prefix>/bin/` into Git's canonical `<prefix>/libexec/git-core/`
            -- and create protocol aliases `git-remote-{https,ftp,ftps}`.
            local binDir = util.join(ctx.prefix, "bin")
            for _, tool in ipairs({ "git-remote-http", "git-http-fetch" }) do
                local srcBin = util.join(binDir, tool .. ext)
                local dstBin = util.join(execDir, tool .. ext)
                assert(fs.isfile(srcBin), "git--git/remote-http: missing built " .. srcBin)
                fs.copy(srcBin, dstBin)
                pcall(fs.chmod, dstBin, 493)
                fs.rm(srcBin)
            end
            for _, alias in ipairs({ "git-remote-https", "git-remote-ftp", "git-remote-ftps" }) do
                local dstAlias = util.join(execDir, alias .. ext)
                if prof.os ~= "windows" then
                    fs.symlink("git-remote-http" .. ext, dstAlias)
                else
                    fs.copy(util.join(execDir, "git-remote-http" .. ext), dstAlias)
                end
            end
            return {
                binaries = { execDir },
                exports_link_artifacts = false,
            }
        end,
    }
end

function M.http_push()
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            local fs = ctx.fs
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or "2.48.1")
            atomic.check_version_range(ctx.name, ver, "2.20.0", "3.99.99")

            local cfgDep = assert(ctx.dep("ports/git--git/config"), "missing ports/git--git/config")
            local srcDir = recipe.acquire_source(ctx)
            local commonMain = util.join(srcDir, "common-main.c")
            local httpC = util.join(srcDir, "http.c")
            local walkerC = util.join(srcDir, "http-walker.c")
            local httpPushC = util.join(srcDir, "http-push.c")
            for _, p in ipairs({ commonMain, httpC, walkerC, httpPushC }) do
                assert(fs.isfile(p), "git--git/http-push: missing " .. p)
            end

            local extraInc = dep_include_dirs(ctx, {
                "ports/expat--libexpat/libexpat",
                "ports/curl/libcurl",
                "ports/openssl/ssl",
                "ports/openssl/crypto",
                "ports/zlib--madler/libz",
                "ports/pcre2--pcre2project/pcre2-8",
            })
            local incDirs, cflags = git_common_compile(cfgDep, srcDir, prof, extraInc)
            local linkLibs, depKeys = collect_libgit_link_libs(ctx, atomic, prof, nil, {
                { id = "ports/expat--libexpat/libexpat",   names = { "expat", "libexpat" } },
                { id = "ports/curl/libcurl",               names = { "curl", "libcurl" } },
                { id = "ports/openssl/ssl",                names = { "ssl", "libssl" } },
                { id = "ports/openssl/crypto",             names = { "crypto", "libcrypto" } },
                { id = "ports/zlib--madler/libz",          names = { "z", "zlib", "zlibstatic" } },
                { id = "ports/pcre2--pcre2project/pcre2-8", names = { "pcre2-8", "pcre2-8-static" } },
            })

            local execDir = util.join(ctx.prefix, "libexec", "git-core")
            fs.mkdirs(execDir)
            local ext = (prof.os == "windows") and ".exe" or ""
            atomic.build_atomic_exe(ctx, {
                exe_name = "git-http-push",
                version = ver,
                sources = { commonMain, httpC, walkerC, httpPushC },
                include_dirs = incDirs,
                cflags = cflags,
                link_libs = linkLibs,
                dep_keys = depKeys,
                rpaths = rpaths_for_depths(prof, depKeys, { 3 }),
                work_subdir = "http-push",
            })
            local srcBin = util.join(ctx.prefix, "bin", "git-http-push" .. ext)
            local dstBin = util.join(execDir, "git-http-push" .. ext)
            assert(fs.isfile(srcBin), "git--git/http-push: missing built " .. srcBin)
            fs.copy(srcBin, dstBin)
            pcall(fs.chmod, dstBin, 493)
            fs.rm(srcBin)
            return {
                binaries = { execDir },
                exports_link_artifacts = false,
            }
        end,
    }
end

function M.cli()
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            local fs = ctx.fs
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or "2.48.1")
            atomic.check_version_range(ctx.name, ver, "2.20.0", "3.99.99")

            local cfgDep = assert(ctx.dep("ports/git--git/config"), "missing ports/git--git/config")
            local srcDir = recipe.acquire_source(ctx)
            local gitC = util.join(srcDir, "git.c")
            local commonMain = util.join(srcDir, "common-main.c")
            assert(fs.isfile(gitC) and fs.isfile(commonMain), "git--git/cli: missing git.c or common-main.c")

            local extraInc = dep_include_dirs(ctx, {
                "ports/openssl/crypto",
                "ports/zlib--madler/libz",
                "ports/pcre2--pcre2project/pcre2-8",
            })
            local incDirs, cflags = git_common_compile(cfgDep, srcDir, prof, extraInc)
            local linkLibs, depKeys = collect_libgit_link_libs(ctx, atomic, prof, { BUILTIN_ATOM_ORDER }, {
                { id = "ports/openssl/crypto",             names = { "crypto", "libcrypto" } },
                { id = "ports/zlib--madler/libz",          names = { "z", "zlib", "zlibstatic" } },
                { id = "ports/pcre2--pcre2project/pcre2-8", names = { "pcre2-8", "pcre2-8-static" } },
            })

            atomic.build_atomic_exe(ctx, {
                exe_name = "git",
                version = ver,
                sources = { commonMain, gitC },
                include_dirs = incDirs,
                cflags = cflags,
                link_libs = linkLibs,
                dep_keys = depKeys,
                rpaths = rpaths_for_depths(prof, depKeys, { 2, 3 }),
            })

            local ext = (prof.os == "windows") and ".exe" or ""
            local binDir = util.join(ctx.prefix, "bin")
            local execDir = util.join(ctx.prefix, "libexec", "git-core")
            fs.mkdirs(execDir)
            local builtGit = util.join(binDir, "git" .. ext)
            assert(fs.isfile(builtGit), "git--git/cli: missing built " .. builtGit)
            local coreGit = util.join(execDir, "git" .. ext)
            if prof.os ~= "windows" then
                fs.symlink("../../bin/git", coreGit)
            else
                fs.copy(builtGit, coreGit)
                pcall(fs.chmod, coreGit, 493)
            end

            -- Canonical git-core aliases (mirrors meson.build lines 1664-1674)
            for _, alias in ipairs({ "git-receive-pack", "git-upload-archive", "git-upload-pack" }) do
                local dst = util.join(execDir, alias .. ext)
                if prof.os ~= "windows" then
                    fs.symlink("git" .. ext, dst)
                else
                    fs.copy(coreGit, dst)
                end
            end

            -- Forward HTTP remote helpers into `<prefix>/libexec/git-core` for relocatable `GIT_EXEC_PATH`.
            local function forward_helpers(depId, tools)
                local dep = ctx.dep(depId)
                if not dep or not dep.prefix then return end
                local srcExec = util.join(dep.prefix, "libexec", "git-core")
                for _, t in ipairs(tools) do
                    local fn = t .. ext
                    local s = util.join(srcExec, fn)
                    if fs.isfile(s) then
                        local d = util.join(execDir, fn)
                        if prof.os ~= "windows" and dep.key then
                            fs.symlink("../../../" .. dep.key .. "/libexec/git-core/" .. fn, d)
                        else
                            fs.copy(s, d)
                            pcall(fs.chmod, d, 493)
                        end
                    end
                end
            end
            forward_helpers("ports/git--git/remote-http", {
                "git-remote-http", "git-remote-https", "git-remote-ftp", "git-remote-ftps", "git-http-fetch",
            })
            if type(ctx.has_feature) == "function" and ctx.has_feature("http_push") then
                forward_helpers("ports/git--git/http-push", { "git-http-push" })
            end

            -- Copy relocatable git templates from `config`
            local tmplSrc = util.join(cfgDep.prefix, "share", "git-core", "templates")
            local tmplDst = util.join(ctx.prefix, "share", "git-core", "templates")
            if fs.isdir(tmplSrc) then
                fs.copy_tree(tmplSrc, tmplDst)
            end

            return {
                binaries = { binDir },
                bin_map = { git = builtGit },
                exports_link_artifacts = false,
            }
        end,
    }
end

return M
