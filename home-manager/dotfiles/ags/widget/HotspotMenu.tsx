import app from "ags/gtk4/app"
import { Astal, Gtk, Gdk } from "ags/gtk4"
import { createState, For } from "gnim"
import GLib from "gi://GLib?version=2.0"
import {
  hotspotDetails,
  refreshHotspotDetails,
  getHotspotPassword,
  saveHotspotConfig,
  copyHotspotPassword,
  generateHotspotQr,
  toggleHotspot,
} from "../services/network"

export default function HotspotMenu() {
  const [selectedBand, setSelectedBand] = createState<"5" | "2.4">("5")
  const [saving, setSaving] = createState<boolean>(false)
  const [toggling, setToggling] = createState<boolean>(false)
  const [feedback, setFeedback] = createState<{ text: string; kind: "idle" | "ok" | "error" }>({
    text: "",
    kind: "idle",
  })
  const [qrAvailable, setQrAvailable] = createState<boolean>(false)

  const ssidEntry = new Gtk.Entry({
    placeholderText: "Hotspot SSID",
    maxLength: 32,
    hexpand: true,
    cssClasses: ["hotspot-entry"],
  })

  const passEntry = new Gtk.PasswordEntry({
    showPeekIcon: true,
    placeholderText: "8–63 characters",
    hexpand: true,
    cssClasses: ["hotspot-entry"],
  })

  const qrPicture = new Gtk.Picture({
    widthRequest: 148,
    heightRequest: 148,
    contentFit: Gtk.ContentFit.CONTAIN,
    canShrink: true,
    cssClasses: ["hotspot-qr-picture"],
  })

  let syncingSwitch = false
  const powerSwitch = new Gtk.Switch({
    valign: Gtk.Align.CENTER,
    cssClasses: ["hotspot-switch"],
  })

  powerSwitch.connect("state-set", (_sw, _nextState) => {
    if (syncingSwitch || toggling.peek()) {
      return false
    }
    setToggling(true)
    setFeedback({ text: "Updating hotspot…", kind: "idle" })
    toggleHotspot()
      .then(() => {
        const d = hotspotDetails.peek()
        syncingSwitch = true
        powerSwitch.set_active(d.active)
        powerSwitch.set_state(d.active)
        syncingSwitch = false
        setFeedback({
          text: d.active ? "Hotspot active" : "Hotspot stopped",
          kind: "ok",
        })
      })
      .catch(() => {
        const d = hotspotDetails.peek()
        syncingSwitch = true
        powerSwitch.set_active(d.active)
        powerSwitch.set_state(d.active)
        syncingSwitch = false
        setFeedback({ text: "Failed to toggle hotspot", kind: "error" })
      })
      .finally(() => {
        setToggling(false)
      })
    return true
  })

  const syncSwitchFromDetails = () => {
    const active = hotspotDetails.peek().active
    if (powerSwitch.get_active() !== active || powerSwitch.get_state() !== active) {
      syncingSwitch = true
      powerSwitch.set_active(active)
      powerSwitch.set_state(active)
      syncingSwitch = false
    }
  }

  hotspotDetails.subscribe(() => {
    if (!toggling.peek()) {
      syncSwitchFromDetails()
    }
  })

  const updateQrCode = async (ssid: string, pass: string) => {
    const path = await generateHotspotQr(ssid, pass)
    if (path) {
      try {
        const texture = Gdk.Texture.new_from_filename(path)
        qrPicture.set_paintable(texture)
        setQrAvailable(true)
        return
      } catch (e) {
        console.error("QR texture load error:", e)
      }
    }
    qrPicture.set_paintable(null)
    setQrAvailable(false)
  }

  const handleSave = async () => {
    if (saving.peek()) return
    const ssid = ssidEntry.get_text().trim()
    const pass = passEntry.get_text()
    const band = selectedBand.peek()

    const ssidBytes = new TextEncoder().encode(ssid).length
    if (ssidBytes < 1 || ssidBytes > 32) {
      setFeedback({ text: "SSID must be 1–32 bytes", kind: "error" })
      return
    }
    if (pass.length < 8 || pass.length > 63) {
      setFeedback({ text: "Password must be 8–63 chars", kind: "error" })
      return
    }

    setSaving(true)
    setFeedback({ text: "Saving settings…", kind: "idle" })
    try {
      await saveHotspotConfig(ssid, pass, band)
      await updateQrCode(ssid, pass)
      syncSwitchFromDetails()
      setFeedback({ text: "Saved", kind: "ok" })
    } catch (e) {
      const msg = e instanceof Error ? e.message : String(e)
      const concise = msg.trim().split("\n").pop() || "Save failed"
      setFeedback({ text: concise, kind: "error" })
    } finally {
      setSaving(false)
    }
  }

  let pollSourceId: number | null = null

  const stopPolling = () => {
    if (pollSourceId !== null) {
      GLib.source_remove(pollSourceId)
      pollSourceId = null
    }
  }

  const win = (
    <window
      name="hotspot-menu"
      namespace="hotspot-menu"
      application={app}
      visible={false}
      anchor={Astal.WindowAnchor.TOP | Astal.WindowAnchor.RIGHT}
      marginTop={8}
      marginRight={12}
      exclusivity={Astal.Exclusivity.NORMAL}
      keymode={Astal.Keymode.ON_DEMAND}
      cssClasses={["hotspot-menu-window"]}
    >
      <box
        orientation={Gtk.Orientation.VERTICAL}
        spacing={12}
        cssClasses={["hotspotmenu-panel"]}
        widthRequest={380}
      >
        {/* Header Row */}
        <box cssClasses={["hotspotmenu-header"]} spacing={8} halign={Gtk.Align.FILL}>
          <box spacing={8} hexpand halign={Gtk.Align.START} valign={Gtk.Align.CENTER}>
            <label label="󰀃" cssClasses={["hotspotmenu-header-icon"]} />
            <label label="Mobile Hotspot" cssClasses={["hotspotmenu-header-title"]} />
            <label
              label={hotspotDetails.as((d) =>
                d.active
                  ? d.channel > 0
                    ? `${d.band} GHz · Ch ${d.channel}`
                    : `${d.band} GHz`
                  : "Off",
              )}
              cssClasses={hotspotDetails.as((d) => [
                "hotspot-status-pill",
                d.active ? "active" : "",
              ])}
            />
          </box>
          <box spacing={6} valign={Gtk.Align.CENTER}>
            {powerSwitch}
            <button
              cssClasses={["action-btn"]}
              tooltipText="Close"
              onClicked={() => {
                win.visible = false
              }}
            >
              <label label="󰅖" cssClasses={["action-btn-icon"]} />
            </button>
          </box>
        </box>

        {/* Network Properties Form */}
        <box orientation={Gtk.Orientation.VERTICAL} spacing={8} cssClasses={["hotspot-section"]}>
          <label
            label="Network properties"
            cssClasses={["hotspot-section-title"]}
            halign={Gtk.Align.START}
          />

          <box orientation={Gtk.Orientation.VERTICAL} spacing={4}>
            <label label="Network name (SSID)" cssClasses={["hotspot-field-label"]} halign={Gtk.Align.START} />
            {ssidEntry}
          </box>

          <box orientation={Gtk.Orientation.VERTICAL} spacing={4}>
            <label label="Network password" cssClasses={["hotspot-field-label"]} halign={Gtk.Align.START} />
            <box spacing={6} hexpand>
              {passEntry}
              <button
                cssClasses={["hotspot-copy-btn"]}
                tooltipText="Copy password to clipboard"
                onClicked={() => {
                  copyHotspotPassword(passEntry.get_text(), ssidEntry.get_text().trim())
                }}
              >
                <label label="󰆏" cssClasses={["hotspot-copy-icon"]} />
              </button>
            </box>
          </box>

          <box orientation={Gtk.Orientation.VERTICAL} spacing={4}>
            <label label="Network band" cssClasses={["hotspot-field-label"]} halign={Gtk.Align.START} />
            <box spacing={6} homogeneous hexpand>
              <button
                cssClasses={selectedBand.as((b) => [
                  "hotspot-band-btn",
                  b === "5" ? "active" : "",
                ])}
                onClicked={() => setSelectedBand("5")}
              >
                <label label="5 GHz" cssClasses={["hotspot-band-label"]} />
              </button>
              <button
                cssClasses={selectedBand.as((b) => [
                  "hotspot-band-btn",
                  b === "2.4" ? "active" : "",
                ])}
                onClicked={() => setSelectedBand("2.4")}
              >
                <label label="2.4 GHz" cssClasses={["hotspot-band-label"]} />
              </button>
            </box>
          </box>

          {/* Action Row */}
          <box spacing={8} halign={Gtk.Align.FILL} valign={Gtk.Align.CENTER} cssClasses={["hotspot-action-row"]}>
            <label
              label={feedback.as((f) => f.text)}
              cssClasses={feedback.as((f) => [
                "hotspot-feedback",
                f.kind === "error" ? "error" : f.kind === "ok" ? "ok" : "",
              ])}
              halign={Gtk.Align.START}
              hexpand
              ellipsize={3}
            />
            <button
              cssClasses={["hotspot-save-btn"]}
              sensitive={saving.as((s) => !s)}
              onClicked={handleSave}
            >
              <label label={saving.as((s) => (s ? "Saving…" : "Save"))} cssClasses={["hotspot-save-label"]} />
            </button>
          </box>
        </box>

        {/* QR Code Section */}
        <box
          orientation={Gtk.Orientation.VERTICAL}
          spacing={8}
          cssClasses={["hotspot-section"]}
          visible={qrAvailable}
        >
          <label
            label="Scan to connect"
            cssClasses={["hotspot-section-title"]}
            halign={Gtk.Align.START}
          />
          <box halign={Gtk.Align.CENTER} cssClasses={["hotspot-qr-frame"]}>
            {qrPicture}
          </box>
        </box>

        {/* Connected Devices Section */}
        <box orientation={Gtk.Orientation.VERTICAL} spacing={8} cssClasses={["hotspot-section"]}>
          <box spacing={8} halign={Gtk.Align.FILL}>
            <label
              label="Connected devices"
              cssClasses={["hotspot-section-title"]}
              halign={Gtk.Align.START}
              hexpand
            />
            <label
              label={hotspotDetails.as((d) => `${d.clients.length}`)}
              cssClasses={["hotspot-count-badge"]}
            />
          </box>

          <box orientation={Gtk.Orientation.VERTICAL} spacing={6}>
            <For
              each={hotspotDetails.as((d) => d.clients)}
              id={(c) => `${c.mac}:${c.ip}:${c.hostname}`}
            >
              {(client) => (
                <box orientation={Gtk.Orientation.VERTICAL} spacing={2} cssClasses={["hotspot-client-row"]}>
                  <box spacing={6} halign={Gtk.Align.FILL}>
                    <label
                      label={client.hostname}
                      cssClasses={["hotspot-client-name"]}
                      halign={Gtk.Align.START}
                      hexpand
                      ellipsize={3}
                    />
                    <label
                      label={client.ip || "Assigning IP…"}
                      cssClasses={["hotspot-client-ip"]}
                      halign={Gtk.Align.END}
                    />
                  </box>
                  <label
                    label={client.mac.toUpperCase()}
                    cssClasses={["hotspot-client-mac"]}
                    halign={Gtk.Align.START}
                  />
                </box>
              )}
            </For>
            <label
              label="No devices connected"
              visible={hotspotDetails.as((d) => d.clients.length === 0)}
              cssClasses={["hotspot-empty-label"]}
              halign={Gtk.Align.START}
            />
          </box>
        </box>
      </box>
    </window>
  ) as Astal.Window

  win.connect("notify::visible", () => {
    if (win.visible) {
      setFeedback({ text: "", kind: "idle" })
      Promise.all([refreshHotspotDetails(), getHotspotPassword()])
        .then(async ([details, pass]) => {
          if (!win.visible) return
          ssidEntry.set_text(details.ssid || "")
          passEntry.set_text(pass || "")
          setSelectedBand(details.band)
          syncSwitchFromDetails()
          await updateQrCode(details.ssid || "", pass || "")
        })
        .catch(() => {})

      stopPolling()
      pollSourceId = GLib.timeout_add(GLib.PRIORITY_DEFAULT, 3000, () => {
        if (!win.visible) {
          pollSourceId = null
          return GLib.SOURCE_REMOVE
        }
        refreshHotspotDetails().catch(() => {})
        return GLib.SOURCE_CONTINUE
      })
    } else {
      stopPolling()
    }
  })

  const keyController = new Gtk.EventControllerKey()
  keyController.connect("key-pressed", (_ctrl, keyval) => {
    if (keyval === Gdk.KEY_Escape) {
      win.visible = false
      return true
    }
    return false
  })
  win.add_controller(keyController)

  return win
}
