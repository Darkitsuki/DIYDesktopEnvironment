-- Centralized touchpad & mouse-wheel scroll synchronization profile
-- Single source of truth for base scroll factors, touchpad device tuning,
-- and per-app-class scroll_touchpad normalization rules.

local M = {}

local active_rules = {}

local CLASS_RATIOS = {
    {
        name = "scroll-sync-chromium",
        class = "^(brave-browser|microsoft-edge|chromium|google-chrome|code|Code|antigravity|Antigravity|electron)$",
        ratio = 0.2,
    },
    {
        name = "scroll-sync-firefox",
        class = "^(firefox|zen|zen-alpha)$",
        ratio = 0.70,
    },
    {
        name = "scroll-sync-terminal",
        class = "^(kitty|Alacritty|foot)$",
        ratio = 1.40,
    },
}

function M.set_base_touchpad(base_tp)
    local raw = tonumber(base_tp) or 0.5
    if raw < 0.1 then
        raw = 0.1
    elseif raw > 2.0 then
        raw = 2.0
    end
    local val = tonumber(string.format("%.1f", raw)) or 0.5

    hl.config({
        input = {
            touchpad = {
                scroll_factor = val,
            },
        },
    })

    for _, handle in ipairs(active_rules) do
        pcall(function()
            handle:set_enabled(false)
        end)
    end
    active_rules = {}

    -- GTK/Qt apps inherit val directly at ratio 1.00.
    for _, rule in ipairs(CLASS_RATIOS) do
        local handle = hl.window_rule({
            name = rule.name,
            match = { class = rule.class },
            scroll_touchpad = tonumber(string.format("%.2f", val * rule.ratio)),
            enabled = true,
        })
        if handle then
            active_rules[#active_rules + 1] = handle
        end
    end
end

function M.apply(cfg)
    cfg = cfg or {}

    local base_mouse = cfg.base_mouse or 1.0
    local base_tp = cfg.base_touchpad or 0.5
    local natural_scroll = true
    if cfg.natural_scroll ~= nil then
        natural_scroll = cfg.natural_scroll
    end

    hl.config({
        input = {
            scroll_factor = base_mouse,
            touchpad = {
                natural_scroll = natural_scroll,
            },
        },
    })

    if cfg.touchpad_device and cfg.touchpad_device ~= "" then
        hl.device({
            name = cfg.touchpad_device,
            sensitivity = cfg.touchpad_sensitivity or 0.5,
            accel_profile = cfg.touchpad_accel or "flat",
        })
    end

    M.set_base_touchpad(base_tp)
end

return M
