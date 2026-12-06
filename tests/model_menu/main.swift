import Foundation

func menuRows(selected: String) -> [ModelMenuRow] {
    [
        ModelMenuRow(role: "AXStaticText", hasValue: false, labels: ["选择模型"], enabled: true, selected: false),
        ModelMenuRow(role: "AXButton", hasValue: false, labels: ["自动、根据需求调整回答"], enabled: true, selected: selected == "自动、根据需求调整回答"),
        ModelMenuRow(role: "AXButton", hasValue: false, labels: ["日常帮助、4 Hydrogen"], enabled: true, selected: selected == "日常帮助、4 Hydrogen"),
        ModelMenuRow(role: "AXButton", hasValue: false, labels: ["更深入的分析、4 Neon"], enabled: true, selected: selected == "更深入的分析、4 Neon"),
        ModelMenuRow(role: "AXButton", hasValue: false, labels: ["代码和复杂工作、4 Carbon"], enabled: true, selected: selected == "代码和复杂工作、4 Carbon"),
        ModelMenuRow(role: "AXButton", hasValue: true, labels: ["思考等级"], enabled: true, selected: false)
    ]
}

// 1. Existing conversation: popover is attached under window split group, not beneath selector button.
let siblingOnly = selectModelMenuPopover(
    selectorPopovers: [PopoverCandidate<String>](),
    windowPopovers: [
        PopoverCandidate(element: "split-group-popover", rows: menuRows(selected: "更深入的分析、4 Neon"))
    ]
)
precondition(siblingOnly?.element == "split-group-popover")
precondition(siblingOnly?.options?.count == 4)
precondition(siblingOnly?.options?.first(where: \.selected)?.name == "更深入的分析、4 Neon")

// 2. Fresh composer: popover is attached beneath selector button.
let nested = selectModelMenuPopover(
    selectorPopovers: [
        PopoverCandidate(element: "selector-popover", rows: menuRows(selected: "日常帮助、4 Hydrogen"))
    ],
    windowPopovers: []
)
precondition(nested?.element == "selector-popover")
precondition(nested?.options?.first(where: \.selected)?.name == "日常帮助、4 Hydrogen")

// 3. Unrelated window popover is skipped in favor of the actual model picker popover.
let unrelatedRows = [
    ModelMenuRow(role: "AXButton", hasValue: false, labels: ["关闭"], enabled: true, selected: false)
]
let filtered = selectModelMenuPopover(
    selectorPopovers: [],
    windowPopovers: [
        PopoverCandidate(element: "other-popover", rows: unrelatedRows),
        PopoverCandidate(element: "model-popover", rows: menuRows(selected: "自动、根据需求调整回答"))
    ]
)
precondition(filtered?.element == "model-popover")
precondition(filtered?.options?.first(where: \.selected)?.name == "自动、根据需求调整回答")

// 4. Unrecognized popover returns nil options so the caller closes it and fails explicitly.
let unrecognized = selectModelMenuPopover(
    selectorPopovers: [],
    windowPopovers: [PopoverCandidate(element: "unknown-popover", rows: unrelatedRows)]
)
precondition(unrecognized?.element == "unknown-popover")
precondition(unrecognized?.options == nil)

// 5. No popovers returns nil.
let missing = selectModelMenuPopover(
    selectorPopovers: [PopoverCandidate<String>](),
    windowPopovers: [PopoverCandidate<String>]()
)
precondition(missing == nil)

// 6. Selector token inference uniquely matches unambiguous models and rejects ambiguous/disabled ones.
func makeOptions(_ selected: String) -> [ModelOption] {
    parseModelOptions(menuRows(selected: selected))!
}
let defaultOptions = makeOptions("更深入的分析、4 Neon")
precondition(inferModelFromSelectorDescription("Neon 高，选择模型", in: defaultOptions) == "更深入的分析、4 Neon")
precondition(inferModelFromSelectorDescription("Hydrogen 中，选择模型", in: defaultOptions) == "日常帮助、4 Hydrogen")
precondition(inferModelFromSelectorDescription("自动，选择模型", in: defaultOptions) == "自动、根据需求调整回答")
let ambiguousOptions = [
    ModelOption(name: "Gemini 2.5 Pro", available: true, selected: true),
    ModelOption(name: "Gemini 2.5 Flash", available: true, selected: false)
]
precondition(inferModelFromSelectorDescription("Gemini 2.5 Flash, Select model", in: ambiguousOptions) == nil)
let disabledOptions = [
    ModelOption(name: "日常帮助、4 Hydrogen", available: false, selected: false),
    ModelOption(name: "更深入的分析、4 Neon", available: true, selected: true)
]
precondition(inferModelFromSelectorDescription("Hydrogen，选择模型", in: disabledOptions) == nil)

// 7. Multi-thinking-level rotation starting from Neon High completes the full 7-state cycle
//    without reopening the model popover (avoiding Gemini's 5-click Periodic Table Easter egg).
let cycle: [(model: String, desc: String)] = [
    ("更深入的分析、4 Neon", "Neon 高，选择模型"),
    ("自动、根据需求调整回答", "自动，选择模型"),
    ("日常帮助、4 Hydrogen", "Hydrogen，选择模型"),
    ("日常帮助、4 Hydrogen", "Hydrogen 中，选择模型"),
    ("日常帮助、4 Hydrogen", "Hydrogen 高，选择模型"),
    ("更深入的分析、4 Neon", "Neon，选择模型"),
    ("更深入的分析、4 Neon", "Neon 中，选择模型")
]

var index = 0
var menuReads = 0
let listedFromNeonHigh = try rotateModels(
    requested: nil,
    initialOptions: makeOptions(cycle[index].model),
    initialDescription: cycle[index].desc,
    advance: {
        index = (index + 1) % cycle.count
        return cycle[index].desc
    },
    readCurrentOptions: {
        menuReads += 1
        return makeOptions(cycle[index].model)
    }
)
precondition(listedFromNeonHigh.selected == "更深入的分析、4 Neon")
precondition(listedFromNeonHigh.available == Set([
    "自动、根据需求调整回答",
    "日常帮助、4 Hydrogen",
    "更深入的分析、4 Neon"
]))
precondition(index == 0)
precondition(menuReads == 0)

// 8. Starting from Hydrogen (low) does not prematurely stop on Hydrogen (medium).
index = 2
menuReads = 0
let listedFromHydrogenLow = try rotateModels(
    requested: nil,
    initialOptions: makeOptions(cycle[index].model),
    initialDescription: cycle[index].desc,
    advance: {
        index = (index + 1) % cycle.count
        return cycle[index].desc
    },
    readCurrentOptions: {
        menuReads += 1
        return makeOptions(cycle[index].model)
    }
)
precondition(listedFromHydrogenLow.selected == "日常帮助、4 Hydrogen")
precondition(listedFromHydrogenLow.available == Set([
    "自动、根据需求调整回答",
    "日常帮助、4 Hydrogen",
    "更深入的分析、4 Neon"
]))
precondition(index == 2)
precondition(menuReads == 0)

// 9. Requesting a specific available model advances past intermediate thinking levels
//    and verifies once via the real menu popover when landing on the target.
index = 2
menuReads = 0
let chosenNeon = try rotateModels(
    requested: "更深入的分析、4 Neon",
    initialOptions: makeOptions(cycle[index].model),
    initialDescription: cycle[index].desc,
    advance: {
        index = (index + 1) % cycle.count
        return cycle[index].desc
    },
    readCurrentOptions: {
        menuReads += 1
        return makeOptions(cycle[index].model)
    }
)
precondition(chosenNeon.selected == "更深入的分析、4 Neon")
precondition(index == 5)
precondition(menuReads == 1)

// 10. Ambiguous model prefixes fall back to reading the menu popover on each step.
var ambIdx = 0
menuReads = 0
let ambCycle: [(model: String, desc: String)] = [
    ("Gemini 2.5 Pro", "Gemini 2.5 Pro, Select model"),
    ("Gemini 2.5 Flash", "Gemini 2.5 Flash, Select model")
]
func makeAmbOptions(_ selected: String) -> [ModelOption] {
    [
        ModelOption(name: "Gemini 2.5 Pro", available: true, selected: selected == "Gemini 2.5 Pro"),
        ModelOption(name: "Gemini 2.5 Flash", available: true, selected: selected == "Gemini 2.5 Flash")
    ]
}
let listedAmbiguous = try rotateModels(
    requested: nil,
    initialOptions: makeAmbOptions(ambCycle[0].model),
    initialDescription: ambCycle[0].desc,
    advance: {
        ambIdx = (ambIdx + 1) % ambCycle.count
        return ambCycle[ambIdx].desc
    },
    readCurrentOptions: {
        menuReads += 1
        return makeAmbOptions(ambCycle[ambIdx].model)
    }
)
precondition(listedAmbiguous.available == Set(["Gemini 2.5 Pro", "Gemini 2.5 Flash"]))
precondition(ambIdx == 0)
precondition(menuReads == 1)

// 11. Requesting a locked model returns to the exact starting state and throws model_unavailable.
index = 0
var lockedError: BridgeError?
do {
    _ = try rotateModels(
        requested: "代码和复杂工作、4 Carbon",
        initialOptions: makeOptions(cycle[index].model),
        initialDescription: cycle[index].desc,
        advance: {
            index = (index + 1) % cycle.count
            return cycle[index].desc
        },
        readCurrentOptions: { makeOptions(cycle[index].model) }
    )
} catch let error as BridgeError {
    lockedError = error
}
precondition(lockedError?.code == "model_unavailable")
precondition(index == 0)

// 12. Single-model cycle terminates immediately without error.
let single = try rotateModels(
    requested: nil,
    initialOptions: makeOptions("更深入的分析、4 Neon"),
    initialDescription: "Neon，选择模型",
    advance: { "Neon，选择模型" },
    readCurrentOptions: { makeOptions("更深入的分析、4 Neon") }
)
precondition(single.selected == "更深入的分析、4 Neon")
precondition(single.available == Set(["更深入的分析、4 Neon"]))

// 13. Broken cycle that loops without returning to initial state fails with model_menu_unrecognized.
var brokenStep = 0
var brokenError: BridgeError?
do {
    _ = try rotateModels(
        requested: nil,
        initialOptions: makeOptions("更深入的分析、4 Neon"),
        initialDescription: "Neon 高，选择模型",
        advance: {
            brokenStep += 1
            return brokenStep % 2 == 1 ? "自动，选择模型" : "Hydrogen，选择模型"
        },
        readCurrentOptions: {
            makeOptions(brokenStep % 2 == 1 ? "自动、根据需求调整回答" : "日常帮助、4 Hydrogen")
        }
    )
} catch let error as BridgeError {
    brokenError = error
}
precondition(brokenError?.code == "model_menu_unrecognized")
