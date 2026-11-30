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
        max_note_columns = #columns,
        column_is_muted_observable = function(_, index) return columns[index] end,
    }
    for _, property in ipairs(trackProperties) do
        value[property .. "_observable"] = observable()
    end
    return value
end

local function instrument()
    return {name_observable = observable(), plugin_properties = {plugin_device_observable = observable()}}
end

local trackA, trackB = track(), track()
local firstInstrument = instrument()
local lines = observable()
local song = {
    selected_track = trackA,
    selected_pattern_index = 1,
    selected_track_index = 1,
    selected_pattern = {
        number_of_lines = 64,
        number_of_lines_observable = observable(),
        add_line_notifier = function(_, callback) lines:add_notifier(callback) end,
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
    selected_track_observable = observable(),
}
local tool = {app_new_document_observable = observable(), app_idle_observable = observable()}
local dialog = {restoreFocus = function() end}
-- Skip drawing while still exercising the normal session entry point.
dialog.windowObj = {visible = true, close = function() end}
local modules = {
    session = {}, host = {}, dialog = dialog, editor = {}, controls = {},
    grid = {cancelDragMeasurement = function() end}, preview = {}, timeline = {}, selection = {resetPatternSnapshot = function() end}, geometry = {},
    actions = {}, input = {}, mouse = {}, histogram = {}, toolbar = {}, toolPanel = {},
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
}
require("pianoroll.host")(modules)
require("pianoroll.ui.dialog")(modules)
dialog.restoreFocus = function() end
require("pianoroll.geometry")(modules)
require("pianoroll.session")(modules)
modules.session.main_function()
modules.session.main_function()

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


-- Exercise the locked window through the same track observer and idle callback.
modules.music, modules.scale = {}, {}
require("pianoroll.music")(modules)
require("pianoroll.scale")(modules)
modules.geometry.noteOffset = 0
modules.geometry.gridHeight = 2
modules.geometry.pianoKeyWidth = 64
local preferences = modules.settings.preferences
preferences.scaleHighlightingType = {value = 1}
preferences.keyboardStyle = {value = 1}
preferences.keyLabels = {value = 4}
modules.colors.defaultColor = {}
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
    locked_track_label = {update = function() end}, canvas_selection = {visible = true}, canvas_ghosttrack = {visible = true},
    pianorollColumns = {remove_child = function() end}, se = {}, sp = {}, trackcolor = {}, chorddetection = {},
    currentscale = {text = ""}, k1 = {active = false}, k2 = {active = false},
}
local anonymousControls = {}
local vb = setmetatable({}, {__index = function(_, kind)
    return function(_, properties)
        if properties.active == nil then properties.active = true end
        if properties.id then views[properties.id] = properties end
        if kind == "button" and not properties.id and properties.tooltip then
            anonymousControls[properties.tooltip] = properties
        end
        return properties
    end
end})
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
dialog.noteSlider = {max = 120, pagestep = 42}
dialog.setScrollbarValue = function() end
modules.settings.preferences.forceSelectMode = {value = false}
modules.session.refreshStates.rebuildWindowDialog = false
modules.host.manifest.property = function() return {value = "test"} end
local keyHandler
modules.host.app.show_custom_dialog = function(_, _, _, handler)
    keyHandler = handler
    return {visible = true}
end
modules.session.main_function()
assert(dialog.windowObj.visible and modules.grid.lockedTrackText == "MASTER TRACK")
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
renoise = savedRenoise
