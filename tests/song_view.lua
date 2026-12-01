local function observable()
    local callbacks = {}
    return {
        add_notifier = function(_, callback) callbacks[callback] = true end,
        remove_notifier = function(_, callback) callbacks[callback] = nil end,
        notify = function(_, ...)
            for callback in pairs(callbacks) do callback(...) end
        end,
        count = function()
            local total = 0
            for _ in pairs(callbacks) do total = total + 1 end
            return total
        end,
    }
end

local function pattern(length)
    local patternTrack = {alias_pattern_index = 0, alias_pattern_index_observable = observable()}
    local lines = observable()
    return {number_of_lines = length, number_of_lines_observable = observable(), linesChanged = lines,
        track = function(_, index) assert(index == 1) return patternTrack end,
        add_line_notifier = function(_, callback) lines:add_notifier(callback) end,
        remove_line_notifier = function(_, callback) lines:remove_notifier(callback) end}
end

local first, second, last = pattern(16), pattern(8), pattern(64)
local song = {
    selected_sequence_index = 1, selected_track_index = 1, patterns = {first, second, last},
    selected_track = {visible_note_columns = 1, column_is_muted = function() return false end},
    patterns_observable = observable(),
    sequencer = {pattern_sequence = {1, 2, 1, 3}, pattern_sequence_observable = observable()},
    transport = {playing = false, follow_player = true, playback_pos = {sequence = 1, line = 1}},
}
local reads = {}
local editLine
local selectedBeforePause
local modules = {
    host = {song = song, canEditNotes = function() return true end, isPhraseMode = function() return false end},
    geometry = {gridWidth = 16, gridStepSizeW = 10},
    input = {modifier = {}}, mouse = {}, timeline = {}, grid = {noteOnStep = {}},
    session = {refreshStates = {}, pauseFollowPlayerWhileEditing = function(force)
        assert(force)
        if song.transport.follow_player then
            selectedBeforePause = song.selected_sequence_index
            song.transport.follow_player = false
        end
    end},
    editor = {jumpToNoteInPattern = function(line) editLine = line end,
        setUndoDescription = function(description) assert(description == "Append pattern") end},
    settings = {defaultPreferences = {gridXZoomMax = 4, gridXZoomMin = 0.05},
        preferences = {songSequenceView = {value = true}, gridXZoom = {value = 1},
        followPlayCursor = {value = true}, scrollWheelSpeed = {value = 2}}},
    dialog = {vbw = {pianorollColumns = {width = 160, height = 120}, sp = {origin = {x = 0, y = 0}},
        timelinemousecontrol = {width = 160},
        song_append_marker = {width = 44, height = 44, update = function() end}}},
    pattern = {readPatternNotes = function(_, offset, _, _, target, range)
        assert(offset == 0 and range.first <= range.last)
        reads[#reads + 1] = {target = target, first = range.first, last = range.last}
        return {{note = 48, line = range.first, len = 1}}
    end},
}
require("pianoroll.geometry")(modules)
require("pianoroll.mouse")(modules)
require("pianoroll.ui.timeline")(modules)
require("pianoroll.ui.dialog")(modules)
local geometry, view = modules.geometry, modules.geometry.songView
modules.dialog.stepSlider = {value = 0}
modules.dialog.setScrollbarValue = function(value, slider)
    view.setStart(value)
    slider.value = view.start
end
modules.dialog.syncStepScrollbar = function(count, page, value)
    assert(count == view.scrollbarLength() and page == view.visibleLines())
    assert(value == view.start)
    modules.dialog.stepSlider.value = value
end
view.sync()
assert(view.total == 104 and first.number_of_lines_observable:count() == 1)
assert(view.slotAt(15).index == 1 and view.slotAt(16).index == 2 and view.slotAt(24).index == 3)
assert(view.slotAt(103).index == 4 and view.slotAt(104) == nil)

view.setStart(8)
assert(song.selected_sequence_index == 1 and geometry.stepOffset == 8)
view.refreshPreviews()
view.refreshPreviews()
assert(#reads == 1 and reads[1].target.sequence == second:track(1) and reads[1].last == 8)
second.linesChanged:notify({track = 2})
view.refreshPreviews()
assert(#reads == 1)
second.linesChanged:notify({track = 1})
view.refreshPreviews()
assert(#reads == 2)

local function click(kind, x, button)
    modules.mouse.handleMouse({type = kind, position = {x = x, y = 5}, button = button or "left",
        button_flags = {left = kind ~= "up"}})
end
click("down", 80, "right")
click("up", 80, "right")
assert(song.selected_sequence_index == 1)
click("down", 80)
click("drag", 70)
click("up", 80)
assert(song.selected_sequence_index == 2 and view.start == 8 and geometry.stepOffset == -8)
assert(editLine == 1 and view.hasVisibleNeighbors())
assert(view.positionAtX(80, 160) + 1 - view.activeSlot().start == 1)
assert(view.dragScrollStart(160, 160) == nil and view.dragScrollStart(-1, 160) == nil)

modules.settings.preferences.gridXZoom.value = 2
view.sync()
assert(#view.visibleSlots() == 3 and view.start == 8)
view.refreshPreviews()
assert(first.linesChanged:count() == 1)
assert(view.previewNotes(view.slots[1]) == view.previewNotes(view.slots[3]))
assert(view.activateAt(24) and song.selected_sequence_index == 3 and view.start == 8)
assert(view.activeSlot().patternIndex == 1 and geometry.stepOffset == -16)

song.selected_sequence_index = 4
view.setStart(0)
view.sync()
assert(view.start == 40 and geometry.stepOffset == 0)
assert(not view.hasVisibleNeighbors())
assert(view.dragScrollStart(160, 160) == 41)
view.setStart(999)
assert(view.start == 85 and view.scrollbarLength() == 117)
local appendStart, appendEnd = view.appendBounds(160)
assert(appendEnd - appendStart == 64)
view.setStart(72)
assert(view.start == 72 and view.dragScrollStart(160, 160) == nil)
assert(view.dragScrollStart(-1, 160) == 71)
first.number_of_lines = 20
first.number_of_lines_observable:notify()
view.sync()
assert(view.total == 112 and view.start == 80)

song.transport.playing = true
song.transport.playback_pos = {sequence = 1, line = 2}
modules.timeline.refreshPlaybackPosIndicator()
assert(view.start == 1 and song.selected_sequence_index == 4)
assert(modules.dialog.vbw.sp.origin.x == 2)
song.transport.playback_pos = {sequence = 4, line = 64}
modules.timeline.refreshPlaybackPosIndicator()
assert(view.start == 80 and song.selected_sequence_index == 4)

view.setStart(24)
local playbackPos = song.transport.playback_pos
modules.mouse.handleTimelineMouse({type = "down", button = "left", position = {x = 30}})
assert(selectedBeforePause == 4 and song.selected_sequence_index == 3 and not song.transport.follow_player)
assert(song.transport.playback_pos == playbackPos and song.transport.playing and editLine == 3)
view.setStart(80)
local marker = modules.dialog.vbw.song_append_marker
modules.dialog.updateSongAppendMarker()
assert(not marker.visible)
view.setStart(81)
modules.dialog.updateSongAppendMarker()
assert(not marker.visible)
click("double", 158)
assert(#song.sequencer.pattern_sequence == 4)
view.setStart(83)
modules.dialog.updateSongAppendMarker()
assert(marker.visible and marker.origin.x == 145 and marker.width == 15 and marker.origin.y == 38)
click("move", 150)
assert(modules.dialog.vbw.pianorollColumns.cursor == "default")
click("down", 150)
click("up", 150)
assert(#song.sequencer.pattern_sequence == 4)

view.setStart(112)
modules.dialog.updateSongAppendMarker()
assert(view.start == 93 and marker.visible and marker.origin.x == 105 and marker.width == 44 and marker.origin.y == 38)
local _, stripEnd = view.appendBounds(160)
assert(stripEnd == 159)
click("double", 94)
click("double", stripEnd)
assert(#song.sequencer.pattern_sequence == 4)
song.transport.follow_player = true
function song.sequencer:insert_new_pattern_at(index)
    assert(index == 5)
    assert(not song.transport.follow_player and song.selected_sequence_index == 3)
    assert(song.transport.playing and song.transport.playback_pos == playbackPos)
    song.patterns[4] = pattern(24)
    self.pattern_sequence[index] = 4
    self.pattern_sequence_observable:notify()
end
click("double", 145)
click("up", 145)
assert(#song.sequencer.pattern_sequence == 5 and song.selected_sequence_index == 5)
assert(view.total == 136 and view.start == 104 and editLine == 1)
assert(view.activeSlot().length == 24)
click("double", 145)
assert(#song.sequencer.pattern_sequence == 5)

for _, zoom in ipairs({0.05, 4}) do
    modules.settings.preferences.gridXZoom.value = zoom
    view.setStart(999)
    local left, right = view.appendBounds(160)
    assert(right - left == 64)
    modules.dialog.updateSongAppendMarker()
    assert(marker.visible and marker.origin.x >= left and marker.origin.x + marker.width <= right)
end

local function fitActivePattern()
    modules.mouse.handleTimelineMouse({type = "double", button = "left", position = {x = 100}})
end
song.selected_sequence_index = 2
view.sync()
fitActivePattern()
assert(view.start == 20 and view.visibleLines() == 16 and geometry.stepOffset == 0)
fitActivePattern()
assert(view.start == 20 and view.visibleLines() == 16)

last.number_of_lines = 96
last.number_of_lines_observable:notify()
song.selected_sequence_index = 4
view.sync()
fitActivePattern()
assert(view.start == 48 and view.visibleLines() == 64)

song.patterns[4].number_of_lines = 8
song.patterns[4].number_of_lines_observable:notify()
song.selected_sequence_index = 5
view.sync()
fitActivePattern()
assert(view.activeSlot().start == 144 and view.start == 143 and view.visibleLines() == 16)

view.reset()
assert(first.number_of_lines_observable:count() == 0 and first.linesChanged:count() == 0)
modules.host.phraseContext = {}
assert(not view.enabled())
