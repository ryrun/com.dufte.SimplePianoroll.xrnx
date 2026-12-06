local selectedScale, selectedRoot, method = {value = 2}, {value = 1}, {value = 1}
local patternInstrument = {trigger_options = {scale_mode = "Blues Minor", scale_key = 3}}
local phraseInstrument = {trigger_options = {scale_mode = "Whole Tone", scale_key = 4}}
local scaleButtonText = ""
local scaleButton = {width = 64}
setmetatable(scaleButton, {__newindex = function(button, key, value)
    if key == "text" then
        -- Simulate native text assignment changing the width before Lua restores it.
        scaleButtonText = value
        button.width = 120
    else
        rawset(button, key, value)
    end
end, __index = function(_, key)
    if key == "text" then return scaleButtonText end
end})
local modules = {
    host = {song = {instruments = {patternInstrument}, selected_instrument_index = 1},
        canEditNotes = function() return true end},
    settings = {preferences = {scaleHighlightingMethod = method, manualScale = selectedScale, keyForSelectedScale = selectedRoot}},
    music = {}, scale = {}, controls = {}, geometry = {pianoKeyWidth = 64},
    dialog = {vbw = {currentscale = scaleButton}},
    session = {refreshStates = {}},
}
require("pianoroll.music")(modules)
require("pianoroll.scale")(modules)
local scale, music = modules.scale, modules.music

selectedScale.value = music.instrumentScales["Spanish Eight-Tone"]
assert(scale.setScaleHighlighting(false))
assert(scaleButton.width == 64 and scaleButton.tooltip == "Scale highlighting: C Spanish Eight-Tone")

local expected = {
    ["Natural Major"] = "0,2,4,5,7,9,11",
    ["Natural Minor"] = "0,2,3,5,7,8,10",
    ["Blues Major"] = "0,2,3,4,7,9",
    ["Blues Minor"] = "0,3,5,6,7,10",
    ["Pentatonic Major"] = "0,2,4,7,9",
    ["Pentatonic Minor"] = "0,3,5,7,10",
    ["Whole Tone"] = "0,2,4,6,8,10",
    ["Harmonic Minor"] = "0,2,3,5,7,8,11",
    ["Melodic Minor"] = "0,2,3,5,7,9,11",
    Dorian = "0,2,3,5,7,9,10",
    Phrygian = "0,1,3,5,7,8,10",
    Lydian = "0,2,4,6,7,9,11",
    Mixolydian = "0,2,4,5,7,9,10",
    Locrian = "0,1,3,5,6,8,10",
    ["Pentatonic Egyptian"] = "0,2,5,7,10",
    Augmented = "0,3,4,7,8,11",
    Prometheus = "0,2,4,6,9,10",
    Tritone = "0,1,4,6,7,10",
    ["Harmonic Major"] = "0,2,4,5,7,8,11",
    ["All Minor"] = "0,2,3,5,7,8,9,10,11",
    ["Phrygian Dominant"] = "0,1,4,5,7,8,10",
    ["Lydian Augmented"] = "0,2,4,6,8,9,11",
    ["Locrian Major"] = "0,2,4,5,6,8,10",
    ["Super Locrian"] = "0,1,3,4,6,8,10",
    ["Neapolitan Major"] = "0,1,3,5,7,9,11",
    ["Neapolitan Minor"] = "0,1,3,5,7,8,11",
    ["Romanian Minor"] = "0,2,3,6,7,9,10",
    ["Spanish Gypsy"] = "0,1,4,5,7,8,11",
    ["Hungarian Gypsy"] = "0,2,3,6,7,8,11",
    Enigmatic = "0,1,4,6,8,10,11",
    Overtone = "0,2,4,6,7,9,10",
    ["Diminished Half"] = "0,1,3,4,6,7,9,10",
    ["Diminished Whole"] = "0,2,3,5,6,8,9,11",
    ["Spanish Eight-Tone"] = "0,1,3,4,5,6,8,10",
    ["Nine-Tone Scale"] = "0,2,3,4,6,7,8,9,11",
}
assert(#music.manualScaleNames == 36)
for name, intervals in pairs(expected) do
    method.value = music.scaleMethods.manual
    selectedScale.value = assert(music.instrumentScales[name])
    for _, root in ipairs({1, 7}) do
        selectedRoot.value = root
        scale.setScaleHighlighting(false)
        assert(scale.currentMethod == method.value and scale.currentScale == selectedScale.value
            and scale.currentScaleOffset == root, name)
        assert(scaleButton.width == 64)
        local pitches = {}
        for interval = 0, 11 do
            if scale.noteInScale(60 + root - 1 + interval) then pitches[#pitches + 1] = interval end
        end
        assert(table.concat(pitches, ",") == intervals, name)
        assert(scale.isRootPitch(60 + root - 1))
    end
    method.value = music.scaleMethods.instrument
    patternInstrument.trigger_options.scale_mode = name
    patternInstrument.trigger_options.scale_key = selectedRoot.value
    scale.setScaleHighlighting(false)
    assert(scale.currentScale == selectedScale.value and scale.currentScaleOffset == selectedRoot.value, name)
end

method.value = music.scaleMethods.manual
patternInstrument.trigger_options.scale_mode, patternInstrument.trigger_options.scale_key = "Blues Minor", 3
selectedScale.value, selectedRoot.value = 2, 1
scale.switchToRelativeScale()
assert(selectedScale.value == 3 and selectedRoot.value == 10)
scale.switchToRelativeScale()
assert(selectedScale.value == 2 and selectedRoot.value == 1)
scale.setScaleHighlighting(false)
assert(scale.fitNoteToScale(65, 1, 119, true) == 64)
assert(scale.fitNoteToScale(119, 1, 119, true) == 117)

selectedScale.value = music.instrumentScales["Blues Major"]
scale.setScaleHighlighting(false)
assert(not scale.canSwitchToRelativeScale() and not scale.hasPentatonicScale())
assert(scale.findNoteInScale(65, 1) == 67 and scale.findNoteInScale(66, -1) == 64)
assert(scale.findNoteInScale(-1, -1) == nil and scale.findNoteInScale(120, 1) == nil)
assert(scale.fitNoteToScale(119, 1) == 117)
assert(music.romanNumeralsAndScaleDegree(scale.currentScale, 60, "Maj") == "-")

method.value = music.scaleMethods.instrument
assert(scale.instrumentScaleChanged() and scale.setScaleHighlighting(false))
assert(scale.currentScale == music.instrumentScales["Blues Minor"] and scale.currentScaleOffset == 3)
patternInstrument.trigger_options.scale_key = 5
assert(scale.instrumentScaleChanged() and scale.setScaleHighlighting(false))
assert(not scale.instrumentScaleChanged() and scale.currentScaleOffset == 5)
modules.host.phraseContext = {valid = true, instrument = phraseInstrument}
assert(scale.instrumentScaleChanged() and scale.setScaleHighlighting(false))
assert(scale.currentScale == music.instrumentScales["Whole Tone"] and scale.currentScaleOffset == 4)
phraseInstrument.trigger_options.scale_mode = "All Minor"
assert(scale.instrumentScaleChanged() and scale.setScaleHighlighting(false))
assert(scale.currentScale == music.instrumentScales["All Minor"] and scale.currentScaleOffset == 4)
phraseInstrument.trigger_options.scale_mode = "No scale"
assert(scale.instrumentScaleChanged() and scale.setScaleHighlighting(false))
local displayedScale, displayedRoot = scale.displayScale()
assert(displayedScale == 1 and displayedRoot == nil and not scale.hasActiveScale() and scale.noteInScale(61))
phraseInstrument.trigger_options.scale_mode = "Future scale"
assert(scale.instrumentScaleChanged() and scale.setScaleHighlighting(false))
assert(scale.currentScale == 2 and scale.currentScaleOffset == 1)
assert(selectedScale.value == music.instrumentScales["Blues Major"] and selectedRoot.value == 1)
method.value = music.scaleMethods.manual
assert(scale.setScaleHighlighting(false) and scale.currentScale == music.instrumentScales["Blues Major"])

-- Both dialogs share the method state and preserve the manual choice and root.
local views = {}
local methodSwitch
local builder = setmetatable({}, {__index = function(_, kind)
    return function(_, properties)
        if properties.visible == nil then properties.visible = true end
        if properties.id then views[properties.id] = properties end
        if kind == "switch" and properties.bind == method then methodSwitch = properties end
        return properties
    end
end})
modules.auxiliaryUi = {
    vbp = builder, vbwp = views, vbc = {DEFAULT_DIALOG_BUTTON_HEIGHT = 18}, dialogVars = {},
}
local menuEntries, menuOwner, menuAnchor
modules.host.app = {
    show_custom_dialog = function() return {visible = true} end,
    show_menu = function(_, owner, entries, anchor)
        menuOwner, menuEntries, menuAnchor = owner, entries, anchor
    end,
}
modules.host.manifest = {property = function() return {value = "test"} end}
modules.scaleDialog = {}
require("pianoroll.ui.scale_dialog")(modules)
modules.auxiliaryUi.dialogVars.preferencesObj = {visible = true}
modules.scaleDialog.scaleSelector("prefs_manual_scale", 140, "preferencesObj")
modules.scaleDialog.rootSelector("popup", "prefs_scale_root")
modules.dialog.windowObj = {visible = true}
modules.scaleDialog.showSetScaleDialog()
assert(table.concat(methodSwitch.items, ",") == "Manual,Instrument,Automatic")
assert(views.dialog_manual_scale.active and views.dialog_scale_root.active and not views.relative_scale.active)
views.dialog_manual_scale.notifier()
assert(menuOwner == modules.auxiliaryUi.dialogVars.setScaleObj and menuAnchor == views.dialog_manual_scale)
assert(#menuEntries == 36 and menuEntries[1].name == "None" and menuEntries[2].name == "---Major scale")
local counts = {0, 0, 0, 0, 0, 0, 0, 0, 0}
local previousTones = 0
for index = 4, #menuEntries do
    local entry = menuEntries[index]
    local path, separators = entry.name:gsub("^%-%-%-", "")
    local tones, name = path:match("^(%d+)%-tone Scales:(.+)$")
    tones = assert(tonumber(tones))
    assert(tones >= previousTones and tones >= 5 and tones <= 9)
    assert((separators == 1) == (tones ~= previousTones))
    previousTones = tones
    counts[tones] = counts[tones] + 1
    assert(entry.selected == (name == "Blues Major"))
end
assert(table.concat(counts, ",", 5) == "3,6,19,3,2")
menuEntries[3].invoke()
assert(selectedScale.value == 3 and views.prefs_manual_scale.text == "Minor scale ▾")
views.prefs_manual_scale.notifier()
assert(menuOwner == modules.auxiliaryUi.dialogVars.preferencesObj and menuAnchor == views.prefs_manual_scale)
assert(menuEntries[3].selected)
views.prefs_scale_root.notifier(8)
assert(views.relative_scale.active)
for _, nonManual in ipairs({music.scaleMethods.instrument, music.scaleMethods.automatic}) do
    method.value = nonManual
    methodSwitch.notifier()
    assert(not views.dialog_manual_scale.active and not views.dialog_scale_root.active and not views.relative_scale.active)
    assert(not views.prefs_manual_scale.active and not views.prefs_scale_root.active)
    assert(selectedScale.value == 3 and selectedRoot.value == 8)
end
assert(views.dialog_manual_scale.text == "None ▾" and not views.dialog_scale_root.visible and views.dialog_no_scale_root.visible)
menuEntries = nil
views.dialog_manual_scale.notifier()
assert(menuEntries == nil)
assert(views.prefs_scale_root.items[1] == "—")
local originalCount = table.count
table.count = function(list) return #list end
scale.usedNoteIndices = {1, 2, 4, 6, 7, 9, 11}
assert(scale.setScaleHighlighting(true))
table.count = originalCount
assert(views.dialog_manual_scale.text == "Major scale ▾" and views.prefs_manual_scale.text == "Major scale ▾")
assert(views.dialog_scale_root.value == 3 and views.dialog_scale_root.items[3] == "D")
assert(views.dialog_scale_root.visible and not views.dialog_no_scale_root.visible)
phraseInstrument.trigger_options.scale_mode, phraseInstrument.trigger_options.scale_key = "Blues Minor", 5
method.value = music.scaleMethods.instrument
methodSwitch.notifier()
assert(views.dialog_manual_scale.text == "Blues Minor ▾")
assert(views.dialog_scale_root.value == 5)
phraseInstrument.trigger_options.scale_key = 6
assert(scale.setScaleHighlighting(false) and views.prefs_scale_root.value == 6)
views.prefs_scale_root.notifier(10)
assert(selectedScale.value == 3 and selectedRoot.value == 8)
method.value = music.scaleMethods.manual
methodSwitch.notifier()
assert(views.dialog_manual_scale.active and views.dialog_scale_root.active and views.relative_scale.active)
assert(views.prefs_manual_scale.active and views.prefs_scale_root.active)
assert(views.dialog_manual_scale.text == "Minor scale ▾" and views.dialog_scale_root.value == 8)
assert(scale.setScaleHighlighting(false) and scale.currentScale == 3 and scale.currentScaleOffset == 8)
