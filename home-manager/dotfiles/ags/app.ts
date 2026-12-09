import app from "ags/gtk4/app"
import { Astal } from "ags/gtk4"
import GLib from "gi://GLib?version=2.0"
import style from "./style.css"
import QuickSettings from "./widget/QuickSettings"
import AudioMenu from "./widget/AudioMenu"
import PowerMenu from "./widget/PowerMenu"
import HotspotMenu from "./widget/HotspotMenu"
import Backdrop from "./widget/Backdrop"
import OSD from "./widget/OSD"
import PerfOverlay from "./widget/PerfOverlay"
import { refreshAllAudio } from "./services/audio"

function loadThemedCss(): string {
  const overridePath = `${GLib.get_home_dir()}/.cache/diy-theme/ags-colors.css`
  if (GLib.file_test(overridePath, GLib.FileTest.EXISTS)) {
    const [ok, bytes] = GLib.file_get_contents(overridePath)
    if (ok && bytes) {
      const overrideCss = new TextDecoder().decode(bytes)
      return `${style}\n${overrideCss}`
    }
  }
  return style
}

app.start({
  css: loadThemedCss(),
  requestHandler(argv, res) {
    const [cmd] = argv
    if (cmd === "reload-css") {
      app.apply_css(loadThemedCss(), true)
      res("ok")
      return
    }
    if (cmd === "audio") {
      const am = app.get_window("audio-menu")
      if (am) {
        am.visible = true
      }
      refreshAllAudio()
      res("ok")
      return
    }
    if (cmd === "power") {
      app.toggle_window("power-menu")
      res("ok")
      return
    }
    if (cmd === "hotspot") {
      app.toggle_window("hotspot-menu")
      res("ok")
      return
    }
    res(`unknown request: ${argv.join(" ")}`)
  },
  main() {
    const backdrop = Backdrop()
    const quickSettings = QuickSettings()
    const audioMenu = AudioMenu()
    const powerMenu = PowerMenu()
    const hotspotMenu = HotspotMenu()
    quickSettings.layer = Astal.Layer.OVERLAY
    audioMenu.layer = Astal.Layer.OVERLAY
    hotspotMenu.layer = Astal.Layer.OVERLAY
    OSD()
    PerfOverlay()

    // Alias window to support "quicksettings" without hyphen
    const alias = new Astal.Window({
      name: "quicksettings",
      visible: false,
      application: app,
    })

    alias.connect("notify::visible", () => {
      if (alias.visible) {
        alias.visible = false
        app.toggle_window("quick-settings")
      }
    })

    const syncBackdrop = () => {
      backdrop.visible =
        quickSettings.visible || audioMenu.visible || powerMenu.visible || hotspotMenu.visible
    }

    // Mutual exclusion & shared backdrop visibility (handles both toggle and Esc/close)
    const bindPopup = (target: Astal.Window, others: Astal.Window[]) => {
      target.connect("notify::visible", () => {
        if (target.visible) {
          for (const other of others) {
            if (other.visible) other.visible = false
          }
        }
        syncBackdrop()
      })
    }

    bindPopup(quickSettings, [audioMenu, powerMenu, hotspotMenu])
    bindPopup(audioMenu, [quickSettings, powerMenu, hotspotMenu])
    bindPopup(powerMenu, [quickSettings, audioMenu, hotspotMenu])
    bindPopup(hotspotMenu, [quickSettings, audioMenu, powerMenu])
  },
})
