-- Core workspace & project plugin activation (`core-ports/plugins/workspace/plugin.lua`).
local M = {}

local function tail(list, from)
    local out = {}
    for i = from, #list do out[#out + 1] = list[i] end
    return out
end

local function managed_root(o)
    local util = require("gcpkg.util")
    local fs = require("gcpkg.fs")
    local managed = require("gcpkg.managed")
    local start = o.dir and util.abs(o.dir) or fs.cwd()
    local root = managed.find_root(start)
    if not root then
        error("not inside a managed workspace (no workspace.yaml); run `gcpkg workspace new DIR`")
    end
    return root
end

function M.activate(bus, dir, portId)
    bus.register_module("gcpkg.project", dir .. "/project.lua", dir)
    bus.register_module("gcpkg.workspace", dir .. "/workspace.lua", dir)
    bus.register_module("gcpkg.managed", dir .. "/managed.lua", dir)
    bus.register_module("gcpkg.meta", dir .. "/meta.lua", dir)

    bus.register_command("new", function(o)
        local util = require("gcpkg.util")
        local paths = require("gcpkg.paths")
        local ws = require("gcpkg.workspace")
        local log = require("gcpkg.log")
        local d = o.positional[2]
        if not d then error("new needs a directory (gcpkg new DIR)") end
        paths.allow_root(util.abs(d))
        local created = ws.new_project(d, o.name)
        log.step("created project " .. created)
        return 0
    end, { group = "Project", usage = "gcpkg new DIR [--name=NAME]", help = "scaffold a new gcpkg project", port_id = portId })

    bus.register_command("init", function(o)
        local util = require("gcpkg.util")
        local fs = require("gcpkg.fs")
        local paths = require("gcpkg.paths")
        local ws = require("gcpkg.workspace")
        local log = require("gcpkg.log")
        local d = o.positional[2] or fs.cwd()
        paths.allow_root(util.abs(d))
        local created = ws.new_project(d, o.name)
        log.step("created project " .. created)
        return 0
    end, { group = "Project", usage = "gcpkg init [DIR]", help = "scaffold a gcpkg project in current directory", port_id = portId })

    bus.register_command("add", function(o, cfg, env)
        local paths = require("gcpkg.paths")
        local ws = require("gcpkg.workspace")
        local specs = tail(o.positional, 2)
        if #specs == 0 then error("add needs at least one dependency") end
        if env.project_dir and not o.global then paths.allow_root(env.project_dir) end
        ws.add(env.project_dir, specs, {
            roots = cfg.ports, storeRoot = cfg.store.root, global = o.global,
            local_port = o.local_port, url = o.url, git = o.git, ref = o.ref,
            path = o.path, strict_versions = o.strict_versions,
        })
        return 0
    end, { group = "Project", usage = "gcpkg add DEP[@VERSION]...", help = "add dependencies to project gcpkg.yaml", port_id = portId })

    bus.register_command("set", function(o, cfg, env)
        local util = require("gcpkg.util")
        local paths = require("gcpkg.paths")
        local ws = require("gcpkg.workspace")
        local log = require("gcpkg.log")
        local specs = tail(o.positional, 2)
        if #specs == 0 then error("set needs at least one option (PORT:KEY=VAL)") end
        if env.project_dir then paths.allow_root(env.project_dir) end
        ws.set_options(env.project_dir, specs, { roots = cfg.ports, storeRoot = cfg.store.root })
        log.step("updated options in " .. util.join(env.project_dir, "gcpkg.yaml"))
        return 0
    end, { group = "Project", usage = "gcpkg set PORT:KEY=VAL...", help = "persist per-package options in gcpkg.yaml", port_id = portId })

    bus.register_command("remove", function(o, cfg, env)
        local paths = require("gcpkg.paths")
        local ws = require("gcpkg.workspace")
        local specs = tail(o.positional, 2)
        if #specs == 0 then error("remove needs at least one package name") end
        if env.project_dir and not o.global then paths.allow_root(env.project_dir) end
        ws.remove(env.project_dir, specs, { roots = cfg.ports, storeRoot = cfg.store.root, global = o.global })
        return 0
    end, { group = "Project", usage = "gcpkg remove NAME...", help = "remove dependencies from project", port_id = portId })

    bus.register_command("list", function(o, cfg, env)
        local ws = require("gcpkg.workspace")
        local d = env.resolve_project_dir(o)
        local root = ws.find_root(d)
        if not root then error("not inside a gcpkg project: " .. d) end
        ws.list(root, { storeRoot = cfg.store.root, roots = cfg.ports })
        return 0
    end, { group = "Project", usage = "gcpkg list [DIR]", help = "show project dependencies & lock state", port_id = portId })

    bus.register_command("versions", function(o, cfg)
        local ws = require("gcpkg.workspace")
        local name = o.positional[2]
        if not name then error("versions needs a port name") end
        ws.describe_versions(name, cfg.ports)
        return 0
    end, { group = "Project", usage = "gcpkg versions PORT", help = "list versions & dynamic URL template for a port", port_id = portId })

    bus.register_command("build", function(o, cfg, env)
        local paths = require("gcpkg.paths")
        local pdir = env.resolve_project_dir(o)
        paths.allow_root(pdir)
        require("gcpkg.project").build(pdir, cfg, {
            system = o.system, systems = o.systems, cmd = o.cmd, dry_run = o.dry_run,
        })
        return 0
    end, { group = "Build", usage = "gcpkg build [PROJECT_DIR]", help = "build a project and generate merged compdb", port_id = portId })

    bus.register_command("workspace", function(o, cfg)
        local util = require("gcpkg.util")
        local paths = require("gcpkg.paths")
        local meta = require("gcpkg.meta")
        local log = require("gcpkg.log")
        local sub = o.positional[2]
        if not sub then error("workspace needs a subcommand (new/add/remove/list/graph/status/sync/update/pin/build/inject/submodule)") end
        local root = sub ~= "new" and managed_root(o) or nil
        if sub == "new" then
            local d = o.positional[3] or o.dir
            if not d then error("workspace new needs a directory") end
            paths.allow_root(util.abs(d))
            meta.init(d, o.name)
            return 0
        end
        paths.allow_root(root)
        if sub == "add" then
            local name = o.name or o.positional[3]
            if not name then error("workspace add needs --name=NAME") end
            local cmds = util.deepcopy(o.commands or {})
            if o.cmd and o.cmd ~= "" then
                local rawSys = tostring(o.system or o.systems or "")
                local firstSys = rawSys:match("^([^,%s]+)") or "all"
                cmds[firstSys:lower()] = o.cmd
            end
            meta.add(root, {
                name = name, url = o.url, path = o.path, ref = o.ref,
                commit = o.commit, submodules = o.submodules,
                system = o.system or o.systems, depends = o.depends,
                packages = o.packages, commands = cmds,
            })
            return 0
        elseif sub == "remove" then
            local name = o.positional[3] or o.name
            if not name then error("workspace remove needs a repo name") end
            meta.remove(root, name)
            return 0
        elseif sub == "list" then return meta.list(root, cfg, o)
        elseif sub == "graph" then return meta.graph(root, cfg, o)
        elseif sub == "status" then return meta.status(root, cfg, o)
        elseif sub == "sync" or sub == "update" then
            meta.sync(root, cfg, util.merge(o, { update = (sub == "update" or o.update == true), force = o.force }))
            return 0
        elseif sub == "pin" then
            local name, sha = o.positional[3], o.positional[4]
            if not name then error("workspace pin needs a repo name") end
            meta.pin(root, name, sha, { unpin = o.unpin })
            return 0
        elseif sub == "build" then
            meta.build(root, cfg, util.merge(o, { only = o.only or o.positional[3], dry_run = o.dry_run, cmd = o.cmd }))
            return 0
        elseif sub == "inject" then
            local repo = o.repo or o.only or o.positional[3]
            meta.inject(root, cfg, util.merge(o, { only = repo, repo = repo }))
            return 0
        elseif sub == "submodule" then
            local action = o.positional[3]
            local repo = o.repo or o.positional[4]
            if not action then error("workspace submodule needs status|sync|pin|add") end
            return meta.submodule(root, action, util.merge(o, { repo = repo }))
        end
        error("unknown workspace subcommand: " .. tostring(sub))
    end, { group = "Workspace", usage = "gcpkg workspace <subcommand> ...", help = "manage multi-repo workspaces", port_id = portId })

    bus.register_command("sync", function(o, cfg)
        local util = require("gcpkg.util")
        local paths = require("gcpkg.paths")
        local meta = require("gcpkg.meta")
        local mr = managed_root(o)
        paths.allow_root(mr)
        meta.sync(mr, cfg, util.merge(o, { update = o.update == true }))
        return 0
    end, { group = "Workspace", usage = "gcpkg sync [-C DIR]", help = "sync managed workspace repos", port_id = portId })

    bus.register_command("update", function(o, cfg)
        local util = require("gcpkg.util")
        local paths = require("gcpkg.paths")
        local meta = require("gcpkg.meta")
        local mr = managed_root(o)
        paths.allow_root(mr)
        meta.sync(mr, cfg, util.merge(o, { update = true }))
        return 0
    end, { group = "Workspace", usage = "gcpkg update [-C DIR]", help = "update managed workspace repos", port_id = portId })

    bus.register_command("status", function(o, cfg)
        return require("gcpkg.meta").status(managed_root(o), cfg, o)
    end, { group = "Workspace", usage = "gcpkg status [-C DIR]", help = "show managed workspace status", port_id = portId })

    bus.register_command("tree", function(o, cfg)
        return require("gcpkg.meta").graph(managed_root(o), cfg, o)
    end, { group = "Workspace", usage = "gcpkg tree [-C DIR]", help = "show managed workspace dependency graph", port_id = portId })

    bus.register_command("port", function(o, _, env)
        local util = require("gcpkg.util")
        local fs = require("gcpkg.fs")
        local paths = require("gcpkg.paths")
        local ws = require("gcpkg.workspace")
        local log = require("gcpkg.log")
        if o.positional[2] ~= "new" then error("unknown port subcommand (expected `gcpkg port new NAME`)") end
        local name = o.positional[3]
        if not name then error("port new needs a name") end
        local pubRoot = util.abs((env.public_roots or {})[1] or fs.cwd())
        paths.allow_root(pubRoot)
        local d = util.join(pubRoot, name)
        if fs.exists(util.join(d, "build.lua")) then error("port already exists: " .. d) end
        ws.scaffold_port(d, name)
        log.step("created port " .. d)
        return 0
    end, { group = "Registry", usage = "gcpkg port new NAME", help = "scaffold build.lua + features.yaml", port_id = portId })
end

return M
