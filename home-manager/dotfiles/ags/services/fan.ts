import app from "ags/gtk4/app"
import { Accessor, createState } from "gnim"
import { execAsync } from "ags/process"

export interface FanBoostState {
  available: boolean
  active: boolean
  mode: "max" | "auto"
  fan1Rpm: number | null
  fan2Rpm: number | null
  busy: boolean
}

interface RawFanStatus {
  available?: unknown
  active?: unknown
  mode?: unknown
  fan1_rpm?: unknown
  fan2_rpm?: unknown
}

const HELPER_PATH = "/usr/local/bin/diy-fan-boost"

const [fanBoostState, setFanBoostState] = createState<FanBoostState>({
  available: false,
  active: false,
  mode: "auto",
  fan1Rpm: null,
  fan2Rpm: null,
  busy: false,
})

export const fanBoost: Accessor<FanBoostState> = fanBoostState

function parseRpm(value: unknown): number | null {
  return typeof value === "number" && Number.isFinite(value) ? Math.round(value) : null
}

function parseFanStatus(raw: string, busy: boolean): FanBoostState | null {
  const trimmed = raw.trim()
  if (!trimmed.startsWith("{")) return null
  try {
    const parsed = JSON.parse(trimmed) as RawFanStatus
    const available = Boolean(parsed.available)
    const active = available && Boolean(parsed.active)
    const mode: "max" | "auto" = parsed.mode === "max" || active ? "max" : "auto"
    return {
      available,
      active,
      mode,
      fan1Rpm: parseRpm(parsed.fan1_rpm),
      fan2Rpm: parseRpm(parsed.fan2_rpm),
      busy,
    }
  } catch {
    return null
  }
}

export function formatFanRpm(fan1Rpm: number | null, fan2Rpm: number | null): string | null {
  if (fan1Rpm !== null && fan2Rpm !== null) {
    return `${fan1Rpm} / ${fan2Rpm} RPM`
  }
  if (fan1Rpm !== null) return `${fan1Rpm} RPM`
  if (fan2Rpm !== null) return `${fan2Rpm} RPM`
  return null
}

export async function updateFanBoost(): Promise<void> {
  try {
    const raw = await execAsync(["sudo", "-n", HELPER_PATH, "status"])
    const next = parseFanStatus(raw, fanBoostState.peek().busy)
    if (next) {
      setFanBoostState(next)
      return
    }
  } catch {}

  const cur = fanBoostState.peek()
  setFanBoostState({
    ...cur,
    available: false,
    active: false,
    mode: "auto",
    fan1Rpm: null,
    fan2Rpm: null,
  })
}

export async function toggleFanBoost(): Promise<void> {
  const cur = fanBoostState.peek()
  if (cur.busy) return

  setFanBoostState({ ...cur, busy: true })
  try {
    const raw = await execAsync(["sudo", "-n", HELPER_PATH, "toggle"])
    const next = parseFanStatus(raw, false)
    if (next) {
      setFanBoostState(next)
      const rpmText = formatFanRpm(next.fan1Rpm, next.fan2Rpm)
      const title = next.active ? "Max Fan: ON" : "Max Fan: OFF"
      const body = next.active
        ? rpmText
          ? `Full-speed boost active (${rpmText})`
          : "Full-speed fan boost active"
        : rpmText
        ? `Restored BIOS Auto (${rpmText})`
        : "Restored BIOS Auto fan curve"
      await execAsync(["notify-send", "-u", "low", "-t", "2000", title, body]).catch(() => {})
      return
    }
    setFanBoostState({ ...fanBoostState.peek(), busy: false })
    await updateFanBoost()
  } catch (e) {
    console.error("toggleFanBoost error:", e)
    const msg = e instanceof Error ? e.message : String(e)
    const concise = msg.trim().split("\n").pop() || "Failed to toggle Max Fan"
    await execAsync(["notify-send", "-u", "low", "-t", "2000", "Max Fan Error", concise]).catch(
      () => {},
    )
    setFanBoostState({ ...fanBoostState.peek(), busy: false })
    await updateFanBoost()
  }
}

updateFanBoost()

setInterval(() => {
  const qs = app.get_window("quick-settings")
  if (qs?.visible) {
    updateFanBoost()
  }
}, 3000)
