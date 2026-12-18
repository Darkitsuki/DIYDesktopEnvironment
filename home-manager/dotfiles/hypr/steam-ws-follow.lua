-- Automatic Steam-game workspace following for Hyprland 0.57.2+ Lua.
-- Routes newly opened Steam game windows silently to the workspace where Steam
-- is currently open (Tier 1) or was just closed to tray within the grace window
-- (Tier 2), while leaving games on the current workspace when Steam has been
-- running headless in the tray (Tier 3).

local M = {}

-- Lua patterns matched against lowercase window class.
-- Add native Linux game classes here as needed.
M.GAME_CLASS_PATTERNS = {
    "^steam_app_%d+$",
    "^gamescope$",
}

M.DEFAULT_TRAY_GRACE_SEC = 90
M.DEFAULT_LAUNCH_TTL_SEC = 45

local function regular_ws_id(ws)
    if ws == nil then
        return nil
    end
    local id = ws.id
    if type(id) ~= "number" or id <= 0 then
        return nil
    end
    if ws.special == true then
        return nil
    end
    return id
end

function M.is_steam_window(win)
    if win == nil or type(win.class) ~= "string" then
        return false
    end
    return win.class:lower() == "steam"
end

function M.is_game_class(cls, patterns)
    if type(cls) ~= "string" or cls == "" then
        return false
    end
    if cls == "steam" or cls:lower():find("steamwebhelper", 1, true) then
        return false
    end
    local lower_cls = cls:lower()
    local list = patterns or M.GAME_CLASS_PATTERNS
    for _, pat in ipairs(list) do
        if lower_cls:match(pat) then
            return true
        end
    end
    return false
end

-- Find the regular workspace (> 0) of an open Steam window.
-- When multiple `class == "steam"` windows exist, prefer title == "Steam".
function M.find_steam_workspace(windows, exclude_addr)
    if type(windows) ~= "table" then
        return nil
    end
    local fallback_ws = nil
    for _, w in ipairs(windows) do
        if M.is_steam_window(w) and (exclude_addr == nil or w.address ~= exclude_addr) then
            local ws_id = regular_ws_id(w.workspace)
            if ws_id then
                if w.title == "Steam" then
                    return ws_id
                end
                if fallback_ws == nil then
                    fallback_ws = ws_id
                end
            end
        end
    end
    return fallback_ws
end

-- Pure stateful tracker (unit-testable outside Hyprland and used live in M.apply).
function M.create_tracker(opts)
    opts = opts or {}
    local tray_grace_sec = opts.tray_grace_sec or M.DEFAULT_TRAY_GRACE_SEC
    local launch_ttl_sec = opts.launch_ttl_sec or M.DEFAULT_LAUNCH_TTL_SEC
    local patterns = opts.game_class_patterns or M.GAME_CLASS_PATTERNS
    local now_fn = opts.now or os.time
    local get_windows_fn = opts.get_windows or function() return {} end
    local move_silent_fn = opts.move_silent or function() end

    local tracker = {
        last_steam_ws = nil,
        last_steam_closed_at = nil,
        pending_steam_launch = nil,
        tray_grace_sec = tray_grace_sec,
        launch_ttl_sec = launch_ttl_sec,
    }

    function tracker:note_steam_launch(ws_id)
        if type(ws_id) ~= "number" or ws_id <= 0 then
            return nil
        end
        self.pending_steam_launch = {
            ws = ws_id,
            at = now_fn(),
        }
        return self.pending_steam_launch
    end

    function tracker:clear_pending_steam_launch()
        self.pending_steam_launch = nil
    end

    function tracker:seed()
        local ws_id = M.find_steam_workspace(get_windows_fn())
        if ws_id then
            self.last_steam_ws = ws_id
            self.last_steam_closed_at = nil
        end
        return ws_id
    end

    function tracker:on_window_open(win)
        if win == nil then
            return nil
        end

        if M.is_steam_window(win) then
            local pending = self.pending_steam_launch
            if pending and type(pending.ws) == "number" and pending.ws > 0 and type(pending.at) == "number" then
                local elapsed = now_fn() - pending.at
                if elapsed >= 0 and elapsed <= self.launch_ttl_sec then
                    local win_ws = regular_ws_id(win.workspace)
                    self.last_steam_ws = pending.ws
                    self.last_steam_closed_at = nil
                    if win_ws ~= pending.ws then
                        move_silent_fn(win, pending.ws)
                        return pending.ws
                    end
                    return nil
                else
                    self.pending_steam_launch = nil
                end
            end

            local ws_id = regular_ws_id(win.workspace)
            if ws_id then
                self.last_steam_ws = ws_id
                self.last_steam_closed_at = nil
            end
            return nil
        end

        if not M.is_game_class(win.class, patterns) then
            return nil
        end

        local game_ws = regular_ws_id(win.workspace)

        -- Tier 1: Steam window currently open on a regular workspace
        local open_steam_ws = M.find_steam_workspace(get_windows_fn())
        if open_steam_ws then
            self.last_steam_ws = open_steam_ws
            self.last_steam_closed_at = nil
            if open_steam_ws ~= game_ws then
                move_silent_fn(win, open_steam_ws)
                return open_steam_ws
            end
            return nil
        end

        -- Tier 2: Steam recently closed to tray within grace window
        if self.last_steam_ws and self.last_steam_ws > 0 and self.last_steam_closed_at then
            local elapsed = now_fn() - self.last_steam_closed_at
            if elapsed >= 0 and elapsed <= self.tray_grace_sec then
                if self.last_steam_ws ~= game_ws then
                    move_silent_fn(win, self.last_steam_ws)
                    return self.last_steam_ws
                end
                return nil
            end
        end

        -- Tier 3: Steam in tray > grace window or unseen -> leave on current workspace
        return nil
    end

    function tracker:on_window_move(win, target_ws)
        if not M.is_steam_window(win) then
            return
        end
        local ws_id = regular_ws_id(target_ws) or regular_ws_id(win.workspace)
        if ws_id then
            if self.pending_steam_launch and ws_id ~= self.pending_steam_launch.ws then
                self.pending_steam_launch = nil
            end
            self.last_steam_ws = ws_id
            self.last_steam_closed_at = nil
        end
    end

    function tracker:on_window_close(win)
        if not M.is_steam_window(win) then
            return
        end
        local closing_ws = regular_ws_id(win.workspace)
        if closing_ws then
            self.last_steam_ws = closing_ws
        end

        local remaining_ws = M.find_steam_workspace(get_windows_fn(), win.address)
        if remaining_ws then
            self.last_steam_ws = remaining_ws
            self.last_steam_closed_at = nil
        else
            self.last_steam_closed_at = now_fn()
        end
    end

    return tracker
end

local active_subs = {}

local function cleanup_subs()
    for _, sub in ipairs(active_subs) do
        if sub and sub.remove then
            pcall(function() sub:remove() end)
        end
    end
    active_subs = {}
end

function M.note_steam_launch(ws_id)
    if M._tracker then
        return M._tracker:note_steam_launch(ws_id)
    end
    return nil
end

function M.clear_pending_steam_launch()
    if M._tracker then
        M._tracker:clear_pending_steam_launch()
    end
end

function M.apply(cfg)
    cfg = cfg or {}
    cleanup_subs()

    local tracker = M.create_tracker({
        tray_grace_sec = cfg.tray_grace_sec or M.DEFAULT_TRAY_GRACE_SEC,
        launch_ttl_sec = cfg.launch_ttl_sec or M.DEFAULT_LAUNCH_TTL_SEC,
        game_class_patterns = cfg.game_class_patterns or M.GAME_CLASS_PATTERNS,
        now = os.time,
        get_windows = function()
            local ok, wins = pcall(hl.get_windows)
            return ok and wins or {}
        end,
        move_silent = function(win, target_ws)
            if not win or type(win.address) ~= "string" or win.address == "" then
                return
            end
            if type(target_ws) ~= "number" or target_ws <= 0 then
                return
            end
            pcall(function()
                hl.dispatch(hl.dsp.window.move({
                    workspace = target_ws,
                    window = "address:" .. win.address,
                    silent = true,
                }))
            end)
        end,
    })

    pcall(function() tracker:seed() end)

    table.insert(active_subs, hl.on("window.open", function(win)
        pcall(function() tracker:on_window_open(win) end)
    end))

    table.insert(active_subs, hl.on("window.move_to_workspace", function(win, ws)
        pcall(function() tracker:on_window_move(win, ws) end)
    end))

    table.insert(active_subs, hl.on("window.close", function(win)
        pcall(function() tracker:on_window_close(win) end)
    end))

    table.insert(active_subs, hl.on("config.unload", function()
        cleanup_subs()
    end))

    M._tracker = tracker
    return tracker
end

return M
