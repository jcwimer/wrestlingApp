import { Controller } from "@hotwired/stimulus"

const POINT_WIN_TYPES = ["Decision", "Major", "Tech Fall"]
const WHOLE_POINTS = /^[0-9]+$/
const PIN_TIME = /^[0-9]{1,2}:[0-5][0-9]$/

export default class extends Controller {
  static targets = [
    "winType", "overtimeSelect", "winnerSelect", "submitButton", "dynamicScoreInput",
    "finalScoreField", "validationAlerts", "pinTimeTip"
  ]

  static values = {
    winnerScore: { type: String, default: "0" },
    loserScore: { type: String, default: "0" },
    pinMinutes: { type: String, default: "0" },
    pinSeconds: { type: String, default: "00" },
    manualOverride: { type: Boolean, default: false },
    finished: { type: Boolean, default: false },
    doubleBye: { type: Boolean, default: false }
  }

  connect() {
    this.boundMarkManualOverride = this.markManualOverride.bind(this)
    this.element.addEventListener("input", this.boundMarkManualOverride)
    this.element.addEventListener("change", this.boundMarkManualOverride)
    setTimeout(() => {
      this.updateScoreInput()
      this.validateForm()
    }, 50)
  }

  disconnect() {
    this.element.removeEventListener("input", this.boundMarkManualOverride)
    this.element.removeEventListener("change", this.boundMarkManualOverride)
  }

  winTypeChanged() {
    if (this.finishedValue && !this.manualOverrideValue) {
      this.applyWinTypeDefaults()
    }
    this.updateScoreInput()
    this.validateForm()
  }

  winnerChanged() {
    this.validateForm()
  }

  updateScoreInput() {
    const winType = this.winTypeTarget.value
    this.dynamicScoreInputTarget.innerHTML = ""
    
    // Add section header
    const header = document.createElement("h5")
    header.innerText = `Score Input for ${winType}`
    header.classList.add("mt-2", "mb-3")
    this.dynamicScoreInputTarget.appendChild(header)

    if (winType === "Pin") {
      this.pinTimeTipTarget.style.display = "block"
      
      const minuteInput = this.createTextInput("minutes", "Minutes (MM)", "Pin Time Minutes")
      const secondInput = this.createTextInput("seconds", "Seconds (SS)", "Pin Time Seconds")
      
      this.dynamicScoreInputTarget.appendChild(minuteInput)
      this.dynamicScoreInputTarget.appendChild(secondInput)

      minuteInput.querySelector("input").value = this.pinMinutesValue || "0"
      secondInput.querySelector("input").value = this.pinSecondsValue || "00"
      
      // Add event listeners to the new inputs
      const inputs = this.dynamicScoreInputTarget.querySelectorAll("input")
      inputs.forEach(input => {
        input.addEventListener("input", () => {
          this.updatePinTimeScore()
          this.validateForm()
        })
      })
      
      this.updatePinTimeScore()
    } else if (POINT_WIN_TYPES.includes(winType)) {
      this.pinTimeTipTarget.style.display = "none"
      
      const winnerScoreInput = this.createTextInput(
        "winner-score",
        "Winner's Score",
        "Enter the winner's score"
      )
      const loserScoreInput = this.createTextInput(
        "loser-score",
        "Loser's Score",
        "Enter the loser's score"
      )
      
      this.dynamicScoreInputTarget.appendChild(winnerScoreInput)
      this.dynamicScoreInputTarget.appendChild(loserScoreInput)
      
      // Restore stored values
      const winnerInput = winnerScoreInput.querySelector("input")
      const loserInput = loserScoreInput.querySelector("input")
      
      winnerInput.value = this.winnerScoreValue
      loserInput.value = this.loserScoreValue
      
      // Add event listeners to the new inputs
      winnerInput.addEventListener("input", (event) => {
        this.winnerScoreValue = event.target.value
        this.updatePointScore()
        this.validateForm()
      })
      
      loserInput.addEventListener("input", (event) => {
        this.loserScoreValue = event.target.value
        this.updatePointScore()
        this.validateForm()
      })
      
      this.updatePointScore()
    } else {
      // For other types (forfeit, etc.), clear the input and hide pin time tip
      this.pinTimeTipTarget.style.display = "none"
      this.finalScoreFieldTarget.value = ""
      
      // Show message for non-score win types
      const message = document.createElement("p")
      message.innerText = `No score required for ${winType} win type.`
      message.classList.add("text-muted")
      this.dynamicScoreInputTarget.appendChild(message)
    }
    
    this.validateForm()
  }

  applyWinTypeDefaults() {
    const defaults = this.defaultScoresForWinType(this.winTypeTarget.value)
    if (!defaults) return

    if (Object.prototype.hasOwnProperty.call(defaults, "winnerScore")) {
      this.winnerScoreValue = String(defaults.winnerScore)
    }

    if (Object.prototype.hasOwnProperty.call(defaults, "loserScore")) {
      this.loserScoreValue = String(defaults.loserScore)
    }

    if (Object.prototype.hasOwnProperty.call(defaults, "pinMinutes")) {
      this.pinMinutesValue = String(defaults.pinMinutes)
    }

    if (Object.prototype.hasOwnProperty.call(defaults, "pinSeconds")) {
      this.pinSecondsValue = String(defaults.pinSeconds).padStart(2, "0")
    }
  }

  defaultScoresForWinType(winType) {
    switch (winType) {
      case "Decision":
        return { winnerScore: "3", loserScore: "0" }
      case "Major":
        return { winnerScore: "10", loserScore: "2" }
      case "Tech Fall":
        return { winnerScore: "17", loserScore: "2" }
      case "Pin":
        return { pinMinutes: "0", pinSeconds: "00" }
      default:
        return null
    }
  }

  applyDefaultResults(defaults = {}) {
    if (this.manualOverrideValue || this.finishedValue) return

    if (Object.prototype.hasOwnProperty.call(defaults, "winnerId") && this.hasWinnerSelectTarget) {
      this.winnerSelectTarget.value = defaults.winnerId ? String(defaults.winnerId) : ""
    }

    if (Object.prototype.hasOwnProperty.call(defaults, "overtimeType") && this.hasOvertimeSelectTarget) {
      const allowedValues = Array.from(this.overtimeSelectTarget.options).map((option) => option.value)
      this.overtimeSelectTarget.value = allowedValues.includes(defaults.overtimeType) ? defaults.overtimeType : ""
    }

    if (Object.prototype.hasOwnProperty.call(defaults, "winnerScore")) {
      this.winnerScoreValue = String(defaults.winnerScore)
    }

    if (Object.prototype.hasOwnProperty.call(defaults, "loserScore")) {
      this.loserScoreValue = String(defaults.loserScore)
    }

    if (Object.prototype.hasOwnProperty.call(defaults, "pinMinutes")) {
      this.pinMinutesValue = String(defaults.pinMinutes)
    }

    if (Object.prototype.hasOwnProperty.call(defaults, "pinSeconds")) {
      this.pinSecondsValue = String(defaults.pinSeconds).padStart(2, "0")
    }

    this.updateScoreInput()
    this.validateForm()
  }

  markManualOverride(event) {
    if (!event.isTrusted) return
    this.manualOverrideValue = true
  }

  updatePinTimeScore() {
    const minuteInput = this.dynamicScoreInputTarget.querySelector("#minutes")
    const secondInput = this.dynamicScoreInputTarget.querySelector("#seconds")
    
    if (minuteInput && secondInput) {
      this.pinMinutesValue = minuteInput.value
      this.pinSecondsValue = secondInput.value
      this.finalScoreFieldTarget.value = this.pinMinutesValue && this.pinSecondsValue
        ? `${this.pinMinutesValue.padStart(2, "0")}:${this.pinSecondsValue.padStart(2, "0")}`
        : ""
    }
  }

  updatePointScore() {
    this.finalScoreFieldTarget.value = `${this.winnerScoreValue}-${this.loserScoreValue}`
  }

  validateForm() {
    const winType = this.winTypeTarget.value
    const errors = []

    if (POINT_WIN_TYPES.includes(winType)) {
      const error = this.pointScoreError(winType)
      if (error) errors.push(error)
    } else if (winType === "Pin" && !PIN_TIME.test(this.finalScoreFieldTarget.value)) {
      errors.push("Enter the elapsed pin time in MM:SS format.")
    }

    if (!this.winnerSelectTarget.value && !(winType === "BYE" && this.doubleByeValue)) {
      errors.push("Please select a winner.")
    }

    if (this.hasOvertimeSelectTarget && this.overtimeSelectTarget.value &&
        !Array.from(this.overtimeSelectTarget.options).some(option => option.value === this.overtimeSelectTarget.value)) {
      errors.push("Please select a valid overtime type.")
    }

    const isValid = errors.length === 0
    this.validationAlertsTarget.innerHTML = errors.join("<br>")
    this.validationAlertsTarget.style.display = isValid ? "none" : "block"
    this.validationAlertsTarget.classList[isValid ? "remove" : "add"]("alert", "alert-danger", "p-3")
    this.submitButtonTarget.disabled = !isValid
    return isValid
  }

  pointScoreError(winType) {
    if (!WHOLE_POINTS.test(this.winnerScoreValue) || !WHOLE_POINTS.test(this.loserScoreValue)) {
      return "Enter both scores as nonnegative whole numbers."
    }

    const margin = BigInt(this.winnerScoreValue) - BigInt(this.loserScoreValue)
    if (margin <= 0n) return "Winner's score must be higher than loser's score."
    if (winType === "Decision" && margin < 8n) return
    if (winType === "Major" && margin >= 8n && margin < 15n) return
    if (winType === "Tech Fall" && margin >= 15n) return

    return "A Decision needs a margin of 1–7, a Major 8–14, and a Tech Fall 15 or more."
  }

  createTextInput(id, placeholder, label) {
    const container = document.createElement("div")
    container.classList.add("form-group", "mb-2")

    const inputLabel = document.createElement("label")
    inputLabel.innerText = label
    inputLabel.classList.add("form-label")
    inputLabel.setAttribute("for", id)

    const input = document.createElement("input")
    input.type = "text"
    input.inputMode = "numeric"
    input.id = id
    input.placeholder = placeholder
    input.classList.add("form-control")
    input.style.width = "100%"
    input.style.maxWidth = "400px"

    container.appendChild(inputLabel)
    container.appendChild(input)
    return container
  }

  confirmWinner(event) {
    if (!this.validateForm()) {
      event.preventDefault()
      return
    }

    const winnerSelect = this.winnerSelectTarget
    if (winnerSelect.value && !confirm(`Is the name of the winner ${winnerSelect.options[winnerSelect.selectedIndex].text}?`)) {
      event.preventDefault()
    }
  }
} 
