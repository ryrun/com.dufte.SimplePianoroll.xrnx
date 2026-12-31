local function observable()
    local callbacks = {}
    return {
        count = 0,
        has_notifier = function(_, callback) return callbacks[callback] == true end,
        add_notifier = function(self, callback)
            assert(not callbacks[callback], "Notifier already registered")
            callbacks[callback] = true
            self.count = self.count + 1
        end,
        remove_notifier = function(self, callback)
            assert(callbacks[callback])
            callbacks[callback] = nil
            self.count = self.count - 1
        end,
        notify = function(_, ...)
            for callback in pairs(callbacks) do callback(...) end
        end,
    }
end

local trackProperties = {
    "volume_column_visible", "panning_column_visible", "delay_column_visible",
    "name", "color", "mute_state", "solo_state",
}
local function track()
    local columns = {observable(), observable()}
    local value = {
        type = 1,
        name = "Track",
        max_note_columns = #columns,
        column_is_muted_observable = function(_, index) return columns[index] end,
    }
    for _, property in ipairs(trackProperties) do
        value[property .. "_observable"] = observable()
    end
    return value
end

local function instrument()
    return {name = "", name_observable = observable(), plugin_properties = {plugin_device_observable = observable()}}
end

local trackA, trackB = track(), track()
local firstInstrument = instrument()
local lines = observable()
local song = {
    selected_track = trackA,
    selected_pattern_index = 1,
    selected_track_index = 1,
    sequencer_track_count = 1,
    selected_pattern = {
        number_of_lines = 64,
        number_of_lines_observable = observable(),
        add_line_notifier = function(_, callback) lines:add_notifier(callback) end,
        remove_line_notifier = function(_, callback) lines:remove_notifier(callback) end,
    },
    transport = {
        lpb_observable = observable(), playing_observable = observable(),
        loop_start = {line = 1, sequence = 1}, loop_end = {line = 64, sequence = 1},
        loop_start_beats = 0, loop_end_beats = 16, song_length_beats = 16,
        edit_pos = {line = 1, sequence = 1},
    },
    instruments = {firstInstrument},
    instruments_observable = observable(),
    selected_pattern_track_observable = observable(),
    selected_pattern_observable = observable(),
    selected_pattern_index_observable = observable(),
    selected_track_observable = observable(),
}
local tool = {app_new_document_observable = observable(), app_idle_observable = observable(),
    app_release_document_observable = observable()}
local dialog = {restoreFocus = function() end}
-- Skip drawing while still exercising the normal session entry point.
dialog.windowObj = {visible = true, close = function() end}
local modules = {
    session = {}, host = {}, dialog = dialog, editor = {}, controls = {},
    grid = {cancelDragMeasurement = function() end, resetGhostLayer = function() end, resetDrumKit = function() end},
    preview = {}, timeline = {}, selection = {resetPatternSnapshot = function() end}, geometry = {},
    actions = {}, input = {clearHeldNotes = function() end},
    mouse = {cancelPianoKeys = function() end, cancelTimelineDrag = function() end, cancelSongScrub = function() end,
        cancelGridPreview = function() end,
        cancelNoteDragScroll = function() end},
    histogram = {}, toolbar = {}, toolPanel = {}, pattern = {},
    auxiliaryUi = {dialogVars = {}}, colors = {colorDefault = {}, colorStepOn = {}},
    settings = {
        preferences = {showToolPanel = {value = true}, gridXZoom = {value = 1}, gridWidth = {value = 64}},
        defaultPreferences = {gridXZoomMin = 0.05, gridXZoomMax = 4},
    },
}
local savedRenoise = renoise
renoise = {
    song = function() return song end,
    app = function() return {} end,
    tool = function() return tool end,
    Document = {create = function() return function() return {load_from = function() end} end end},
    Track = {TRACK_TYPE_SEQUENCER = 1, TRACK_TYPE_MASTER = 2, TRACK_TYPE_SEND = 3, TRACK_TYPE_GROUP = 4},
    InstrumentPhrase = {PLAY_PATTERN = 1, PLAY_SCRIPT = 2, MAX_NUMBER_OF_NOTE_COLUMNS = 12},
    Instrument = {PHRASES_PLAY_SELECTIVE = 2},
}
require("pianoroll.host")(modules)
require("pianoroll.ui.dialog")(modules)
dialog.restoreFocus = function() end
require("pianoroll.geometry")(modules)
modules.scale = {instrumentScaleChanged = function() return false end}
require("pianoroll.session")(modules)
modules.session.main_function()
modules.session.main_function()

song.transport.follow_player = false
modules.session.pauseFollowPlayerWhileEditing(true)
assert(modules.session.wasFollowPlayer == nil)
song.transport.follow_player = true
modules.session.pauseFollowPlayerWhileEditing(true)
modules.session.pauseFollowPlayerWhileEditing(true)
assert(not song.transport.follow_player and modules.session.wasFollowPlayer == true)
dialog.windowObj.visible = false
tool.app_idle_observable:notify()
assert(song.transport.follow_player and modules.session.wasFollowPlayer == nil)
dialog.windowObj.visible = true
song.transport.follow_player = nil

local function checkTrack(value)
    for _, property in ipairs(trackProperties) do
        assert(value[property .. "_observable"].count == 1, property)
    end
    for index = 1, value.max_note_columns do
        assert(value:column_is_muted_observable(index).count == 1)
    end
end

checkTrack(trackA)
song.selected_track = trackB
song.selected_track_observable:notify()
checkTrack(trackB)
song.selected_track = trackA
song.selected_track_observable:notify()
checkTrack(trackA)

local addedInstrument = instrument()
table.insert(song.instruments, addedInstrument)
song.instruments_observable:notify()
song.instruments_observable:notify()
for _, item in ipairs(song.instruments) do
    assert(item.name_observable.count == 1)
    assert(item.plugin_properties.plugin_device_observable.count == 1)
end

local refresh = modules.session.refreshStates
refresh.refreshControls = false
trackA:column_is_muted_observable(2):notify()
assert(refresh.refreshControls, "Column mute changes must refresh the controls")
refresh.refreshControls = false
addedInstrument.name_observable:notify()
assert(refresh.refreshControls, "Instrument changes must refresh the controls")
refresh.refreshPianoRollNeeded = false
assert(lines.count == 1)
lines:notify({pattern = 1, track = 1, line = 8})
assert(refresh.refreshPianoRollNeeded, "Line changes must request a piano roll refresh")
assert(modules.session.takePatternLineChanges()[8])
assert(next(modules.session.takePatternLineChanges()) == nil)
lines:notify({pattern = 2, track = 1, line = 8})
assert(next(modules.session.takePatternLineChanges()) == nil)

modules.grid.currentGhostTrack = 2
refresh.updateGhostTrackCanvas, refresh.refreshPianoRollNeeded, refresh.blockLineModifier = false, false, true
lines:notify({pattern = 1, track = 1, line = 9})
assert(not refresh.updateGhostTrackCanvas)
lines:notify({pattern = 1, track = 2, line = 9})
assert(refresh.updateGhostTrackCanvas and not refresh.refreshPianoRollNeeded)
refresh.updateGhostTrackCanvas, refresh.blockLineModifier = false, false
modules.grid.currentGhostTrack = nil
modules.session.takePatternLineChanges()


-- Exercise the locked window through the same track observer and idle callback.
modules.music = {}
require("pianoroll.music")(modules)
require("pianoroll.scale")(modules)
modules.geometry.noteOffset = 0
modules.geometry.gridHeight = 2
modules.geometry.gridStepSizeH = 15
modules.geometry.pianoKeyWidth = 64
local preferences = modules.settings.preferences
preferences.chordDetection = {value = true}
preferences.noteLengthDisplay = {value = 1}
preferences.notePreview = {value = true}
preferences.noNotePreviewDuringSongPlayback = {value = false}
preferences.phraseNotePreview = {value = true}
preferences.scaleHighlightingMethod, preferences.manualScale = {value = modules.music.scaleMethods.manual}, {value = 1}
preferences.keyboardStyle = {value = 1}
preferences.keyLabels = {value = 4}
require("pianoroll.ui.colors")(modules)
modules.colors.colorKeyWhite = {255, 255, 255}
modules.colors.colorKeyBlack = {20, 20, 20}
require("pianoroll.actions")(modules)
require("pianoroll.input")(modules)
require("pianoroll.mouse")(modules)
require("pianoroll.preview")(modules)
require("pianoroll.ui.controls")(modules)
require("pianoroll.ui.grid")(modules)
require("pianoroll.ui.toolbar")(modules)
require("pianoroll.ui.tool_panel")(modules)
local views = {
    timelinemousecontrol = {cursor = "zoom"},
    locked_track_label = {update = function() end}, canvas_selection = {visible = true}, canvas_ghosttrack = {visible = true},
    pianorollColumns = {remove_child = function() end}, se = {}, sp = {}, trackcolor = {}, chorddetection = {},
    currentscale = {text = ""}, currentnotes = {}, currentchord = {}, chordprog = {},
    notepreview = {}, toolpanelbtn = {}, ghosttracks = {}, ghosttrackmirror = {}, solo = {}, mute = {},
    key_state = {}, k1 = {active = false}, k2 = {active = false},
}
local anonymousControls, lengthMenus = {}, {}
local vb = setmetatable({}, {__index = function(_, kind)
    return function(_, properties)
        if properties.active == nil then properties.active = true end
        if properties.id then views[properties.id] = properties end
        local child = properties[1]
        if properties.mouse_handler and child and (child.id == "note_len" or child.id == "arp_notelen") then
            lengthMenus[child.id] = properties.mouse_handler
        end
        if kind == "button" and not properties.id and properties.tooltip then
            anonymousControls[properties.tooltip] = properties
        end
        return properties
    end
end})
dialog.noteSlider = {max = 120, pagestep = 42, width = 8}
dialog.vb, dialog.vbw = vb, views
modules.toolbar.createToolbar()
modules.toolPanel.createToolPanel()
local undo = anonymousControls["Undo"]
if not undo then
    for tooltip, button in pairs(anonymousControls) do
        if tooltip:match("^Undo") then undo = button end
    end
end
assert(undo, "Missing Undo button in tool panel")
local undoCalls = 0
function song:undo() undoCalls = undoCalls + 1 end
local histogramClosed = false
modules.histogram.histogramObj = {
    visible = true,
    close = function(self) self.visible = false; histogramClosed = true end,
}

local function switchTrack(value)
    song.selected_track = value
    song.selected_track_observable:notify()
end

local expected = {"MASTER TRACK", "SEND TRACK", "GROUP TRACK"}
local masterTrack
modules.mouse.xypadpos.leftClick = true
modules.mouse.xypadpos.removemode = true
modules.editor.afterEditProcessTime = 0

for i, label in ipairs(expected) do
    local unsupported = track()
    unsupported.type = i + 1
    unsupported.name = label
    unsupported.color = {96, 96, 96}
    if unsupported.type == renoise.Track.TRACK_TYPE_MASTER then masterTrack = unsupported end
    local window = dialog.windowObj
    switchTrack(unsupported)
    tool.app_idle_observable:notify()
    assert(dialog.windowObj == window and window.visible)
    assert(views.locked_track_label.visible and modules.grid.lockedTrackText == label)
    assert(not views.canvas_selection.visible and not views.canvas_ghosttrack.visible)
    assert(not views.mode_pen.active and not undo.active and views.playbutton.active and views.loopbutton.active)
    undo.notifier()
    assert(undoCalls == 0)
    assert(modules.actions.executeToolAction("undo") == false)
    local keyEvent = {name = "delete", state = "pressed"}
    local mouseEvent = {type = "down"}
    assert(modules.input.handleKeyEvent(keyEvent) == false)
    modules.input.midiInCallback({0x90, 60, 127})
    assert(modules.mouse.handleMouse(mouseEvent) == mouseEvent)
end
assert(histogramClosed)
assert(not modules.mouse.xypadpos.leftClick and not modules.mouse.xypadpos.removemode)
assert(modules.editor.afterEditProcessTime == nil)
views.loopbutton.notifier()
assert(song.transport.loop_pattern == true)

-- A locked track can also be the selected track when the window opens.
switchTrack(masterTrack)
dialog.windowObj = nil
dialog.windowContent = {}
dialog.setScrollbarValue = function() end
modules.settings.preferences.forceSelectMode = {value = false}
modules.session.refreshStates.rebuildWindowDialog = false
local buildInfo = "Stable"
modules.host.manifest.property = function(_, key)
    return {value = key == "BuildInfo" and buildInfo or "test"}
end
local title, keyHandler
modules.host.app.show_custom_dialog = function(_, name, _, handler)
    title, keyHandler = name, handler
    return {visible = true}
end
modules.session.main_function()
assert(dialog.windowObj.visible and modules.grid.lockedTrackText == "MASTER TRACK")
assert(views.timelinemousecontrol.cursor == "default")
assert(title == "Simple Pianoroll vtest")
assert(views.trackcolor.text == "MASTER TRACK" and not views.trackcolor.active)
song.selected_pattern_index = 13
song.selected_pattern_index_observable:notify()
tool.app_idle_observable:notify()
assert(views.trackcolor.text == "MASTER TRACK")
song.selected_pattern_index = 1
song.selected_pattern_index_observable:notify()

assert(views.k1.text == "C-0" and views.k1.color == modules.colors.colorKeyWhite)
assert(views.k2.text == "C#0" and views.k2.color == modules.colors.colorKeyBlack)
assert(not views.k1.active and not views.k2.active)
local key = {name = "delete", state = "pressed"}
song.transport.edit_mode = true
assert(keyHandler(dialog.windowObj, key) == key and song.transport.edit_mode)

-- The same window can accept note actions again on a sequencer track.
switchTrack(trackA)
assert(modules.session.refreshStates.refreshPianoRollNeeded)
dialog.setNoteControlsEnabled(true)
assert(views.timelinemousecontrol.cursor == "zoom")
assert(views.mode_pen.active and undo.active)
undo.notifier()
assert(undoCalls == 1)

local states = modules.session.refreshStates
states.refreshPianoRollNeeded = false
assert(modules.session.editDraggedNotes(function()
    lines:notify({pattern = 1, track = 1, line = 8})
    states.refreshPianoRollNeeded = true
    return "edited"
end) == "edited")
assert(not states.refreshPianoRollNeeded, "An in-place drag update defers the rebuild")
assert(modules.session.takePatternLineChanges()[8])
lines:notify({pattern = 1, track = 1, line = 9})
assert(states.refreshPianoRollNeeded, "An external edit still schedules a rebuild during a drag")
modules.session.editDraggedNotes(function() end)
assert(states.refreshPianoRollNeeded, "Drag edits preserve a previously requested rebuild")
states.refreshPianoRollNeeded = false
modules.editor.afterEditProcessTime = 0
modules.session.finishNoteDrag()
assert(states.refreshPianoRollNeeded and modules.editor.afterEditProcessTime == -math.huge)
states.refreshPianoRollNeeded = false
modules.session.finishNoteDrag()
assert(not states.refreshPianoRollNeeded, "Each release requests at most one final rebuild")

-- Pin a phrase by object identity and use its notifiers even while the native selection changes.
renoise.Track = {TRACK_TYPE_SEQUENCER = 1}
local function phrase(name, lpb, length)
    local changed, muted = observable(), {}
    for i = 1, 12 do muted[i] = observable() end
    local item = {
        name = name, lpb = lpb, number_of_lines = length, base_note = 48,
        playback_mode = renoise.InstrumentPhrase.PLAY_PATTERN,
        add_line_notifier = function(_, callback) changed:add_notifier(callback) end,
        remove_line_notifier = function(_, callback) changed:remove_notifier(callback) end,
        column_is_muted_observable = function(_, index) return muted[index] end,
    }
    for _, property in ipairs({
        "name", "playback_mode", "number_of_lines", "lpb", "visible_note_columns",
        "volume_column_visible", "panning_column_visible", "delay_column_visible", "instrument_column_visible",
    }) do
        item[property .. "_observable"] = observable()
    end
    return item, changed
end
local phraseA, phraseALines = phrase("Bass", 7, 23)
local phraseB, phraseBLines = phrase("Lead", 3, 5)
firstInstrument.name = "Synth"
firstInstrument.phrases = {phraseA, phraseB}
firstInstrument.phrases_observable = observable()
firstInstrument.samples = {{name = "Kick"}, {name = "Snare"}}
firstInstrument.samples_observable = observable()
firstInstrument.phrase_program, firstInstrument.phrase_playback_mode = 127, 3
song.selected_instrument, song.selected_phrase = firstInstrument, phraseA
song.selected_instrument_index, song.selected_phrase_index = 1, 1

local dialogs = 0
modules.host.app.show_custom_dialog = function(_, name, _, handler)
    dialogs = dialogs + 1
    title, keyHandler = name, handler
    return {visible = true, close = function(self) self.visible = false end}
end
dialog.windowObj.close = function(self) self.visible = false end
dialog.createPianoRollDialog = function() end
renoise.ViewBuilder = function() return {views = views} end
modules.colors.initColors = function() end
local fillPianoRoll = modules.grid.fillPianoRoll
modules.grid.fillPianoRoll = function() end
modules.timeline.fillTimeline = function() end
local refreshNoteControls = modules.controls.refreshNoteControls
modules.controls.refreshNoteControls = function() end
local function checkToolPanelColor()
    for _, visible in ipairs({true, false, true}) do
        views.toolpanel.visible = visible
        refreshNoteControls()
        assert(views.toolpanelbtn.color == (visible and modules.colors.colorStepOn or modules.colors.colorDefault))
    end
end
local defaults = modules.settings.defaultPreferences
defaults.gridStepSizeW, defaults.gridStepSizeH = 16, 15
preferences.gridSpacing, preferences.gridHeight = {value = 4}, {value = 24}

buildInfo = "Beta · Build date: 2026-12-02 12:00 UTC, Commit: a123456"
renoise.ApplicationWindow = {
    MIDDLE_FRAME_PATTERN_EDITOR = 1, MIDDLE_FRAME_MIXER = 2, MIDDLE_FRAME_INSTRUMENT_PHRASE_EDITOR = 3,
}
local appWindow = {active_middle_frame = renoise.ApplicationWindow.MIDDLE_FRAME_INSTRUMENT_PHRASE_EDITOR}
modules.host.app.window = appWindow
local keybindings = {}
function tool:add_menu_entry() end
function tool:add_keybinding(entry) keybindings[entry.name] = entry.invoke end
modules.commands = {}
require("pianoroll.commands")(modules)
modules.commands.registerCommands()
local openFromGlobalShortcut = assert(keybindings["Global:Simple Pianoroll:Edit with Simple Pianoroll ..."])

local status
modules.host.app.show_status = function(_, message) status = message end
dialog.windowObj:close()
song.selected_phrase = nil
openFromGlobalShortcut()
assert(dialogs == 0 and not dialog.windowObj.visible)
assert(status == "Simple Pianoroll: Select a phrase in the Phrase Editor first.")
assert(appWindow.active_middle_frame == renoise.ApplicationWindow.MIDDLE_FRAME_INSTRUMENT_PHRASE_EDITOR)
song.selected_phrase = phraseA
openFromGlobalShortcut()
assert(appWindow.active_middle_frame == renoise.ApplicationWindow.MIDDLE_FRAME_INSTRUMENT_PHRASE_EDITOR)
assert(dialogs == 1 and title == "Simple Pianoroll vtest - Beta (a123456)")
local target = assert(modules.host.noteTarget())
assert(target.sequence == phraseA and target.lpb == 7 and target.numberOfLines == 23)
require("pianoroll.pattern")(modules)
checkToolPanelColor()
assert(views.chorddetection.visible)
preferences.chordDetection.value = false
refreshNoteControls()
assert(not views.chorddetection.visible)
preferences.chordDetection.value = true
refreshNoteControls()
assert(views.trackcolor.text == "Bass" and views.trackcolor.active)
assert(views.trackcolor.width == modules.geometry.pianoKeyWidth + dialog.noteSlider.width)
assert(not views.ins.active and views.playbutton.active)
assert(#views.ins.items == 1 and views.ins.items[1] == "Synth")
assert(not views.instrument_editor.active)
views.instrument_editor.notifier()
local pinnedPlugin = {external_editor_available = true, external_editor_visible = false}
firstInstrument.plugin_properties.plugin_device = pinnedPlugin
firstInstrument.plugin_properties.plugin_device_observable:notify()
refreshNoteControls()
assert(views.instrument_editor.active)
local otherPlugin = {external_editor_available = true, external_editor_visible = false}
addedInstrument.plugin_properties.plugin_device = otherPlugin
song.selected_instrument = addedInstrument
views.instrument_editor.notifier()
assert(pinnedPlugin.external_editor_visible and not otherPlugin.external_editor_visible and dialog.windowObj.visible)
song.selected_instrument = firstInstrument
phraseA.name = "Bass renamed"
phraseA.name_observable:notify()
assert(states.refreshControls)
refreshNoteControls()
assert(views.trackcolor.text == "Bass renamed")
firstInstrument.name = "Synth renamed"
firstInstrument.name_observable:notify()
assert(states.refreshControls)
refreshNoteControls()
assert(views.ins.items[1] == "Synth renamed")
firstInstrument.name = "Synth"
for _, tooltip in ipairs({
    "Undo last performed Renoise action ...",
    "Cut all or selected notes ...",
    "Invert note selection ...",
    "Transpose selected or all notes up one octave ...",
    "Create an Arpeggio with the current note length for selected or all notes ...",
}) do
    assert(anonymousControls[tooltip].active, tooltip)
end
assert(views.arp_mode.active and views.arp_notelen.active and views.arp_notelen.tonumber("beat") == 7)
assert(views.tool_panel_paste_current.text == "Paste with Cur. Sample" and not views.tool_panel_paste_current.active)
undo.notifier()
assert(undoCalls == 2)
phraseA.instrument_column_visible = true
phraseA.instrument_column_visible_observable:notify()
assert(states.refreshControls)
refreshNoteControls()
assert(views.ins.active and views.ins.items[3] == "Snare [01] - Synth" and views.tool_panel_paste_current.active)
assert(views.ins.items[1] == "None [--] - Synth" and views.ins.value == 1)
views.ins.notifier(3)
assert(modules.host.phraseContext.sample == 1)
assert(views.ins.tooltip == "Snare [01] - Synth")

assert(views.note_len.active and views.note_len.tonumber("beat") == 7)
local arpLength = views.arp_notelen.value
assert(views.note_len.tostring(2) == "2" and views.arp_notelen.tostring(3) == "3")
assert(views.note_len.tostring(28) == "28")
preferences.noteLengthDisplay.value = 2
refreshNoteControls()
assert(views.note_len.tostring(2) == "1/14")
assert(views.arp_notelen.value == arpLength)
phraseA.lpb = 6
phraseA.lpb_observable:notify()
assert(states.refreshControls)
refreshNoteControls()
for _, field in ipairs({views.note_len, views.arp_notelen}) do
    assert(field.tostring(1) == "1/16T" and field.tostring(3) == "1/8")
    assert(field.tostring(2) == "1/8T" and field.tonumber("1/8T") == 2)
    assert(field.tonumber("1/8") == 3 and field.tonumber("1/16") == nil)
    assert(field.tostring(24) == "Bar" and field.tonumber("Bar") == 24 and field.tonumber("1/1") == 24)
    assert(field.tonumber("bar") == 24 and field.tonumber(" 5 ") == 5)
    assert(field.tonumber("1/0") == nil and field.tonumber("513") == nil)
end
assert(views.arp_notelen.value == arpLength)
local lengthMenu
local leftClick = {type = "down", button = "left"}
local rightPress, rightRelease = {type = "down", button = "right"}, {type = "up", button = "right"}
modules.host.app.show_menu = function(_, owner, entries)
    assert(owner == dialog.windowObj)
    lengthMenu = entries
end
assert(lengthMenus.note_len(leftClick) == leftClick and lengthMenu == nil)
assert(lengthMenus.note_len(rightPress) == nil and lengthMenu == nil)
assert(lengthMenus.note_len(rightRelease) == nil)
for index, name in ipairs({"1/2", "1/4", "1/8", "1/8T", "1/16T"}) do
    assert(lengthMenu[index].name == name)
end
assert(#lengthMenu == 5 and lengthMenu[4].selected)
assert(lengthMenus.arp_notelen(rightRelease) == nil)
lengthMenu[5].invoke()
assert(views.arp_notelen.value == 1 and views.note_len.value == 2)
views.arp_notelen.value = arpLength
phraseA.lpb = 7
phraseA.lpb_observable:notify()
refreshNoteControls()
local noteChanges = {}
modules.selection.noteSelection = {{}}
modules.editor.changePropertiesOfSelectedNotes = function(...)
    noteChanges[#noteChanges + 1] = {...}
end
views.ins.notifier(2)
assert(modules.host.phraseContext.sample == 0 and noteChanges[#noteChanges][6] == 0)
for _, control in ipairs({
    {button = "notecolumn_vel", field = "note_vel", property = "volume_column_visible", argument = 1},
    {button = "notecolumn_pan", field = "note_pan", property = "panning_column_visible", argument = 5},
    {button = "notecolumn_delay", field = "note_dly", property = "delay_column_visible", argument = 3},
}) do
    assert(views[control.button].active and not views[control.field].active)
    views[control.button].notifier()
    assert(phraseA[control.property] and not song.selected_track[control.property])
    phraseA[control.property .. "_observable"]:notify()
    assert(states.refreshControls)
    refreshNoteControls()
    assert(views[control.field].active)
    views[control.field].notifier(32)
    assert(noteChanges[#noteChanges][control.argument] == 32)
end
assert(views.note_end_vel.active and views.note_end_dly.active)
local histogramOpens = 0
modules.histogram.showHistogram = function() histogramOpens = histogramOpens + 1 end
anonymousControls["Histogram (Alt+H)"].notifier()
assert(histogramOpens == 1)
preferences.disableKeyHandler, preferences.swapCtrlAlt = {value = false}, {value = false}
preferences.azertyMode = {value = false}
assert(keyHandler(nil, {name = "h", modifiers = "alt", state = "pressed"}) == nil)
assert(histogramOpens == 2)
modules.selection.noteSelection = {}

-- Wheel navigation uses the Phrase grid and scrollbars, including horizontal scroll and zoom.
dialog.setScrollbarValue = function(value, slider) slider.value = value end
dialog.stepSlider = {value = 0, min = 0, max = 64, pagestep = 16}
dialog.noteSlider.value = 20
preferences.scrollWheelSpeed = {value = 3}
views.timelinemousecontrol = {width = 1024}
views.canvas = {width = 1024}
modules.mouse.handleMouse({type = "wheel", direction = "down", hover_views = {}})
assert(dialog.noteSlider.value == 23)
modules.mouse.handleScrollWheel({direction = "down", modifier_flags = {shift = true}, hover_views = {}})
assert(dialog.stepSlider.value == 3)
modules.mouse.handleScrollWheel({direction = "left", hover_views = {}})
assert(dialog.stepSlider.value == 0)
modules.mouse.handleScrollWheel({direction = "up", modifier_flags = {control = true},
    hover_views = {{id = "canvas"}}, position = {x = 0}})
assert(preferences.gridXZoom.value < 1 and states.refreshTimeline and states.updateGridCanvas)

local fillTimeline = modules.timeline.fillTimeline
require("pianoroll.ui.timeline")(modules)
modules.timeline.fillTimeline = fillTimeline
views.se.origin, views.sp.origin = {x = -999, y = 2}, {x = -999, y = 6}
song.selected_phrase_line_index = 5
modules.timeline.refreshEditPosIndicator()
assert(views.se.visible and views.se.origin.x > 0)
local oldX = views.se.origin.x
song.selected_phrase_line_index = 8
modules.timeline.refreshEditPosIndicator()
assert(views.se.origin.x > oldX)
assert(views.mode_audiopreview.active)
views.mode_audiopreview.notifier()
assert(modules.input.audioPreviewMode)

-- Phrase mode polls Renoise even while the pointer is stationary.
views.mode_pen.notifier()
preferences.midiIn = {value = false}
preferences.keyInfoTime = {value = 1}
local realRefreshControls = modules.controls.refreshNoteControls
modules.controls.refreshNoteControls = refreshNoteControls
refreshNoteControls()
assert(views.pianorollColumns.cursor == "pencil")
modules.host.app.key_modifier_states = {control = "pressed"}
tool.app_idle_observable:notify()
assert(views.pianorollColumns.cursor == "default")
modules.host.app.key_modifier_states.control = "released"
tool.app_idle_observable:notify()
assert(views.pianorollColumns.cursor == "pencil")
modules.controls.refreshNoteControls = realRefreshControls

-- An instrument scale change refreshes the pinned Phrase without a mouse or note event.
local previousFill = modules.grid.fillPianoRoll
local scaleRefreshes = 0
modules.grid.fillPianoRoll = function()
    scaleRefreshes = scaleRefreshes + 1
    modules.scale.setScaleHighlighting(false)
    states.refreshPianoRollNeeded = false
end
preferences.scaleHighlightingMethod.value = modules.music.scaleMethods.instrument
firstInstrument.trigger_options = {scale_mode = "Blues Major", scale_key = 1}
tool.app_idle_observable:notify()
assert(views.currentscale.text == "C Blues Maj")
firstInstrument.trigger_options.scale_key = 8
tool.app_idle_observable:notify()
assert(views.currentscale.text == "G Blues Maj")
tool.app_idle_observable:notify()
assert(scaleRefreshes == 2)
preferences.scaleHighlightingMethod.value = modules.music.scaleMethods.manual
modules.grid.fillPianoRoll = previousFill

local previewOn, previewOff = 0, 0
function song:trigger_instrument_note_on(instrument, trackIndex, pitch)
    assert(instrument == 1 and trackIndex == 1 and pitch == 48)
    assert(firstInstrument.phrase_program == 1 and firstInstrument.phrase_playback_mode == 2)
    previewOn = previewOn + 1
end
function song:trigger_instrument_note_off(instrument, trackIndex, pitch)
    assert(instrument == 1 and trackIndex == 1 and pitch == 48)
    previewOff = previewOff + 1
end
views.playbutton.notifier()
assert(previewOn == 1 and firstInstrument.phrase_program == 127 and firstInstrument.phrase_playback_mode == 3)
assert(not modules.preview.canPreviewEditNotes(song) and not modules.preview.holdPianoKey(song, 48))
assert(states.refreshControls)
refreshNoteControls()
assert(views.notepreview.color == modules.colors.colorDefault)
modules.timeline.refreshPlaybackPosIndicator()
assert(not views.sp.visible)
anonymousControls["Stop playing"].notifier()
assert(previewOff == 1)
assert(modules.preview.canPreviewEditNotes(song))
assert(states.refreshControls)
refreshNoteControls()
assert(views.notepreview.color == modules.colors.colorStepOn)

phraseA.looping = true
assert(keyHandler(nil, {name = "space", modifiers = "", state = "pressed"}) == nil)
assert(previewOn == 2)
assert(keyHandler(nil, {name = "space", modifiers = "", state = "pressed"}) == nil)
assert(previewOn == 3 and previewOff == 2)
assert(keyHandler(nil, {name = "space", modifiers = "shift", state = "pressed"}) == nil)
assert(previewOff == 3)
modules.timeline.refreshPlaybackPosIndicator()
assert(not views.sp.visible)
local stopPreviewNotes = modules.preview.stopPreviewNotes
local stoppedForPlayback = 0
modules.preview.stopPreviewNotes = function(targetSong)
    assert(rawequal(targetSong, song))
    stoppedForPlayback = stoppedForPlayback + 1
end
song.transport.playing = true
song.transport.playing_observable:notify()
assert(stoppedForPlayback == 1 and states.refreshControls)
song.transport.playing = false
song.transport.playing_observable:notify()
assert(stoppedForPlayback == 2)
modules.preview.stopPreviewNotes = stopPreviewNotes
local songMeta = {__eq = function() error("Song does not support equality") end}
setmetatable(song, songMeta)
local anotherSongHandle = setmetatable({}, songMeta)
assert(modules.host.canEditNotes(anotherSongHandle))
assert(modules.host.noteTarget(anotherSongHandle).sequence == phraseA)
assert(phraseALines.count == 1 and phraseBLines.count == 0)
song.selected_phrase, song.selected_phrase_index = phraseB, 2
switchTrack(masterTrack)
assert(modules.host.canEditNotes() and modules.host.noteTarget().sequence == phraseA)
song.selected_phrase_line_index = 1
modules.timeline.refreshEditPosIndicator()
assert(modules.host.phraseContext.editLine == 8)

states.refreshPianoRollNeeded = false
lines:notify({pattern = 1, track = 1, line = 8})
assert(not states.refreshPianoRollNeeded)
phraseALines:notify({line = 4})
assert(states.refreshPianoRollNeeded and modules.session.takePatternLineChanges()[4])

phraseB.playback_mode = renoise.InstrumentPhrase.PLAY_SCRIPT
buildInfo = "Beta"
modules.session.openPhrase()
assert(dialogs == 2 and title == "Simple Pianoroll vtest - Beta")
assert(phraseALines.count == 0 and phraseBLines.count == 1)
assert(not modules.host.canEditNotes() and modules.host.noteTarget() == nil)
for row = 1, modules.geometry.gridHeight do views["k" .. row] = views["k" .. row] or {} end
modules.grid.showLockedTrack(song.selected_track)
assert(modules.grid.lockedTrackText == "PHRASE SCRIPT")
refreshNoteControls()
assert(views.trackcolor.active)
assert(not views.ins.active and not views.mode_pen.active and views.playbutton.active)
assert(views.trackcolor.text == "Lead" and views.ins.items[1] == "Synth")
assert(views.instrument_editor.active)
assert(not views.note_vel.active and not views.note_pan.active and not views.note_dly.active)
assert(not undo.active and not views.arp_mode.active and not views.arp_notelen.active)
lengthMenu = nil
assert(lengthMenus.note_len(rightRelease) == rightRelease and lengthMenus.arp_notelen(rightRelease) == rightRelease)
assert(lengthMenu == nil)
assert(not views.tool_panel_paste_current.active)
undo.notifier()
assert(undoCalls == 2)
assert(not views.notecolumn_vel.active and not views.notecolumn_pan.active and not views.notecolumn_delay.active)
views.notecolumn_pan.notifier()
assert(not phraseB.panning_column_visible)
phraseB.playback_mode = renoise.InstrumentPhrase.PLAY_PATTERN
phraseB.playback_mode_observable:notify()
assert(modules.host.canEditNotes() and modules.host.noteTarget().sequence == phraseB)
-- Position changes should not retarget the editor or rely on phrase content equality.
firstInstrument.phrases[1], firstInstrument.phrases[2] = phraseB, phraseA
firstInstrument.phrases_observable:notify({type = "swap", index1 = 1, index2 = 2})
assert(modules.host.noteTarget().sequence == phraseB)
table.insert(firstInstrument.phrases, 1, phraseA)
firstInstrument.phrases_observable:notify({type = "insert", index = 1})
table.remove(firstInstrument.phrases, 1)
firstInstrument.phrases_observable:notify({type = "remove", index = 1})
assert(modules.host.canEditNotes())
table.remove(firstInstrument.phrases, 1)
firstInstrument.phrases_observable:notify({type = "remove", index = 1})
assert(dialog.windowObj.visible and modules.host.isPhraseMode() and not modules.host.canEditNotes())
assert(modules.host.noteTarget() == nil and phraseBLines.count == 0)
refreshNoteControls()
assert(views.trackcolor.text == "Lead" and views.ins.items[1] == "Synth" and not views.ins.active)
assert(not views.instrument_editor.active)
buildInfo = "Beta · Build date: 2026-12-02 12:00 UTC, Commit: a123456"
modules.session.main_function()
assert(dialogs == 3 and not modules.host.isPhraseMode())
assert(title == "Simple Pianoroll vtest - Beta (a123456)")
assert(modules.host.noteTarget().sequence == song.selected_pattern_track)

-- Reopening with cached views fits the new pattern before laying out the timeline.
switchTrack(trackA)
dialog.setNoteControlsEnabled(true)
views.ins.items = {"Synth [00]"}
song.selected_instrument_index = 2
views.ins.notifier(1)
assert(modules.controls.currentInstrument == 0 and song.selected_instrument_index == 1)
song.transport.lpb = 4
song.transport.lpb_observable:notify()
assert(states.refreshControls)
assert(lengthMenus.note_len(rightRelease) == nil)
assert(#lengthMenu == 5 and lengthMenu[1].name == "Bar" and lengthMenu[5].name == "1/16")
for _, field in ipairs({views.note_len, views.arp_notelen}) do
    assert(field.tostring(1) == "1/16" and field.tostring(2) == "1/8" and field.tostring(3) == "1/8D")
    assert(field.tostring(5) == "5/16" and field.tonumber("1/8.") == 3)
    assert(field.tonumber("1/8D") == 3 and field.tonumber("1/8d") == 3)
    assert(field.tonumber("3/16") == 3 and field.tonumber("1/16T") == nil)
    assert(field.tostring(16) == "Bar")
end
views.pianoKeys = {}
views.gridresolution, views.gridresolutiontooltip = {}, {}
views.canvas.height, views.canvas.update = 780, function() end
modules.pattern.readPatternNotes = function() return {}, 0, {}, nil end
modules.selection.syncPatternNotes = function() end
preferences.setLastEditedTrackAsGhost = {value = false}
modules.grid.fillPianoRoll = function() fillPianoRoll(true) end
modules.timeline.fillTimeline = function() assert(preferences.gridXZoom.value == 1) end
preferences.gridXZoom.value = 4
song.selected_pattern.number_of_lines = 64
modules.geometry.stepOffset = 80
dialog.windowObj:close()
buildInfo = "Dev · Installed: 2026-12-02 12:00:00 UTC"
modules.session.main_function()
assert(dialogs == 4 and preferences.gridXZoom.value == 1)
assert(title == "Simple Pianoroll vtest")
assert(modules.geometry.stepOffset == 0 and dialog.stepSlider.value == 0)

local previousPattern = song.selected_pattern
local currentLines = observable()
song.selected_pattern = {
    number_of_lines = 64, number_of_lines_observable = observable(),
    add_line_notifier = function(_, callback) currentLines:add_notifier(callback) end,
    remove_line_notifier = function(_, callback) currentLines:remove_notifier(callback) end,
}
local offA, offB = {note_value = 121}, {note_value = 121}
song.selected_pattern_track = {lines = {
    [65] = {note_column = function() return offA end},
    [67] = {note_column = function() return offB end},
}}
song.selected_pattern_observable:notify()
assert(lines.count == 0 and previousPattern.number_of_lines_observable.count == 0)
assert(currentLines.count == 1 and song.selected_pattern.number_of_lines_observable.count == 1)
modules.grid.noteData = {{line = 63, len = 2, column = 1, noteoff = false}}
previousPattern.number_of_lines = 128
previousPattern.number_of_lines_observable:notify()
assert(offA.note_value == 121)
song.selected_pattern.number_of_lines = 66
song.selected_pattern.number_of_lines_observable:notify()
assert(offA.note_value == 121, "Old grid data must not be used before rendering the new pattern")

modules.grid.noteData = {{line = 65, len = 2, column = 1, noteoff = false}}
modules.session.markPatternNotesCurrent()
song.selected_pattern.number_of_lines = 68
song.selected_pattern.number_of_lines_observable:notify()
assert(offB.note_value == 120)
offB.note_value = 121
modules.session.markPatternNotesCurrent()
song.selected_pattern.number_of_lines = 67
song.selected_pattern.number_of_lines_observable:notify()
assert(offB.note_value == 121)

-- A native undo/redo updates both the real grid and its selection through the line notifier.
require("pianoroll.pattern")(modules)
require("pianoroll.selection")(modules)
trackA.visible_note_columns = 2
trackA.column_is_muted = function() return false end
song.selected_track, song.selected_track_index = trackA, 1
preferences.mirroringGhostTrack = {value = false}
checkToolPanelColor()
modules.geometry.noteOffset = 0
dialog.vb, dialog.vbw = vb, views
views.pianorollColumns.add_child = function(_, button) button.visible = true end
modules.colors.setNoteColor = function(note, _, selected) note.highlighted = selected end
local function testColumn(pitch)
    return {note_value = pitch, note_string = "C-0", instrument_value = pitch == 0 and 0 or 255,
        volume_string = "..", panning_string = "..", delay_string = ".."}
end
local patternLines = {}
for line = 1, song.selected_pattern.number_of_lines do
    local columns = {testColumn(121), testColumn(121)}
    patternLines[line] = {note_column = function(_, column) return columns[column] end}
end
song.selected_pattern_track.lines = patternLines
local function placeNote(column)
    for candidate = 1, 2 do
        patternLines[2]:note_column(candidate).note_value = candidate == column and 0 or 121
        patternLines[3]:note_column(candidate).note_value = candidate == column and 120 or 121
    end
end
placeNote(1)
modules.grid.fillPianoRoll()
local row = assert(modules.geometry.noteValue2GridRowOffset(0))
local selectedNote = assert(modules.grid.findNoteAt(2, row, 1))
modules.selection.noteSelection = {selectedNote}
modules.mouse.xypadpos.selection_key = 1
for _, column in ipairs({2, 1, 2}) do -- Native move, Undo, then Redo.
    states.refreshPianoRollNeeded = false
    placeNote(column)
    local previousRevision = modules.session.noteContentRevision
    currentLines:notify({pattern = song.selected_pattern_index, track = 1, line = 2})
    assert(states.refreshPianoRollNeeded and modules.session.noteContentRevision > previousRevision)
    modules.grid.fillPianoRoll()
    local note = assert(modules.grid.findNoteAt(2, row, column))
    assert(not modules.grid.findNoteAt(2, row, 3 - column))
    assert(modules.selection.noteSelection[1] == note and modules.mouse.xypadpos.selection_key == 1)
    local button = modules.grid.getNoteButtons(note.idx)
    assert(note.highlighted and modules.grid.findNoteByButtonId(button.id) == note)
end

-- A real held scrub voice is released once when the session is interrupted.
preferences.songSequenceView = {value = true}
song.selected_pattern.track = function() return song.selected_pattern_track end
song.selected_pattern_track.alias_pattern_index = 0
song.selected_pattern_track.alias_pattern_index_observable = observable()
song.selected_sequence_index = 1
song.patterns = {song.selected_pattern}
song.patterns_observable = observable()
song.sequencer = {pattern_sequence = {1}, pattern_sequence_observable = observable()}
views.pianorollColumns.width = 1024
views.pianorollColumns.height = 630
views.canvas_selection.update = function() end
local audio = {}
function song:trigger_instrument_note_on(instrument, trackIndex, pitch)
    assert(instrument == 1 and trackIndex == 1 and pitch == 0)
    audio[#audio + 1] = "on"
end
function song:trigger_instrument_note_off(instrument, trackIndex, pitch)
    assert(instrument == 1 and trackIndex == 1 and pitch == 0)
    audio[#audio + 1] = "off"
end
modules.input.setNoteEditMode("preview")
local function startScrub()
    modules.geometry.songView.sync()
    modules.geometry.songView.setStart(0)
    modules.mouse.handleMouse({type = "down", button = "left", position = {x = 20, y = 5}})
    assert(audio[#audio] == "on" and modules.mouse.songScrubActive() and views.canvas_selection.visible)
end
startScrub()
song.transport.playing = true
song.transport.playing_observable:notify()
song.transport.playing_observable:notify()
assert(table.concat(audio, " ") == "on off" and not views.canvas_selection.visible)
startScrub()
song.transport.playing = false
song.transport.playing_observable:notify()
assert(table.concat(audio, " ") == "on off on off" and not modules.mouse.songScrubActive())
startScrub()
song.selected_track_index = 2
switchTrack(trackB)
assert(table.concat(audio, " ") == "on off on off on off" and not views.canvas_selection.visible)
song.selected_track_index = 1
switchTrack(trackA)
startScrub()
dialog.windowObj:close()
tool.app_idle_observable:notify()
tool.app_idle_observable:notify()
assert(table.concat(audio, " ") == "on off on off on off on off")
assert(not views.canvas_selection.visible and not modules.mouse.songScrubActive())
preferences.songSequenceView.value = false

-- A loading dialog can leave time for UI events after the old native objects are released.
song.selected_phrase, song.selected_phrase_index = phraseA, 1
modules.grid.fillPianoRoll = function() end
modules.controls.refreshNoteControls = function() end
modules.session.openPhrase()
local previousWindow = dialog.windowObj
local previousContext = assert(modules.host.phraseContext)
assert(previousWindow.visible and modules.host.noteTarget().sequence == phraseA and phraseALines.count == 1)
local phrasePreview = {}
function song:trigger_instrument_note_on(_, _, pitch)
    assert(pitch == phraseA.base_note)
    phrasePreview[#phrasePreview + 1] = "on"
end
function song:trigger_instrument_note_off(_, _, pitch)
    assert(pitch == phraseA.base_note)
    phrasePreview[#phrasePreview + 1] = "off"
end
modules.preview.playPhrase()
assert(table.concat(phrasePreview, " ") == "on")

local previousSongTransport, previousPatternLength = song.transport, song.selected_pattern.number_of_lines_observable
local mouseEvent = {type = "move", position = {x = 20, y = 5}, button_flags = {}}
function previousWindow:close()
    assert(not modules.host.canEditNotes(song))
    assert(modules.mouse.handleMouse(mouseEvent) == mouseEvent)
    self.visible = false
end
previousSongTransport.follow_player = true
modules.session.pauseFollowPlayerWhileEditing(true)
modules.mouse.xypadpos.gestureActive = true
tool.app_release_document_observable:notify()
assert(not previousWindow.visible and not previousContext.valid and not modules.mouse.noteGestureActive())
assert(not modules.host.song and not modules.host.phraseContext)
assert(currentLines.count == 0 and previousPatternLength.count == 0 and phraseALines.count == 0)
assert(table.concat(phrasePreview, " ") == "on off")
assert(previousSongTransport.follow_player)
assert(modules.session.wasFollowPlayer == nil)

local function invalidateNativeObject(object)
    for key in pairs(object) do object[key] = nil end
    setmetatable(object, {__index = function() error("Released Renoise object is no longer available") end})
end
invalidateNativeObject(phraseA)
invalidateNativeObject(song)
assert(not modules.host.canEditNotes(song) and not modules.host.noteTarget(song))
assert(modules.mouse.handleMouse(mouseEvent) == mouseEvent)
local loadingKey = {name = "delete", modifiers = "", state = "pressed"}
assert(keyHandler(previousWindow, loadingKey) == loadingKey)
tool.app_idle_observable:notify()
local dialogsBeforeLoad = dialogs
modules.session.main_function()
modules.session.openPhrase()
assert(dialogs == dialogsBeforeLoad)

local nextPhrase, nextPhraseLines = phrase("New phrase", 4, 16)
local nextInstrument = instrument()
nextInstrument.name, nextInstrument.phrases = "New instrument", {nextPhrase}
nextInstrument.phrases_observable, nextInstrument.samples_observable = observable(), observable()
local nextPatternLines = observable()
local nextSong = {
    selected_track = track(), selected_track_index = 1, selected_pattern_index = 1,
    selected_pattern = {
        number_of_lines = 32, number_of_lines_observable = observable(),
        add_line_notifier = function(_, callback) nextPatternLines:add_notifier(callback) end,
        remove_line_notifier = function(_, callback) nextPatternLines:remove_notifier(callback) end,
    },
    selected_pattern_track = {lines = {}},
    selected_instrument = nextInstrument, selected_instrument_index = 1, instruments = {nextInstrument},
    selected_phrase = nextPhrase, selected_phrase_index = 1,
    transport = {lpb = 4, tpl = 12, follow_player = false, lpb_observable = observable(), playing_observable = observable()},
}
for _, property in ipairs({
    "instruments", "selected_pattern_track", "selected_pattern", "selected_pattern_index", "selected_track",
}) do nextSong[property .. "_observable"] = observable() end
renoise.song = function() return nextSong end
tool.app_new_document_observable:notify()
assert(rawequal(modules.host.song, nextSong) and modules.host.canEditNotes() and not nextSong.transport.follow_player)
assert(nextPatternLines.count == 1 and not dialog.windowObj.visible)
appWindow.active_middle_frame = renoise.ApplicationWindow.MIDDLE_FRAME_MIXER
openFromGlobalShortcut()
assert(dialog.windowObj.visible and modules.host.noteTarget().sequence == nextSong.selected_pattern_track)
assert(appWindow.active_middle_frame == renoise.ApplicationWindow.MIDDLE_FRAME_PATTERN_EDITOR)
openFromGlobalShortcut()
assert(not dialog.windowObj.visible)
appWindow.active_middle_frame = renoise.ApplicationWindow.MIDDLE_FRAME_INSTRUMENT_PHRASE_EDITOR
openFromGlobalShortcut()
assert(dialog.windowObj.visible and modules.host.noteTarget().sequence == nextPhrase and nextPhraseLines.count == 1)

-- A late mouse move in Pattern mode must also skip the released Song handle.
modules.session.main_function()
assert(dialog.windowObj.visible and not modules.host.isPhraseMode() and modules.host.canEditNotes())
local patternWindow = dialog.windowObj
tool.app_release_document_observable:notify()
invalidateNativeObject(nextSong)
assert(not patternWindow.visible and not modules.host.song and nextPatternLines.count == 0)
assert(not modules.host.canEditNotes(nextSong) and modules.mouse.handleMouse(mouseEvent) == mouseEvent)
tool.app_idle_observable:notify()

do
    local function ghostPattern(alias)
        local column = {alias_pattern_index = alias, alias_pattern_index_observable = observable(), is_empty = false}
        local changed = observable()
        return {
            number_of_lines = 64,
            number_of_lines_observable = observable(),
            track = function(_, index) assert(index == 2) return column end,
            add_line_notifier = function(_, callback) changed:add_notifier(callback) end,
            remove_line_notifier = function(_, callback) changed:remove_notifier(callback) end,
        }, column, changed
    end
    local selected, selectedColumn = ghostPattern(2)
    local noteValues = {[1] = 8, [4] = 120, [8] = 18, [16] = 42}
    selectedColumn.lines = {}
    for line = 1, 64 do
        local lineNumber = line
        selectedColumn.lines[line] = {note_column = function() return {note_value = noteValues[lineNumber] or 121} end}
    end
    local source, _, sourceLines = ghostPattern(0)
    local ghostTrack = track()
    ghostTrack.visible_note_columns = 1
    ghostTrack.column_is_muted = function() return false end
    ghostTrack.visible_note_columns_observable = observable()
    local ghostSong = {
        selected_pattern_index = 1, selected_track_index = 1, selected_pattern = selected,
        patterns = {selected, source}, tracks = {[2] = ghostTrack},
        patterns_observable = observable(), tracks_observable = observable(),
    }
    local redraws = 0
    local function canvas()
        return {visible = false, update = function() redraws = redraws + 1 end}
    end
    local ghostModules = {
        host = {song = ghostSong}, dialog = {vbw = {canvas_ghosttrack = canvas()}},
        geometry = {noteOffset = 0, gridWidth = 12, gridHeight = 12, gridStepSizeW = 10, gridStepSizeH = 10},
        settings = {preferences = {gridXZoom = {value = 1}, mirroringGhostTrack = {value = false}}},
        session = {refreshStates = {}},
    }
    require("pianoroll.geometry")(ghostModules)
    local layer = require("pianoroll.ui.ghost_layer")(ghostModules)
    local function refreshGhost()
        layer.refresh(2, ghostTrack)
    end
    local function drawnSegments()
        local starts = {}
        layer.render({
            size = {width = 120},
            begin_path = function() end,
            move_to = function(_, x, y)
                starts[#starts + 1] = {x = x + ghostModules.dialog.vbw.canvas_ghosttrack.origin.x, y = y}
            end,
            line_to = function() end,
            fill = function() end,
        })
        return starts
    end
    refreshGhost()
    refreshGhost() -- The normal grid refresh calls this again when an active note changes.
    assert(redraws == 1 and sourceLines.count == 1)
    sourceLines:notify({track = 1})
    refreshGhost()
    assert(redraws == 1)
    sourceLines:notify({track = 2})
    refreshGhost()
    ghostTrack:column_is_muted_observable(1):notify()
    refreshGhost()
    ghostTrack.visible_note_columns_observable:notify()
    refreshGhost()
    assert(redraws == 4)

    ghostModules.geometry.noteOffset = 1
    refreshGhost()
    local ghostCanvas = ghostModules.dialog.vbw.canvas_ghosttrack
    assert(redraws == 4 and ghostCanvas.height == 350 and ghostCanvas.origin.y == -300)
    local segments = drawnSegments()
    assert(#segments == 3 and segments[1].y == 340 and segments[2].x == 70 and segments[3].y == 0)
    ghostModules.geometry.noteOffset = 50
    refreshGhost()
    assert(redraws == 4 and not ghostCanvas.visible)
    ghostModules.geometry.noteOffset = 7
    refreshGhost()
    assert(redraws == 4 and ghostCanvas.origin.y == -240 and ghostCanvas.visible)
    ghostModules.geometry.noteOffset = 6
    refreshGhost()
    assert(redraws == 4 and ghostCanvas.origin.y == -250)

    ghostModules.geometry.stepOffset = 12
    refreshGhost()
    ghostModules.settings.preferences.gridXZoom.value = 2
    refreshGhost()
    ghostModules.settings.preferences.mirroringGhostTrack.value = true
    refreshGhost()
    ghostModules.session.refreshStates.updateGhostTrackCanvas = true -- Fold mapping at the same offset.
    refreshGhost()
    ghostModules.dialog.vbw.canvas_ghosttrack = canvas()
    refreshGhost()
    assert(redraws == 9 and ghostModules.dialog.vbw.canvas_ghosttrack.visible)

    local ghostGeometry = ghostModules.geometry
    assert(ghostGeometry.setFoldClasses({[0] = true, [4] = true}, {[42] = true}))
    ghostModules.session.refreshStates.updateGhostTrackCanvas = true
    ghostGeometry.noteOffset = 2
    refreshGhost()
    ghostCanvas = ghostModules.dialog.vbw.canvas_ghosttrack
    assert(redraws == 10 and ghostCanvas.height == 10 and ghostCanvas.origin.y == 50)
    segments = drawnSegments()
    assert(#segments == 2 and segments[1].x == -25 and segments[2].x == 15)
    assert(segments[1].y == 0 and segments[2].y == 0)
    ghostGeometry.noteOffset = 3
    refreshGhost()
    assert(redraws == 10 and ghostCanvas.origin.y == 60)

    -- Fractional horizontal movement also shifts the cached ghost geometry.
    ghostGeometry.continuousHorizontalZoom = true
    ghostGeometry.setHorizontalStart(12.5, 64)
    refreshGhost()
    local shiftedSegments = drawnSegments()
    assert(redraws == 10 and #shiftedSegments == #segments)
    assert(shiftedSegments[1].x == segments[1].x - 3)
    ghostGeometry.resetHorizontalViewport()
    refreshGhost()

    selectedColumn.is_empty = true
    sourceLines:notify({track = 2})
    refreshGhost()
    assert(redraws == 10 and not ghostModules.dialog.vbw.canvas_ghosttrack.visible)
    selectedColumn.alias_pattern_index = 0
    selectedColumn.alias_pattern_index_observable:notify()
    refreshGhost()
    assert(sourceLines.count == 0)
    layer.reset()
    assert(ghostTrack.visible_note_columns_observable.count == 0)

    -- Deleting the selected ghost track must clear its canvas and subscriptions.
    ghostModules.grid, ghostModules.controls = {}, {showStatus = function() end}
    ghostModules.dialog.vbw.ghosttracks = {value = 2}
    require("pianoroll.ui.grid")(ghostModules)
    local ghostGrid = ghostModules.grid
    selectedColumn.is_empty, selectedColumn.alias_pattern_index = false, 2
    ghostGrid.currentGhostTrack = 2
    ghostGrid.refreshGhostLayer()
    assert(ghostCanvas.visible and sourceLines.count == 1)

    ghostSong.tracks[2] = nil
    ghostSong.tracks_observable:notify({type = "remove", index = 2})
    ghostGrid.refreshGhostLayer()
    assert(not ghostCanvas.visible and ghostModules.dialog.vbw.ghosttracks.value == 1)
    assert(sourceLines.count == 0 and ghostTrack.visible_note_columns_observable.count == 0)
    assert(ghostSong.tracks_observable.count == 0)

    local replacement = track()
    replacement.visible_note_columns = 1
    replacement.column_is_muted = function() return false end
    replacement.visible_note_columns_observable = observable()
    ghostSong.tracks[2] = replacement
    ghostGrid.currentGhostTrack = 2
    ghostGrid.refreshGhostLayer()
    assert(ghostCanvas.visible and replacement.visible_note_columns_observable.count == 1)

    ghostGrid.resetGhostLayer()
end

renoise = savedRenoise
