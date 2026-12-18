import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["stream", "statusIndicator"]

  connect() {
    if (!this.hasStreamTarget) {
      this.setStatus("Error: Stream source not found.", "danger")
      return
    }

    this.setStatus("Connecting to server for real-time bout board updates...", "info")
    this.updateStatus()
    this.streamObserver = new MutationObserver(() => this.updateStatus())
    this.streamObserver.observe(this.streamTarget, { attributeFilter: ["connected"] })
  }

  disconnect() {
    this.streamObserver?.disconnect()
  }

  updateStatus() {
    if (!this.hasStreamTarget || !this.hasStatusIndicatorTarget) return

    if (this.streamTarget.hasAttribute("connected")) {
      this.setStatus("Connected: Bout board updating in real-time.", "success")
    } else if (this.statusIndicatorTarget.classList.contains("alert-success")) {
      this.setStatus("Disconnected: Live bout board updates paused.", "warning")
    }
  }

  setStatus(message, type) {
    if (!this.hasStatusIndicatorTarget) return

    this.statusIndicatorTarget.innerText = message
    this.statusIndicatorTarget.classList.remove("alert-secondary", "alert-info", "alert-success", "alert-warning", "alert-danger")

    if (type === "success") this.statusIndicatorTarget.classList.add("alert-success")
    else if (type === "warning") this.statusIndicatorTarget.classList.add("alert-warning")
    else if (type === "danger") this.statusIndicatorTarget.classList.add("alert-danger")
    else this.statusIndicatorTarget.classList.add("alert-info")
  }
}
