-- Centralized touchpad & mouse-wheel scroll synchronization profile
-- Single source of truth for base scroll factors, touchpad device tuning,
-- and per-app-class scroll_touchpad normalization rules.

local M = {}

local CLASS_RATIOS = {
    {
        name = "scroll-sync-chromium",
        class = "^(brave-browser|microsoft-edge|chromium|google-chrome|code|Code|antigravity|Antigravity|electron)$",
        ratio = 0.45,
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
                scroll_factor = base_tp,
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

    -- GTK/Qt apps inherit base_tp directly at ratio 1.00.
    for _, rule in ipairs(CLASS_RATIOS) do
        hl.window_rule({
            name = rule.name,
            match = { class = rule.class },
            scroll_touchpad = tonumber(string.format("%.2f", base_tp * rule.ratio)),
        })
    end
end

return M
