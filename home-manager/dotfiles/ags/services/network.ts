import { createState } from "gnim"
import { execAsync } from "ags/process"

export interface WifiState {
  enabled: boolean
  connected: boolean
  ssid: string
}

export interface HotspotState {
  active: boolean
  ssid: string
  device: string
}

export interface BluetoothState {
  enabled: boolean
  connectedDevice: string
}

const [wifiState, setWifiState] = createState<WifiState>({
  enabled: true,
  connected: false,
  ssid: "Disconnected",
})

const [hotspotState, setHotspotState] = createState<HotspotState>({
  active: false,
  ssid: "Off",
  device: "",
})

const [btState, setBtState] = createState<BluetoothState>({
  enabled: false,
  connectedDevice: "Off",
})

const [profileState, setProfileState] = createState<string>("balanced")

let activeHotspotConn = ""

export const wifi = wifiState
export const hotspot = hotspotState
export const bluetooth = btState
export const powerProfile = profileState

export async function updateNetwork() {
  try {
    const out = await execAsync([
      "sh",
      "-c",
      [
        "nmcli -t -f DEVICE,TYPE,STATE,CONNECTION device",
        "echo '---ACTIVE-WIFI---'",
        "nmcli -t -f TYPE,DEVICE,UUID connection show --active | while IFS=: read -r ctype cdev cuuid; do",
        '  if [ "$ctype" = "802-11-wireless" ]; then',
        '    mode=$(nmcli -g 802-11-wireless.mode connection show uuid "$cuuid" 2>/dev/null || true)',
        '    ssid=$(nmcli -g 802-11-wireless.ssid connection show uuid "$cuuid" 2>/dev/null || true)',
        '    cname=$(nmcli -g connection.id connection show uuid "$cuuid" 2>/dev/null || true)',
        "    printf '%s\\t%s\\t%s\\t%s\\n' \"$cdev\" \"$mode\" \"$ssid\" \"$cname\"",
        "  fi",
        "done",
        "echo '---RADIO---'",
        "nmcli radio wifi",
      ].join("\n"),
    ])

    const [devSection = "", rest = ""] = out.split("---ACTIVE-WIFI---\n")
    const [activeSection = "", radioSection = ""] = rest.split("---RADIO---\n")

    let apActive = false
    let apSsid = "Off"
    let apDevice = ""
    let apConnName = ""

    for (const line of activeSection.trim().split("\n")) {
      if (!line) continue
      const [cdev = "", mode = "", ssid = "", cname = ""] = line.split("\t")
      if (mode.trim() === "ap") {
        apActive = true
        apDevice = cdev.trim()
        apSsid = ssid.trim() || cname.trim() || "Hotspot"
        apConnName = cname.trim() || apSsid
        break
      }
    }

    activeHotspotConn = apActive ? apConnName : ""
    setHotspotState({
      active: apActive,
      ssid: apActive ? apSsid : "Off",
      device: apActive ? apDevice : "",
    })

    let isConnected = false
    let currentSsid = "Disconnected"

    for (const line of devSection.trim().split("\n")) {
      const parts = line.split(":")
      if (parts[1] === "wifi" && parts[2] === "connected") {
        isConnected = true
        currentSsid = parts.slice(3).join(":") || "Connected"
        break
      }
    }

    const isEnabled = radioSection.trim() === "enabled"

    if (apActive) {
      setWifiState({
        enabled: isEnabled,
        connected: false,
        ssid: "Hotspot AP",
      })
    } else {
      setWifiState({
        enabled: isEnabled,
        connected: isConnected,
        ssid: isEnabled ? (isConnected ? currentSsid : "Disconnected") : "Disabled",
      })
    }
  } catch {}
}

export async function updateWifi() {
  await updateNetwork()
}

export async function updateHotspot() {
  await updateNetwork()
}

export async function toggleHotspot() {
  try {
    await updateNetwork()
    const current = hotspotState.peek()

    if (current.active) {
      const targetConn = activeHotspotConn || "Hotspot"
      await execAsync(["nmcli", "connection", "down", targetConn])
      await execAsync(["notify-send", "Hotspot", "Hotspot: OFF"]).catch(() => {})
      await updateNetwork()
      return
    }

    const res = await execAsync([
      "sh",
      "-c",
      [
        "dev=$(nmcli -t -f DEVICE,TYPE device | awk -F: '$2==\"wifi\" && $1!=\"\" {print $1; exit}')",
        'if [ -z "$dev" ]; then',
        '  echo "No Wi-Fi interface found" >&2',
        "  exit 1",
        "fi",
        "if nmcli -t -f NAME connection show | grep -Fxq Hotspot; then",
        "  nmcli connection up Hotspot >/dev/null",
        "else",
        '  ssid="${DIY_HOTSPOT_SSID:-$(hostname)-Hotspot}"',
        '  if [ -n "${DIY_HOTSPOT_PASSWORD:-}" ]; then',
        '    nmcli device wifi hotspot ifname "$dev" con-name Hotspot ssid "$ssid" password "$DIY_HOTSPOT_PASSWORD" >/dev/null',
        "  else",
        '    nmcli device wifi hotspot ifname "$dev" con-name Hotspot ssid "$ssid" >/dev/null',
        "  fi",
        "fi",
        "nmcli -s -g 802-11-wireless.ssid connection show Hotspot",
      ].join("\n"),
    ])

    const activeSsid = res.trim().split("\n")[0] || "Hotspot"
    await execAsync([
      "notify-send",
      "Hotspot: ON",
      `SSID: ${activeSsid}\nRight-click tile to copy password`,
    ]).catch(() => {})
    await updateNetwork()
  } catch (e) {
    console.error("toggleHotspot error:", e)
    const msg = e instanceof Error ? e.message : String(e)
    const concise = msg.trim().split("\n").pop() || "Failed to toggle hotspot"
    await execAsync(["notify-send", "-u", "critical", "Hotspot Error", concise]).catch(() => {})
    await updateNetwork()
  }
}

export async function openHotspotEditor() {
  try {
    const current = hotspotState.peek()
    if (current.active) {
      const targetConn = activeHotspotConn || "Hotspot"
      const psk = (
        await execAsync([
          "nmcli",
          "-s",
          "-g",
          "802-11-wireless-security.psk",
          "connection",
          "show",
          targetConn,
        ])
      ).trim()
      if (psk) {
        await execAsync(["wl-copy", psk])
        await execAsync([
          "notify-send",
          "Hotspot Password Copied",
          `Password for "${current.ssid}" copied to clipboard`,
        ]).catch(() => {})
      } else {
        await execAsync([
          "notify-send",
          "Hotspot",
          `No password configured for "${current.ssid}"`,
        ]).catch(() => {})
      }
      return
    }

    await execAsync([
      "sh",
      "-c",
      "command -v nm-connection-editor >/dev/null 2>&1 && nm-connection-editor || kitty --title nmtui -e nmtui",
    ])
  } catch (e) {
    console.error("openHotspotEditor error:", e)
  }
}

export async function toggleWifi() {
  try {
    const cur = (await execAsync(["nmcli", "radio", "wifi"])).trim()
    if (cur === "enabled") {
      await execAsync(["nmcli", "radio", "wifi", "off"])
    } else {
      await execAsync(["nmcli", "radio", "wifi", "on"])
    }
    await updateWifi()
  } catch (e) {
    console.error("toggleWifi error:", e)
  }
}

export async function openWifiEditor() {
  try {
    await execAsync(["kitty", "--title", "nmtui", "-e", "nmtui"])
  } catch (e) {
    console.error("openWifiEditor error:", e)
  }
}

export async function updateBluetooth() {
  try {
    const rfOut = await execAsync(["rfkill", "list", "bluetooth"])
    const isBlocked = rfOut.includes("Soft blocked: yes") || rfOut.includes("Hard blocked: yes")
    const isEnabled = !isBlocked

    // Check if bluetoothctl is available
    let deviceName = isEnabled ? "On" : "Off"
    try {
      const btOut = await execAsync(["sh", "-c", "command -v bluetoothctl >/dev/null 2>&1 && bluetoothctl info || true"])
      const nameMatch = btOut.match(/Name:\s+(.+)/)
      if (nameMatch && nameMatch[1]) {
        deviceName = nameMatch[1].trim()
      }
    } catch {}

    setBtState({
      enabled: isEnabled,
      connectedDevice: deviceName,
    })
  } catch {
    setBtState({ enabled: false, connectedDevice: "Off" })
  }
}

export async function toggleBluetooth() {
  try {
    const curEnabled = btState.peek().enabled
    if (curEnabled) {
      await execAsync(["sh", "-c", "command -v bluetoothctl >/dev/null 2>&1 && bluetoothctl power off || rfkill block bluetooth"])
    } else {
      await execAsync(["sh", "-c", "command -v bluetoothctl >/dev/null 2>&1 && bluetoothctl power on || rfkill unblock bluetooth"])
    }
    await updateBluetooth()
  } catch (e) {
    console.error("toggleBluetooth error:", e)
  }
}

export async function openBluetoothManager() {
  try {
    await execAsync(["sh", "-c", "command -v blueman-manager >/dev/null 2>&1 && blueman-manager || notify-send 'Bluetooth' 'blueman-manager not installed'"])
  } catch (e) {
    console.error("openBluetoothManager error:", e)
  }
}

export async function updatePowerProfile() {
  try {
    const out = (await execAsync(["powerprofilesctl", "get"])).trim()
    if (out) setProfileState(out)
  } catch {}
}

export async function cyclePowerProfile() {
  try {
    const cur = profileState.peek()
    const next = cur === "balanced" ? "performance" : cur === "performance" ? "power-saver" : "balanced"
    await execAsync(["powerprofilesctl", "set", next])
    setProfileState(next)
  } catch (e) {
    console.error("cyclePowerProfile error:", e)
  }
}

// Initial fetch & intervals
updateNetwork()
updateBluetooth()
updatePowerProfile()

setInterval(updateNetwork, 2500)
setInterval(updateBluetooth, 3500)
setInterval(updatePowerProfile, 3000)
