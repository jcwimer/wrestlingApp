import { beforeEach, describe, expect, it, vi } from "vitest"
import MatchScoreController from "../../../app/assets/javascripts/controllers/match_score_controller.js"

class FakeNode {
  constructor(tagName = "div") {
    this.tagName = tagName
    this.children = []
    this.value = ""
    this.innerHTML = ""
    this.innerText = ""
    this.id = ""
    this.placeholder = ""
    this.type = ""
    this.style = {}
    this.listeners = {}
    this.classList = {
      add: vi.fn(),
      remove: vi.fn()
    }
  }

  appendChild(child) {
    this.children.push(child)
    return child
  }

  setAttribute(name, value) {
    this[name] = value
  }

  addEventListener(eventName, callback) {
    this.listeners[eventName] = callback
  }

  querySelector(selector) {
    if (selector === "input") return this.allInputs()[0] || null
    if (!selector.startsWith("#")) return null
    return this.findById(selector.slice(1))
  }

  querySelectorAll(selector) {
    if (selector !== "input") return []
    return this.allInputs()
  }

  findById(id) {
    if (this.id === id) return this
    for (const child of this.children) {
      const match = child.findById?.(id)
      if (match) return match
    }
    return null
  }

  allInputs() {
    const matches = this.tagName === "input" ? [this] : []
    for (const child of this.children) {
      matches.push(...(child.allInputs?.() || []))
    }
    return matches
  }
}

function buildController() {
  const controller = new MatchScoreController()
  controller.element = {
    addEventListener: vi.fn(),
    removeEventListener: vi.fn()
  }
  controller.winTypeTarget = { value: "Decision" }
  controller.winnerSelectTarget = { value: "", options: [{ value: "" }, { value: "11" }], selectedIndex: 1 }
  controller.overtimeSelectTarget = { value: "", options: [{ value: "" }, { value: "SV-1" }] }
  controller.submitButtonTarget = { disabled: false }
  controller.dynamicScoreInputTarget = new FakeNode("div")
  controller.finalScoreFieldTarget = { value: "" }
  controller.validationAlertsTarget = {
    innerHTML: "",
    style: {},
    classList: { add: vi.fn(), remove: vi.fn() }
  }
  controller.pinTimeTipTarget = { style: {} }
  controller.manualOverrideValue = false
  controller.finishedValue = false
  controller.winnerScoreValue = "0"
  controller.loserScoreValue = "0"
  controller.pinMinutesValue = "0"
  controller.pinSecondsValue = "00"
  controller.hasWinnerSelectTarget = true
  controller.hasOvertimeSelectTarget = true
  return controller
}

describe("match score controller", () => {
  beforeEach(() => {
    vi.restoreAllMocks()
    global.document = {
      createElement: vi.fn((tagName) => new FakeNode(tagName))
    }
  })

  it("connect binds manual-override listeners and initializes unfinished forms", () => {
    const controller = buildController()
    controller.updateScoreInput = vi.fn()
    controller.validateForm = vi.fn()
    vi.spyOn(globalThis, "setTimeout").mockImplementation((fn) => {
      fn()
      return 1
    })

    controller.connect()

    expect(controller.element.addEventListener).toHaveBeenCalledWith("input", controller.boundMarkManualOverride)
    expect(controller.element.addEventListener).toHaveBeenCalledWith("change", controller.boundMarkManualOverride)
    expect(controller.updateScoreInput).toHaveBeenCalledTimes(1)
    expect(controller.validateForm).toHaveBeenCalledTimes(1)
  })

  it("connect initializes finished forms with dynamic score inputs", () => {
    const controller = buildController()
    controller.finishedValue = true
    controller.winnerScoreValue = "3"
    controller.loserScoreValue = "1"
    controller.updateScoreInput = vi.fn()
    controller.validateForm = vi.fn()
    vi.spyOn(globalThis, "setTimeout").mockImplementation((fn) => {
      fn()
      return 1
    })

    controller.connect()

    expect(controller.updateScoreInput).toHaveBeenCalledTimes(1)
    expect(controller.validateForm).toHaveBeenCalledTimes(1)
  })

  it("applyDefaultResults fills derived defaults until the user overrides them", () => {
    const controller = buildController()
    controller.updateScoreInput = vi.fn()
    controller.validateForm = vi.fn()

    controller.applyDefaultResults({
      winnerId: 11,
      overtimeType: "SV-1",
      winnerScore: 5,
      loserScore: 2,
      pinMinutes: 1,
      pinSeconds: 9
    })

    expect(controller.winnerSelectTarget.value).toBe("11")
    expect(controller.overtimeSelectTarget.value).toBe("SV-1")
    expect(controller.winnerScoreValue).toBe("5")
    expect(controller.loserScoreValue).toBe("2")
    expect(controller.pinMinutesValue).toBe("1")
    expect(controller.pinSecondsValue).toBe("09")
    expect(controller.updateScoreInput).toHaveBeenCalledTimes(1)
    expect(controller.validateForm).toHaveBeenCalledTimes(1)
  })

  it("applyDefaultResults does nothing after manual override", () => {
    const controller = buildController()
    controller.manualOverrideValue = true
    controller.updateScoreInput = vi.fn()

    controller.applyDefaultResults({ winnerId: 11, winnerScore: 5 })

    expect(controller.winnerSelectTarget.value).toBe("")
    expect(controller.updateScoreInput).not.toHaveBeenCalled()
  })

  it("markManualOverride only reacts to trusted events", () => {
    const controller = buildController()

    controller.markManualOverride({ isTrusted: false })
    expect(controller.manualOverrideValue).toBe(false)

    controller.markManualOverride({ isTrusted: true })
    expect(controller.manualOverrideValue).toBe(true)
  })

  it("validateForm disables submit for invalid decision scores and enables it for valid ones", () => {
    const controller = buildController()
    controller.winTypeTarget.value = "Decision"
    controller.winnerSelectTarget.value = "11"
    controller.winnerScoreValue = "2"
    controller.loserScoreValue = "3"

    expect(controller.validateForm()).toBe(false)
    expect(controller.submitButtonTarget.disabled).toBe(true)
    expect(controller.validationAlertsTarget.style.display).toBe("block")

    controller.winnerScoreValue = "5"
    controller.loserScoreValue = "2"
    controller.validationAlertsTarget.style = {}

    expect(controller.validateForm()).toBe(true)
    expect(controller.submitButtonTarget.disabled).toBe(false)
  })

  it("winnerChanged and winTypeChanged revalidate the form", () => {
    const controller = buildController()
    controller.updateScoreInput = vi.fn()
    controller.validateForm = vi.fn()

    controller.winTypeChanged()
    expect(controller.updateScoreInput).toHaveBeenCalledTimes(1)
    expect(controller.validateForm).toHaveBeenCalledTimes(1)

    controller.winnerChanged()
    expect(controller.validateForm).toHaveBeenCalledTimes(2)
  })

  it("winTypeChanged autopopulates defaults for finished forms", () => {
    const controller = buildController()
    controller.finishedValue = true
    controller.winTypeTarget.value = "Major"
    controller.updateScoreInput = vi.fn()
    controller.validateForm = vi.fn()

    controller.winTypeChanged()

    expect(controller.winnerScoreValue).toBe("10")
    expect(controller.loserScoreValue).toBe("2")
    expect(controller.updateScoreInput).toHaveBeenCalledTimes(1)
    expect(controller.validateForm).toHaveBeenCalledTimes(1)
  })

  it("winTypeChanged preserves manual overrides on finished forms", () => {
    const controller = buildController()
    controller.finishedValue = true
    controller.manualOverrideValue = true
    controller.winnerScoreValue = "5"
    controller.loserScoreValue = "1"
    controller.winTypeTarget.value = "Major"
    controller.updateScoreInput = vi.fn()
    controller.validateForm = vi.fn()

    controller.winTypeChanged()

    expect(controller.winnerScoreValue).toBe("5")
    expect(controller.loserScoreValue).toBe("1")
  })

  it("defaultScoresForWinType returns valid defaults for score-based win types", () => {
    const controller = buildController()

    expect(controller.defaultScoresForWinType("Decision")).toEqual({ winnerScore: "3", loserScore: "0" })
    expect(controller.defaultScoresForWinType("Major")).toEqual({ winnerScore: "10", loserScore: "2" })
    expect(controller.defaultScoresForWinType("Tech Fall")).toEqual({ winnerScore: "17", loserScore: "2" })
    expect(controller.defaultScoresForWinType("Pin")).toEqual({ pinMinutes: "0", pinSeconds: "00" })
    expect(controller.defaultScoresForWinType("Forfeit")).toBeNull()
  })

  it("updateScoreInput builds pin inputs and writes pin time score", () => {
    const controller = buildController()
    controller.winTypeTarget.value = "Pin"
    controller.pinMinutesValue = "1"
    controller.pinSecondsValue = "09"
    controller.validateForm = vi.fn()

    controller.updateScoreInput()

    expect(controller.pinTimeTipTarget.style.display).toBe("block")
    expect(controller.dynamicScoreInputTarget.querySelector("#minutes").value).toBe("1")
    expect(controller.dynamicScoreInputTarget.querySelector("#seconds").value).toBe("09")
    expect(controller.finalScoreFieldTarget.value).toBe("01:09")
  })

  it("updateScoreInput builds point inputs and writes point score", () => {
    const controller = buildController()
    controller.winTypeTarget.value = "Decision"
    controller.winnerScoreValue = "7"
    controller.loserScoreValue = "3"
    controller.validateForm = vi.fn()

    controller.updateScoreInput()

    expect(controller.pinTimeTipTarget.style.display).toBe("none")
    expect(controller.dynamicScoreInputTarget.querySelector("#winner-score").value).toBe("7")
    expect(controller.dynamicScoreInputTarget.querySelector("#loser-score").value).toBe("3")
    expect(controller.finalScoreFieldTarget.value).toBe("7-3")
  })

  it("updateScoreInput clears score for non-score win types", () => {
    const controller = buildController()
    controller.winTypeTarget.value = "Forfeit"
    controller.finalScoreFieldTarget.value = "7-3"
    controller.validateForm = vi.fn()

    controller.updateScoreInput()

    expect(controller.pinTimeTipTarget.style.display).toBe("none")
    expect(controller.finalScoreFieldTarget.value).toBe("")
    expect(controller.dynamicScoreInputTarget.children.at(-1).innerText).toBe("No score required for Forfeit win type.")
  })

  it("validateForm enforces major and tech fall score boundaries", () => {
    const controller = buildController()
    controller.winnerSelectTarget.value = "11"
    controller.winTypeTarget.value = "Decision"
    controller.winnerScoreValue = "10"
    controller.loserScoreValue = "2"

    expect(controller.validateForm()).toBe(false)
    expect(controller.validationAlertsTarget.innerHTML).toContain("Major")

    controller.winTypeTarget.value = "Tech Fall"
    controller.winnerScoreValue = "17"
    controller.loserScoreValue = "2"
    controller.validationAlertsTarget.innerHTML = ""
    controller.validationAlertsTarget.style = {}

    expect(controller.validateForm()).toBe(true)
    expect(controller.submitButtonTarget.disabled).toBe(false)
  })

  it.each([
    ["Decision", "1", "0", true],
    ["Decision", "9", "2", true],
    ["Decision", "10", "2", false],
    ["Major", "9", "2", false],
    ["Major", "10", "2", true],
    ["Major", "16", "2", true],
    ["Major", "17", "2", false],
    ["Tech Fall", "16", "2", false],
    ["Tech Fall", "17", "2", true],
    ["Tech Fall", "9007199254741008", "9007199254740993", true],
    ["Decision", "2", "2", false],
    ["Decision", "4", "", false],
    ["Decision", "4", "-1", false],
    ["Decision", "4.5", "2", false],
    ["Decision", "4abc", "2", false],
    ["Decision", "4", " 2", false]
  ])("validates %s with score %s-%s", (winType, winner, loser, valid) => {
    const controller = buildController()
    controller.winTypeTarget.value = winType
    controller.winnerSelectTarget.value = "11"
    controller.winnerScoreValue = winner
    controller.loserScoreValue = loser

    controller.updateScoreInput()

    expect(controller.submitButtonTarget.disabled).toBe(!valid)
    expect(controller.finalScoreFieldTarget.value).toBe(`${winner}-${loser}`)
  })

  it("validates the elapsed pin time as it is edited", () => {
    const controller = buildController()
    controller.winTypeTarget.value = "Pin"
    controller.winnerSelectTarget.value = "11"
    controller.pinMinutesValue = "10"
    controller.pinSecondsValue = "59"
    controller.updateScoreInput()
    const seconds = controller.dynamicScoreInputTarget.querySelector("#seconds")

    expect(controller.submitButtonTarget.disabled).toBe(false)
    for (const invalidSeconds of ["", "60", "-1", "1.5", "05x"]) {
      seconds.value = invalidSeconds
      seconds.listeners.input()
      expect(controller.submitButtonTarget.disabled).toBe(true)
    }

    seconds.value = "5"
    seconds.listeners.input()
    expect(controller.finalScoreFieldTarget.value).toBe("10:05")
    expect(controller.submitButtonTarget.disabled).toBe(false)
  })

  it("permits a blank overtime and requires a winner except for a double bye", () => {
    const controller = buildController()
    controller.winTypeTarget.value = "BYE"
    controller.updateScoreInput()

    expect(controller.submitButtonTarget.disabled).toBe(true)
    controller.doubleByeValue = true
    expect(controller.validateForm()).toBe(true)

    controller.overtimeSelectTarget.value = "invalid"
    expect(controller.validateForm()).toBe(false)
    controller.overtimeSelectTarget.value = "SV-1"
    expect(controller.validateForm()).toBe(true)
  })
})
