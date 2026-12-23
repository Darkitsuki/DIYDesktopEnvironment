-- Centralized touchpad & mouse-wheel scroll synchronization profile
-- Single source of truth for base scroll factors, touchpad device tuning,
-- and per-app-class scroll_touchpad normalization rules.

local M = {}

local active_rules = {}
local current_base_tp = 0.5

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

local RULE_DEFAULTS = {}
local current_ratios = {}
for _, rule in ipairs(CLASS_RATIOS) do
    RULE_DEFAULTS[rule.name] = rule.ratio
    current_ratios[rule.name] = rule.ratio
end

local function clamp_base_tp(v)
    local raw = tonumber(v) or 0.5
    if raw < 0.1 then
        raw = 0.1
    elseif raw > 2.0 then
        raw = 2.0
    end
    return tonumber(string.format("%.1f", raw)) or 0.5
end

local function clamp_ratio(v, fallback)
    local raw = tonumber(v) or fallback
    if raw < 0.05 then
        raw = 0.05
    elseif raw > 3.00 then
        raw = 3.00
    end
    return tonumber(string.format("%.2f", raw)) or fallback
end

local function reset_ratio_table()
    for name, def_val in pairs(RULE_DEFAULTS) do
        current_ratios[name] = def_val
    end
end

local function apply_rules()
    hl.config({
        input = {
            touchpad = {
                scroll_factor = current_base_tp,
            },
        },
    })

    for _, handle in ipairs(active_rules) do
        pcall(function()
            handle:set_enabled(false)
        end)
    end
    active_rules = {}

    -- GTK/Qt apps inherit current_base_tp directly at ratio 1.00.
    for _, rule in ipairs(CLASS_RATIOS) do
        local r = current_ratios[rule.name] or rule.ratio
        local handle = hl.window_rule({
            name = rule.name,
            match = { class = rule.class },
            scroll_touchpad = tonumber(string.format("%.2f", current_base_tp * r)),
            enabled = true,
        })
        if handle then
            active_rules[#active_rules + 1] = handle
        end
    end
end

function M.set_base_touchpad(base_tp)
    current_base_tp = clamp_base_tp(base_tp)
    apply_rules()
end

function M.set_rule_ratio(rule_name, ratio)
    local def_val = RULE_DEFAULTS[rule_name]
    if def_val == nil then
        return false
    end
    current_ratios[rule_name] = clamp_ratio(ratio, def_val)
    apply_rules()
    return true
end

function M.set_state(base_tp, ratios_table)
    if base_tp ~= nil then
        current_base_tp = clamp_base_tp(base_tp)
    end
    reset_ratio_table()
    if type(ratios_table) == "table" then
        for name, val in pairs(ratios_table) do
            local def_val = RULE_DEFAULTS[name]
            if def_val ~= nil then
                current_ratios[name] = clamp_ratio(val, def_val)
            end
        end
    end
    apply_rules()
end

function M.reset_ratios()
    reset_ratio_table()
    apply_rules()
end

function M.apply(cfg)
    cfg = cfg or {}

    local base_mouse = cfg.base_mouse or 1.0
    local base_tp = cfg.base_touchpad or 0.5
    local natural_scroll = true
    if cfg.natural_scroll ~= nil then
        natural_scroll = cfg.natural_scroll
    end

    reset_ratio_table()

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
