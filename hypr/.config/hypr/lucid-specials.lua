-- written by Lucid Settings > Workspaces, and rewritten on every change there
return {
    keep = true,
    hide_on_switch = false,
    dim = 0.2,
    blur = false,
    gaps = 0,
    workspaces = {
        special = { enabled = true, apps = {} },
        music = { enabled = true, apps = {} },
        comms = { enabled = true, apps = {
            { name = "Discord", cmd = "exec '/usr/bin/discord' '--url' '--'", class = { "discord" } },
        } },
        todo = { enabled = true, apps = {} },
        sysmon = { enabled = true, apps = {} },
    },
}
