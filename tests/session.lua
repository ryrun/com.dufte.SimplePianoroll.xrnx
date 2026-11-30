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
    transport = {lpb_observable = observable(), playing_observable = observable()},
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
    session = {}, host = {tool = tool}, dialog = dialog, editor = {}, controls = {},
    grid = {}, preview = {}, timeline = {}, selection = {resetPatternSnapshot = function() end}, geometry = {},
    settings = {
        preferences = {gridXZoom = {value = 1}, gridWidth = {value = 64}},
        defaultPreferences = {gridXZoomMin = 0.05, gridXZoomMax = 4},
    },
}
local savedRenoise = renoise
renoise = {song = function() return song end, Track = {TRACK_TYPE_SEQUENCER = 1}}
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
renoise = savedRenoise
