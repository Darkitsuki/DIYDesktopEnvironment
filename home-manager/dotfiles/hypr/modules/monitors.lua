-- Monitor configuration and default workspace assignment
-- Optional explicit primary/external outputs come from machine-config.env;
-- otherwise the fallback rule applies preferred/auto defaults to all outputs.

local function env_nonempty(name, default_val)
  local v = os.getenv(name)
  if v and v ~= "" then
    return v
  end
  return default_val
end

local primary_monitor = env_nonempty("DIY_PRIMARY_MONITOR", "")
if primary_monitor ~= "" then
  hl.monitor({
    output   = primary_monitor,
    mode     = env_nonempty("DIY_PRIMARY_MONITOR_MODE", "preferred"),
    position = env_nonempty("DIY_PRIMARY_MONITOR_POS", "0x0"),
    scale    = tonumber(env_nonempty("DIY_PRIMARY_MONITOR_SCALE", "1")) or 1,
  })
end

local external_monitor = env_nonempty("DIY_EXTERNAL_MONITOR", "")
if external_monitor ~= "" then
  hl.monitor({
    output   = external_monitor,
    mode     = env_nonempty("DIY_EXTERNAL_MONITOR_MODE", "preferred"),
    position = env_nonempty("DIY_EXTERNAL_MONITOR_POS", "auto"),
    scale    = tonumber(env_nonempty("DIY_EXTERNAL_MONITOR_SCALE", "1")) or 1,
    bitdepth = tonumber(env_nonempty("DIY_EXTERNAL_MONITOR_BITDEPTH", "8")) or 8,
    cm       = env_nonempty("DIY_EXTERNAL_MONITOR_CM", "srgb"),
  })
end

-- Fallback monitor rule (https://wiki.hypr.land/Configuring/Basics/Monitors/)
hl.monitor({
  output   = "",
  mode     = "preferred",
  position = "auto",
  scale    = 1,
})

-- Persistent default workspace 1 (pinned to primary_monitor when configured)
local ws1_rule = {
  workspace  = "1",
  default    = true,
  persistent = true,
}
if primary_monitor ~= "" then
  ws1_rule.monitor = primary_monitor
end
hl.workspace_rule(ws1_rule)
