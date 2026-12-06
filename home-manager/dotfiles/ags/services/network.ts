import { createState } from "gnim"
import { execAsync } from "ags/process"

export interface WifiState {
  enabled: boolean
  connected: boolean
  ssid: string
  band: string
}

export interface HotspotState {
  active: boolean
  ssid: string
  device: string
  clients?: number
}

export interface BluetoothState {
  enabled: boolean
  connectedDevice: string
}

const [wifiState, setWifiState] = createState<WifiState>({
  enabled: true,
  connected: false,
  ssid: "Disconnected",
  band: "",
})

const [hotspotState, setHotspotState] = createState<HotspotState>({
  active: false,
  ssid: "Off",
  device: "",
  clients: 0,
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
        "echo '---DIY-HOTSPOT---'",
        "sudo -n /usr/local/bin/diy-hotspot status 2>/dev/null || true",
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
        "echo '---WIFI-FREQ---'",
        "nmcli -t -f DEVICE,TYPE,STATE device | awk -F: '$2==\"wifi\" && $3==\"connected\" && $1!=\"ap0\" {print $1}' | while IFS= read -r wdev; do",
        '  printf "DEV:%s\\n" "$wdev"',
        '  iw dev "$wdev" info 2>/dev/null || iw dev "$wdev" link 2>/dev/null || true',
        "done",
      ].join("\n"),
    ])

    const [devSection = "", afterDev = ""] = out.split("---DIY-HOTSPOT---\n")
    const [diySection = "", rest = ""] = afterDev.split("---ACTIVE-WIFI---\n")
    const [activeSection = "", afterActive = ""] = rest.split("---RADIO---\n")
    const [radioSection = "", freqSection = ""] = afterActive.split("---WIFI-FREQ---\n")

    let apActive = false
    let apSsid = "Off"
    let apDevice = ""
    let apConnName = ""
    let apClients = 0

    const diyRaw = diySection.trim()
    if (diyRaw.startsWith("{")) {
      try {
        const parsed = JSON.parse(diyRaw) as {
          active?: boolean
          ssid?: string
          iface?: string
          clients?: number
        }
        apActive = Boolean(parsed.active)
        apSsid = parsed.ssid?.trim() || "Hotspot"
        apDevice = parsed.iface?.trim() || "ap0"
        apClients = typeof parsed.clients === "number" ? parsed.clients : 0
      } catch {}
    } else {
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
    }

    activeHotspotConn = apActive ? apConnName : ""
    setHotspotState({
      active: apActive,
      ssid: apActive ? apSsid : "Off",
      device: apActive ? apDevice : "",
      clients: apActive ? apClients : 0,
    })

    let isConnected = false
    let currentSsid = "Disconnected"
    let wifiDev = ""

    for (const line of devSection.trim().split("\n")) {
      const parts = line.split(":")
      const devName = parts[0] || ""
      if (parts[1] === "wifi" && parts[2] === "connected" && devName !== "ap0" && devName !== apDevice) {
        isConnected = true
        wifiDev = devName
        currentSsid = parts.slice(3).join(":") || "Connected"
        break
      }
    }

    const isEnabled = radioSection.trim() === "enabled"

    let band = ""
    if (isEnabled && isConnected && wifiDev) {
      let inTargetDev = false
      for (const line of freqSection.split("\n")) {
        const trimmed = line.trim()
        if (trimmed.startsWith("DEV:")) {
          inTargetDev = trimmed.slice(4).trim() === wifiDev
          continue
        }
        if (!inTargetDev) continue
        const m = trimmed.match(/\((\d+(?:\.\d+)?)\s*MHz\)/) || trimmed.match(/freq:\s*(\d+(?:\.\d+)?)/)
        if (m && m[1]) {
          const freq = parseFloat(m[1])
          if (freq >= 5925) band = "6 GHz"
          else if (freq >= 5000) band = "5 GHz"
          else if (freq >= 2400) band = "2.4 GHz"
          break
        }
      }
    }

    setWifiState({
      enabled: isEnabled,
      connected: isConnected,
      ssid: isEnabled ? (isConnected ? currentSsid : "Disconnected") : "Disabled",
      band,
    })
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
    await execAsync(["sudo", "-n", "/usr/local/bin/diy-hotspot", "toggle"])
    await updateNetwork()
    const current = hotspotState.peek()
    if (current.active) {
      await execAsync([
        "notify-send",
        "Hotspot: ON",
        `SSID: ${current.ssid}\nRight-click tile to copy password`,
      ]).catch(() => {})
    } else {
      await execAsync(["notify-send", "Hotspot", "Hotspot: OFF"]).catch(() => {})
    }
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
      const psk = (
        await execAsync(["sudo", "-n", "/usr/local/bin/diy-hotspot", "password"])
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
      [
        "if command -v wihotspot >/dev/null 2>&1; then",
        "  wihotspot",
        "else",
        "  kitty --title 'Hotspot Settings' -e sh -c '",
        "    printf \"New Hotspot SSID: \"; IFS= read -r ssid;",
        "    printf \"New Passphrase (>=8 chars): \"; stty -echo; IFS= read -r pass; stty echo; echo;",
        "    sudo -n /usr/local/bin/diy-hotspot set \"$ssid\" \"$pass\" && echo \"Updated!\" || echo \"Failed.\";",
        "    sleep 1.5'",
        "fi",
      ].join("\n"),
    ])
    await updateNetwork()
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
