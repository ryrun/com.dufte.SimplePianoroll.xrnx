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
local previewMode = false
local penMode = false
local modules = {
    host = {song = song, canEditNotes = function() return true end, isPhraseMode = function() return false end,
        noteTarget = function()
            local pattern = song.patterns[song.sequencer.pattern_sequence[song.selected_sequence_index]]
            return {numberOfLines = pattern.number_of_lines, lpb = 4, tpl = 12, columns = song.selected_track}
        end},
    geometry = {gridWidth = 16, gridStepSizeW = 10, gridHeight = 12, gridStepSizeH = 10, noteOffset = 48},
    input = {modifier = {}, isBrushPenMode = function() return false end},
    mouse = {}, timeline = {}, grid = {noteOnStep = {}},
    preview = {}, selection = {}, controls = {checkMode = function(mode)
        return (previewMode and mode == "preview") or (penMode and mode == "pen")
    end},
    colors = {setKeyboardKeyColor = function() end, setNoteColor = function() end},
    session = {refreshStates = {}, pauseFollowPlayerWhileEditing = function(force)
        assert(force)
        if song.transport.follow_player then
            selectedBeforePause = song.selected_sequence_index
            song.transport.follow_player = false
        end
    end},
    editor = {jumpToNoteInPattern = function(line) editLine = line end},
    settings = {defaultPreferences = {gridXZoomMax = 4, gridXZoomMin = 0.05, sliderResolution = 1024},
        preferences = {songSequenceView = {value = true}, gridWidth = {value = 16}, gridXZoom = {value = 1},
        followPlayCursor = {value = true}, scrollWheelSpeed = {value = 2}}},
    dialog = {vbw = {pianorollColumns = {width = 160, height = 120}, sp = {origin = {x = 0, y = 0}},
        canvas_selection = {visible = false, update = function() end},
        canvas = {width = 160}, timelinemousecontrol = {width = 160, cursor = "default"}}},
    pattern = {readPatternNotes = function(_, offset, _, _, target, range)
        assert(offset == 0 and range.first <= range.last)
        reads[#reads + 1] = {target = target, first = range.first, last = range.last}
        return {{note = 48, line = range.first, len = 1}}
    end},
}
require("pianoroll.geometry")(modules)
modules.input.updatePointerModifiers = function(flags)
    modules.input.modifier.keyControl = flags.control == true
    modules.input.modifier.keyShift = flags.shift == true
end
require("pianoroll.mouse")(modules)
require("pianoroll.ui.timeline")(modules)
require("pianoroll.ui.dialog")(modules)
local geometry, view = modules.geometry, modules.geometry.songView
local syncNativeStepScrollbar = modules.dialog.syncStepScrollbar
local setNativeScrollbarValue = modules.dialog.setScrollbarValue
modules.dialog.stepSlider = {value = 0}
modules.dialog.setScrollbarValue = function(value, slider)
    view.setStart(value)
    slider.value = view.start
end
modules.dialog.syncStepScrollbar = function(count, page, value)
    if view.enabled() then
        assert(count == view.total and page == geometry.horizontalSpan() and value == view.viewportStart())
    else
        assert(count == modules.host.noteTarget().numberOfLines and value == geometry.stepOffset + geometry.horizontalPhase)
    end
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
    button = button or "left"
    modules.mouse.handleMouse({type = kind, position = {x = x, y = 5}, button = button,
        button_flags = {[button] = kind ~= "up"}})
end
click("down", 80, "right")
click("up", 80, "right")
assert(song.selected_sequence_index == 1)
click("down", 80)
assert(song.selected_sequence_index == 1)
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
penMode = true
local stopped = 0
local function stopEditPreview()
    assert(#modules.selection.noteSelection == 1, "Release the preview before clearing its selection")
    stopped = stopped + 1
end
modules.selection.updateNoteSelection = function(note, clear)
    assert(note == nil and clear == true)
    modules.selection.noteSelection = {}
end
for _, x in ipairs({20, 100}) do
    modules.selection.noteSelection = {{note = 48}}
    modules.mouse.xypadpos.editPreview["voice"] = stopEditPreview
    click("down", x, "right")
    assert(#modules.selection.noteSelection == 0)
    click("drag", 55, "right")
    click("up", 55, "right")
    assert(not modules.mouse.xypadpos.removemode and not modules.mouse.noteGestureActive())
    assert(song.selected_sequence_index == 2 and editLine == 1)
end
assert(stopped == 2)
penMode = false
assert(view.activateAt(24) and song.selected_sequence_index == 3 and view.start == 8)
assert(view.activeSlot().patternIndex == 1 and geometry.stepOffset == -16)

song.selected_sequence_index = 4
view.setStart(0)
view.sync()
assert(view.start == 40 and geometry.stepOffset == 0)
assert(not view.hasVisibleNeighbors())
assert(view.dragScrollStart(160, 160) == 41)
view.setStart(999)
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
modules.mouse.handleTimelineMouse({type = "down", button = "left", position = {x = 30, y = 10}})
assert(song.selected_sequence_index == 4 and song.transport.follow_player)
modules.mouse.handleTimelineMouse({type = "drag", button = "left", position = {x = 31, y = 10}})
modules.mouse.handleTimelineMouse({type = "up", button = "left", position = {x = 31, y = 10}})
assert(selectedBeforePause == 4 and song.selected_sequence_index == 3 and not song.transport.follow_player)
assert(song.transport.playback_pos == playbackPos and song.transport.playing and editLine == 3)
for _, zoom in ipairs({0.05, 2, 4}) do
    modules.settings.preferences.gridXZoom.value = zoom
    view.setStart(999)
    assert(view.start + view.visibleLines() == view.total)
    assert(view.positionAtX(159, 160) == view.total - 1)
    click("double", 159)
    assert(#song.sequencer.pattern_sequence == 4 and song.selected_sequence_index == 3)
    assert(song.transport.playing and song.transport.playback_pos == playbackPos and editLine == 3)
end

song.patterns[4] = pattern(24)
song.sequencer.pattern_sequence[5] = 4
song.sequencer.pattern_sequence_observable:notify()
view.sync()
assert(view.total == 136 and view.slotAt(112).index == 5)
view.setStart(999)
assert(view.start == 72 and view.start + view.visibleLines() == view.total)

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
assert(view.activeSlot().start == 144 and view.start == 136 and view.visibleLines() == 16)

local function timelineEvent(kind, button, x, y)
    modules.mouse.handleTimelineMouse({type = kind, button = button, position = {x = x, y = y}})
end
local ruler = modules.dialog.vbw.timelinemousecontrol
modules.dialog.setNoteControlsEnabled(true)
assert(ruler.cursor == "zoom")
song.selected_sequence_index = 4
view.sync()
modules.settings.preferences.gridXZoom.value = 2
view.setStart(63)
timelineEvent("down", "middle", 80, 10)
timelineEvent("up", "middle", 80, 10)
assert(view.start == 63 and ruler.cursor == "zoom")
timelineEvent("down", "middle", 80, 10)
timelineEvent("drag", "middle", 60, 10)
assert(view.start == 67 and view.visibleLines() == 32 and ruler.cursor == "zoom")
timelineEvent("up", "middle", 200, 10)
assert(not modules.mouse.timelineNavigationActive() and ruler.cursor == "zoom")
modules.mouse.handleTimelineMouse({type = "down", button_flags = {middle = true}, position = {x = 80, y = 10}})
modules.mouse.handleTimelineMouse({type = "move", button_flags = {middle = true}, position = {x = 70, y = 10}})
assert(view.start == 69 and ruler.cursor == "zoom")
modules.mouse.handleTimelineMouse({type = "enter", button_flags = {}, position = {x = 70, y = 10}})
assert(not modules.mouse.timelineNavigationActive() and ruler.cursor == "zoom")
timelineEvent("drag", "middle", 80, 10)
timelineEvent("drag", "middle", 90, 10)
assert(view.start == 67 and ruler.cursor == "zoom")
timelineEvent("up", "middle", 90, 10)
timelineEvent("down", "middle", 80, 10)
timelineEvent("drag", "middle", 80, 130)
assert(view.start == 75 and view.visibleLines() == 16)
timelineEvent("drag", "middle", 96, -110)
assert(math.abs(view.viewportStart() - 44.6) < 1e-9 and view.visibleLines() == 65)
song.transport.follow_player = true
song.transport.playback_pos = {sequence = 1, line = 1}
modules.timeline.refreshPlaybackPosIndicator()
assert(math.abs(view.viewportStart() - 44.6) < 1e-9 and song.transport.follow_player and song.selected_sequence_index == 4)
assert(song.transport.playback_pos.sequence == 1 and song.transport.playback_pos.line == 1)
modules.mouse.cancelTimelineDrag()
assert(ruler.cursor == "zoom")

modules.settings.preferences.gridXZoom.value = 2
view.setStart(24)
local previousEditLine = editLine
timelineEvent("down", "left", 80, 10)
assert(song.selected_sequence_index == 4 and editLine == previousEditLine)
timelineEvent("drag", "left", 60, 10)
assert(view.start == 28 and ruler.cursor == "zoom")
timelineEvent("drag", "left", 80, 130)
assert(view.start == 32 and view.visibleLines() == 16 and modules.mouse.timelineNavigationActive())
modules.timeline.refreshPlaybackPosIndicator()
assert(view.start == 32 and song.transport.follow_player)
timelineEvent("up", "left", 80, 130)
assert(song.selected_sequence_index == 4 and editLine == previousEditLine)
assert(not modules.mouse.timelineNavigationActive() and ruler.cursor == "zoom")

local savedRenoise = renoise
renoise = {SongPos = function(sequence, line) return {sequence = sequence, line = line} end}
song.transport.playing = false
song.transport.edit_pos = {sequence = 4, line = 1}
song.selected_pattern = last
modules.settings.preferences.gridXZoom.value = 1
view.setStart(48)
modules.input.modifier.keyControl = true
timelineEvent("down", "left", 0, 0)
timelineEvent("drag", "left", 40, 0)
timelineEvent("up", "left", 40, 0)
assert(song.transport.loop_range[1].sequence == 4 and song.transport.loop_range[1].line == 1)
assert(song.transport.loop_range[2].line == 5 and not modules.mouse.xypadpos.loopslider)
song.transport.loop_start, song.transport.loop_end = unpack(song.transport.loop_range)
modules.timeline.loopingrange = true
modules.input.modifier.keyControl, modules.input.modifier.keyShift = false, true
timelineEvent("down", "left", 20, 0)
timelineEvent("drag", "left", 60, 0)
timelineEvent("up", "left", 60, 0)
assert(song.transport.loop_range[1].line == 5 and song.transport.loop_range[2].line == 9)
modules.input.modifier.keyShift = false
renoise = savedRenoise

modules.settings.preferences.songSequenceView.value = false
geometry.stepOffset = 12
timelineEvent("down", "middle", 80, 10)
timelineEvent("drag", "middle", 40, 10)
assert(geometry.stepOffset == 16 and modules.settings.preferences.gridXZoom.value == 1)
timelineEvent("drag", "middle", 80, -110)
assert(geometry.stepOffset == 4 and modules.settings.preferences.gridXZoom.value == 2)
timelineEvent("up", "middle", 80, -110)
assert(ruler.cursor == "zoom")
modules.settings.preferences.gridXZoom.value = 1
geometry.stepOffset = 12
timelineEvent("down", "left", 40, 10)
timelineEvent("up", "left", 40, 10)
assert(editLine == 16 and geometry.stepOffset == 12)
timelineEvent("down", "left", 80, 10)
timelineEvent("drag", "left", 40, 10)
assert(geometry.stepOffset == 16 and ruler.cursor == "zoom")
timelineEvent("up", "left", 40, 10)
assert(editLine == 16 and ruler.cursor == "zoom")

-- A small zoom drag keeps a fractional span and the same line under the pointer.
local function closeTo(actual, expected)
    assert(math.abs(actual - expected) < 1e-8, string.format("Expected %.9f, got %.9f", expected, actual))
end
for _, songMode in ipairs({false, true}) do
    modules.settings.preferences.songSequenceView.value = songMode
    for _, button in ipairs({"left", "middle"}) do
        geometry.resetHorizontalViewport()
        modules.settings.preferences.gridXZoom.value = 1
        if songMode then view.setStart(24) else geometry.stepOffset = 24 end
        local anchor = 32
        timelineEvent("down", button, 80, 10)
        timelineEvent("drag", button, 80, 14)
        local function viewportStart()
            return (songMode and view.start or geometry.stepOffset) + geometry.horizontalPhase
        end
        closeTo(geometry.horizontalSpan(), 16 * 2 ^ (-4 / 120))
        closeTo(viewportStart() + geometry.horizontalSpan() / 2, anchor)
        assert(geometry.horizontalPhase > 0 and geometry.stepOffset == math.floor(geometry.stepOffset))

        timelineEvent("drag", button, 81, 14)
        closeTo(viewportStart() + 81 / 160 * geometry.horizontalSpan(), anchor)
        if songMode then
            closeTo(view.positionAtX(81, 160, true), anchor)
            local playbackPosition = anchor + 1
            local slot = assert(view.slotAt(playbackPosition))
            local previousPlaying, previousPlaybackPos = song.transport.playing, song.transport.playback_pos
            song.transport.playing = true
            song.transport.playback_pos = {sequence = slot.index, line = playbackPosition - slot.start + 1}
            modules.timeline.refreshPlaybackPosIndicator(false)
            local expectedStart = math.floor(81 + geometry.pixelsPerLine(160) + 0.5) + 2
            assert(modules.dialog.vbw.sp.visible and modules.dialog.vbw.sp.origin.x == expectedStart)
            song.transport.playing, song.transport.playback_pos = previousPlaying, previousPlaybackPos
        end
        local endOfDrag = viewportStart()
        timelineEvent("up", button, 81, 14)
        closeTo(viewportStart(), endOfDrag)

        timelineEvent("down", button, 80, 10)
        timelineEvent("drag", button, 1000, 10)
        assert(viewportStart() == 0)
        timelineEvent("drag", button, -2000, 10)
        local length = songMode and view.total or modules.host.noteTarget().numberOfLines
        closeTo(viewportStart() + geometry.horizontalSpan(), length)
        timelineEvent("up", button, -2000, 10)

        local slider = modules.dialog.stepSlider
        slider.min, slider.max, slider.pagestep = 0, 1, 1
        local simulatedScrollbar = modules.dialog.setScrollbarValue
        modules.dialog.setScrollbarValue = setNativeScrollbarValue
        syncNativeStepScrollbar(length, geometry.horizontalSpan(), viewportStart())
        modules.dialog.setScrollbarValue = simulatedScrollbar
        assert(slider.value == math.floor(slider.value) and slider.pagestep == math.floor(slider.pagestep))
        assert(slider.value == slider.max - slider.pagestep)
        closeTo(viewportStart() + geometry.horizontalSpan(), length)
    end
end

geometry.resetHorizontalViewport()
modules.settings.preferences.songSequenceView.value = true
modules.settings.preferences.gridXZoom.value = 4
song.sequencer.pattern_sequence = {2}
song.selected_sequence_index = 1
song.sequencer.pattern_sequence_observable:notify()
view.sync()
view.setStart(999)
assert(view.total == 8 and view.start == 0)
click("move", 159)
assert(modules.dialog.vbw.pianorollColumns.cursor == "default")
click("down", 159)
click("up", 159)
click("double", 159)
assert(#song.sequencer.pattern_sequence == 1 and editLine == 16)

view.reset()
assert(first.number_of_lines_observable:count() == 0 and first.linesChanged:count() == 0)

require("pianoroll.pattern")(modules)
require("pianoroll.selection")(modules)
require("pianoroll.preview")(modules)
modules.settings.preferences.notePreview = {value = true}
modules.settings.preferences.noNotePreviewDuringSongPlayback = {value = false}
modules.settings.preferences.phraseNotePreview = {value = true}
local notesByTrack = {
    [second:track(1)] = {
        {note = 48, column = 1, line = 1, len = 1, dly = 128, end_dly = 128, ins = 0},
        {note = 60, column = 1, line = 8, len = 1, ins = 1},
    },
    [first:track(1)] = {
        {note = 60, column = 1, line = 1, len = 2, ins = 255},
        {note = 67, column = 1, line = 4, len = 1, vel = 0xc6, ins = 1},
    },
}
local scrubReads = 0
modules.pattern.readPatternNotes = function(_, _, _, _, target, range)
    assert(range.first == 1 and range.last == target.numberOfLines)
    scrubReads = scrubReads + 1
    local fallback = target.sequence == first:track(1) and 1 or 0
    return notesByTrack[target.sequence], nil, nil, fallback
end
local selectedSequence = 1
song.selected_sequence_index = nil
setmetatable(song, {
    __index = function(_, key)
        if key == "selected_sequence_index" then return selectedSequence end
    end,
    __newindex = function(self, key, value)
        if key == "selected_sequence_index" then
            selectedSequence = value
            modules.mouse.cancelSongScrub()
            modules.mouse.cancelNoteInteraction()
        else
            rawset(self, key, value)
        end
    end,
})
local audio = {}
local function audioEvent(action, instrument, track, pitch)
    assert(track == 1)
    audio[#audio + 1] = action .. instrument .. ":" .. pitch
end
function song:trigger_instrument_note_on(instrument, track, pitch)
    audioEvent("+", instrument, track, pitch)
end
function song:trigger_instrument_note_off(instrument, track, pitch)
    audioEvent("-", instrument, track, pitch)
end
song.instruments = {{}, {}}
song.selected_instrument_index = 1
song.selected_track.delay_column_visible = true
song.selected_track.volume_column_visible = true
song.selected_track.panning_column_visible = true
song.sequencer.pattern_sequence = {2, 1}
geometry.stepOffset = 0
modules.settings.preferences.gridXZoom.value = 1
view.sync()
previewMode = true

local mouse = modules.mouse
local scrubCursor = modules.dialog.vbw.canvas_selection
click("down", 2)
assert(#audio == 0 and mouse.songScrubActive() and scrubCursor.visible)
click("drag", 5)
click("drag", 14)
assert(table.concat(audio, " ") == "+1:48")
click("drag", 15)
assert(table.concat(audio, " ") == "+1:48 -1:48")
click("drag", 72)
click("drag", 81)
assert(song.selected_sequence_index == 2 and view.start == 0 and editLine == 1)
assert(table.concat(audio, " ") == "+1:48 -1:48 +2:60 -2:60 +2:60")
click("drag", 72)
assert(song.selected_sequence_index == 1 and editLine == 8 and scrubReads == 2)
assert(table.concat(audio, " ") == "+1:48 -1:48 +2:60 -2:60 +2:60 -2:60 +2:60")
click("exit", -1)
assert(audio[#audio] == "-2:60" and mouse.songScrubActive() and not scrubCursor.visible)
click("enter", 81)
assert(audio[#audio] == "+2:60" and scrubCursor.visible)
click("drag", 100)
assert(audio[#audio] == "-2:60")
click("drag", 114)
assert(audio[#audio] == "+2:67")
click("drag", 115)
assert(audio[#audio] == "-2:67")
click("drag", 81)
click("up", 165)
assert(audio[#audio] == "-2:60" and not mouse.songScrubActive() and not scrubCursor.visible)
assert(next(modules.timeline.notesPlaying) == nil)

modules.settings.preferences.gridXZoom.value = 4
click("down", 21)
assert(audio[#audio] == "+2:60")
click("drag", 159)
assert(audio[#audio] == "-2:60" and not scrubCursor.visible)
click("drag", 21)
mouse.cancelSongScrub()
assert(audio[#audio] == "-2:60" and not mouse.songScrubActive() and not scrubCursor.visible)
modules.settings.preferences.gridXZoom.value = 1
view.setStart(0)
song.transport.playing = true
local playbackPosBeforeScrub, editLineBeforeScrub = song.transport.playback_pos, editLine
click("down", 81)
assert(audio[#audio] == "+2:60" and mouse.songScrubActive())
click("drag", 72)
assert(audio[#audio] == "-2:60" and mouse.songScrubActive() and not scrubCursor.visible)
click("drag", 81)
assert(audio[#audio] == "+2:60")
click("up", 81)
assert(audio[#audio] == "-2:60" and not mouse.songScrubActive())
assert(song.selected_sequence_index == 2 and editLine == editLineBeforeScrub)
assert(song.transport.playing and song.transport.playback_pos == playbackPosBeforeScrub)

previewMode, penMode = false, true
local function middleClick(kind, x)
    mouse.handleMouse({type = kind, position = {x = x, y = 5},
        button = kind == "up" and "middle" or nil, button_flags = {middle = kind ~= "up"}})
end
middleClick("down", 81)
assert(audio[#audio] == "+2:60" and mouse.songScrubActive())
middleClick("drag", 72)
assert(audio[#audio] == "-2:60" and song.selected_sequence_index == 2)
middleClick("up", 72)
assert(not mouse.songScrubActive() and song.transport.playback_pos == playbackPosBeforeScrub)

song.transport.playing = false
middleClick("down", 72)
assert(song.selected_sequence_index == 1 and audio[#audio] == "+2:60")
assert(mouse.songScrubActive() and modules.dialog.vbw.pianorollColumns.cursor == "play")
middleClick("drag", 81)
assert(song.selected_sequence_index == 2 and audio[#audio - 1] == "-2:60" and audio[#audio] == "+2:60")
middleClick("drag", 160)
assert(audio[#audio] == "-2:60" and mouse.songScrubActive() and not scrubCursor.visible)
middleClick("enter", 81)
assert(audio[#audio] == "+2:60" and scrubCursor.visible)
middleClick("up", 81)
assert(audio[#audio] == "-2:60" and not mouse.songScrubActive() and not scrubCursor.visible)
assert(modules.dialog.vbw.pianorollColumns.cursor == "pencil")

-- Preview follows X in the unused part of a folded viewport, too.
modules.input.updatePointerModifiers = function(flags) modules.input.modifier.keyControl = flags.control == true end
geometry.setFoldPitches({48, 60, 67})
mouse.handleMouse({type = "down", position = {x = 81, y = 110}, button = "middle", button_flags = {middle = true}})
assert(mouse.songScrubActive() and scrubCursor.visible and audio[#audio] == "+2:60")
mouse.handleMouse({type = "up", position = {x = 81, y = 110}, button = "middle", button_flags = {}})
assert(not mouse.songScrubActive() and not scrubCursor.visible and audio[#audio] == "-2:60")
assert(modules.dialog.vbw.pianorollColumns.cursor == "default")
geometry.setFoldPitches(nil)

-- A single instrument voice survives overlapping source notes in one slot.
do
    local original = notesByTrack[first:track(1)]
    notesByTrack[first:track(1)] = {
        {note = 60, column = 1, line = 1, len = 2, ins = 255},
        {note = 60, column = 2, line = 2, len = 2, ins = 1},
        {note = 60, column = 1, line = 4, len = 1, ins = 1},
    }
    view.invalidatePreviews()
    view.setStart(0)
    local before = #audio
    middleClick("down", 81)
    middleClick("drag", 91)
    middleClick("drag", 101)
    middleClick("drag", 101)
    assert(#audio == before + 1 and audio[#audio] == "+2:60")
    middleClick("drag", 111)
    assert(#audio == before + 3 and audio[#audio - 1] == "-2:60" and audio[#audio] == "+2:60")
    middleClick("up", 111)
    assert(#audio == before + 4 and audio[#audio] == "-2:60")
    before = #audio
    middleClick("down", 81)
    middleClick("drag", 101)
    middleClick("up", 101)
    assert(#audio == before + 2 and audio[before + 1] == "+2:60" and audio[#audio] == "-2:60")
    notesByTrack[first:track(1)] = original
    view.invalidatePreviews()
end

-- A line change in the source invalidates the alias used by the canvas and the scrub gesture.
view.reset()
require("pianoroll.pattern")(modules)
local aliasTrack, sourceTrack = first:track(1), last:track(1)
local sourceNote = {note_value = 55, note_string = "G-4", instrument_value = 0,
    volume_string = "..", panning_string = "..", delay_string = ".."}
local empty = {note_value = 121, instrument_value = 255,
    volume_string = "..", panning_string = "..", delay_string = ".."}
sourceTrack.lines = {{note_column = function() return sourceNote end}}
for line = 2, first.number_of_lines do
    sourceTrack.lines[line] = {note_column = function() return empty end}
end
aliasTrack.lines, aliasTrack.alias_pattern_index = sourceTrack.lines, 3
song.selected_sequence_index = 1
geometry.stepOffset = 0
view.sync()
view.refreshPreviews()
local aliasSlot = view.slots[2]
assert(view.previewNotes(aliasSlot)[1].note == 55 and last.linesChanged:count() == 1)

sourceNote.note_value = 56
last.linesChanged:notify({pattern = 3, track = 1, line = 1})
view.refreshPreviews()
assert(view.previewNotes(aliasSlot)[1].note == 56)
middleClick("down", 81)
assert(song.selected_sequence_index == 2 and audio[#audio] == "+1:56")
sourceNote.note_value = 57
last.linesChanged:notify({pattern = 3, track = 1, line = 1})
middleClick("drag", 82)
assert(audio[#audio - 1] == "-1:56" and audio[#audio] == "+1:57")
middleClick("up", 82)
assert(audio[#audio] == "-1:57")

-- The top bar shares grouped geometry between canvas, markers and input.
local timeline = modules.timeline
local views = modules.dialog.vbw
local repaints = 0
views.position_steps = {update = function() repaints = repaints + 1 end}
local stepY, stepHeight = timeline.positionStepGeometry(geometry.gridStepSizeH)
assert(stepY == 2 and stepHeight == 6)
views.se = {origin = {x = 0, y = stepY - 1}, height = stepHeight + 2}
local canvasMetatable = {__eq = function() error("Canvas views do not support equality comparisons") end}
setmetatable(views.se, canvasMetatable)
setmetatable(views.sp, canvasMetatable)
modules.colors.colorStepOff, modules.colors.colorStepOn = {}, {}
modules.colors.shadeColor = function() return {1, 2, 3} end
song.sequencer.pattern_sequence = {2, 1, 3}
second.number_of_lines = 7
song.sequencer.pattern_sequence_observable:notify()
song.selected_sequence_index = 1
modules.settings.preferences.gridXZoom.value = 2
view.sync()
view.setStart(1)
local calculateSkip = geometry.computeAlignedGridSkipX
local layoutComputations = 0
geometry.computeAlignedGridSkipX = function(...)
    layoutComputations = layoutComputations + 1
    return calculateSkip(...)
end
timeline.refreshPositionSteps()
local initialComputations = layoutComputations
local rectangles = {}
timeline.renderPositionSteps({size = {width = 160, height = 10}, fill_rect = function(context, x, y, width, height)
    assert(context.fill_color == modules.colors.colorStepOff and y == stepY and height == 6)
    rectangles[#rectangles + 1] = {x, width}
end})
assert(rectangles[1][1] == 2 and rectangles[1][2] == 1) -- Clipped first group.
assert(rectangles[5][1] == 32 and rectangles[5][2] == 6) -- Restart at the odd pattern boundary.
song.transport.edit_pos = {sequence = 1, line = 2}
timeline.refreshEditPosIndicator()
assert(views.se.origin.x == rectangles[1][1] and views.se.width == rectangles[1][2])

local function barEvent(kind, x, y, button)
    timeline.handlePositionBarMouse({type = kind, position = {x = x, y = y or 5}, button = button or "left"})
end
local played
modules.preview.playPatternFromLine = function(_, line) played = line end
barEvent("down", 33)
barEvent("up", 33, 10)
assert(song.selected_sequence_index == 1 and not played)
barEvent("down", 33, 5, "right")
barEvent("up", 33, 5, "right")
assert(song.selected_sequence_index == 1 and not played)
barEvent("down", 33)
barEvent("up", 33)
assert(song.selected_sequence_index == 2 and editLine == 1 and not played)
barEvent("down", 38)
barEvent("up", 33)
assert(played == 1) -- Both positions are in the same grouped cell.

local selected = {line = 1, len = 2}
modules.grid.noteData = {selected}
local matched, cleared
modules.selection.updateNoteSelection = function(notes, clear) matched, cleared = notes, clear end
modules.input.modifier.keyControl = true
for _, shift in ipairs({false, true}) do
    modules.input.modifier.keyShift = shift
    barEvent("down", 38)
    barEvent("up", 38)
    assert(matched[1] == selected and cleared == not shift)
end
modules.input.modifier.keyControl, modules.input.modifier.keyShift = false, false

song.transport.edit_pos = {sequence = 2, line = 2}
timeline.refreshEditPosIndicator()
assert(views.se.visible and views.se.origin.x == rectangles[5][1] and views.se.width == rectangles[5][2])
local editLines = {}
timeline.renderPositionEdit({size = {width = views.se.width, height = views.se.height},
    fill_rect = function(_, x, y, width, height)
        assert(x == 0 and width == rectangles[5][2] and height == 1)
        editLines[#editLines + 1] = views.se.origin.y + y
    end})
assert(#editLines == 2 and editLines[1] == stepY - 1 and editLines[2] == stepY + stepHeight)
song.transport.edit_pos.line = 3
timeline.refreshEditPosIndicator()
assert(views.se.origin.x == 42)
song.transport.playing = true
song.transport.playback_pos = {sequence = 1, line = 3}
timeline.refreshPlaybackPosIndicator(false)
assert(views.sp.visible and views.sp.origin.x == 7 and not timeline.lastStepOn)
song.transport.playback_pos = {sequence = 2, line = 2}
modules.grid.noteData.playing = selected
modules.grid.noteOnStep[8] = {{index = "playing", data = selected, row = 1, note = 60}}
modules.grid.getNoteButtons = function() end
timeline.refreshPlaybackPosIndicator(false)
assert(views.sp.origin.x == 32 and timeline.lastStepOn == 8 and timeline.notesOnStep[1] == 60)
song.transport.playing = false
timeline.refreshPlaybackPosIndicator(false)
assert(not views.sp.visible and next(timeline.notesOnStep) == nil)
timeline.refreshPositionSteps()
assert(repaints == 1 and layoutComputations == initialComputations)

-- Follow changes the viewport before the edit marker is refreshed in the same idle cycle.
view.setStart(60)
song.transport.playing, song.transport.follow_player = true, true
song.transport.playback_pos = {sequence = 2, line = 3}
timeline.refreshPlaybackPosIndicator()
timeline.refreshEditPosIndicator()
assert(view.start == 9 and views.sp.visible and views.se.visible)
assert(views.sp.origin.x == views.se.origin.x and views.sp.width == views.se.width)
assert(repaints == 2 and layoutComputations == initialComputations + 1)
timeline.refreshPositionSteps()
assert(repaints == 2)
song.transport.playing = false

local getTarget = modules.host.noteTarget
modules.host.noteTarget = function()
    local target = getTarget()
    target.lpb = 3
    return target
end
timeline.refreshPositionSteps()
assert(repaints == 3 and layoutComputations == initialComputations + 2)
modules.host.noteTarget = getTarget
geometry.computeAlignedGridSkipX = calculateSkip

-- The lower ruler allocates only visible labels and sizes them after setting the text.
local tiles = {}
ruler.height = 12
ruler.add_child = function(_, tile) tiles[#tiles + 1] = tile end
modules.dialog.vb = {
    stack = function(_, props)
        assert(props.autosize == false and props.background == nil)
        return props
    end,
    text = function(_, props)
        assert(props.align == "left")
        return setmetatable({}, {
            __index = props,
            __newindex = function(_, key, value)
                props[key] = value
                if key == "text" then props.size = {width = #value * 30} end
            end,
        })
    end,
}
local loopRenders = 0
local backgroundRenders = 0
views.timeline_background = {update = function() backgroundRenders = backgroundRenders + 1 end}
views.blockloop = {origin = {x = 0, y = 10}, height = 2,
    update = function() loopRenders = loopRenders + 1 end}
modules.colors.colorLoopSelection = {}
modules.settings.preferences.timelineEven, modules.settings.preferences.timelineOdd = {value = 2}, {value = 3}
modules.settings.preferences.gridXZoom.value = 0.5
view.setStart(0)
song.transport.loop_range = {{sequence = 1, line = 3}, {sequence = 2, line = 2}}
song.transport.loop_start, song.transport.loop_end = unpack(song.transport.loop_range)
timeline.loopingrange = true
timeline.fillTimeline()
assert(#tiles == 3)
local function checkTile(index, text, x, width, clippedX)
    local tile = tiles[index]
    local viewX = clippedX or x
    local viewWidth = width + x - viewX
    assert(tile.visible and tile[1].text == text and tile.origin.x == viewX)
    assert(tile.origin.y + tile[1].origin.y == 1)
    assert(tile.size.width == viewWidth and tile[1].size.width == math.max(1, viewWidth - 2))
end
checkTile(1, "1.1", 0, 79)
checkTile(2, "1.2", 80, 59)
checkTile(3, "2.1", 140, 20)
assert(tiles[1][1].visible)
local paintedTiles, gradientStops, gradientFills = 0, {}, 0
local paintedTopEdge = false
timeline.renderTimelineBackground({
    size = {width = ruler.width, height = ruler.height},
    set_fill_linear_gradient = function(context, x, y, endX, endY)
        assert(paintedTopEdge)
        assert(x == 0 and y == 1 and endX == 0 and endY == context.size.height)
    end,
    add_fill_color_stop = function(_, offset, color)
        gradientStops[offset] = color[1]
        assert(color[1] == color[2] and color[2] == color[3] and color[4] == 255)
    end,
    fill_rect = function(context, x, y, width, height)
        local color = context.fill_color
        assert(x == 0 and y == 0 and width == context.size.width and height == 1)
        assert(color[1] == 0 and color[2] == 0 and color[3] == 0 and color[4] == 255)
        assert(not paintedTopEdge)
        paintedTopEdge = true
    end,
    begin_path = function() assert(paintedTopEdge and paintedTiles == 0) end,
    rect = function(context, x, y, width, height)
        paintedTiles = paintedTiles + 1
        assert(x == tiles[paintedTiles].origin.x and width == tiles[paintedTiles].size.width)
        assert(y == 1 and height == context.size.height - 1)
    end,
    fill = function()
        assert(paintedTiles == 3)
        gradientFills = gradientFills + 1
    end,
})
assert(gradientStops[0] > gradientStops[1])
assert(gradientFills == 1 and backgroundRenders == 1)
assert(tiles[1][1].style == "strong" and tiles[2][1].style == "disabled")
assert(views.blockloop.visible and views.blockloop.origin.x == 40 and views.blockloop.width == 120)
assert(views.blockloop.height == 2 and views.blockloop.origin.y == ruler.height - 2)
timeline.fillTimeline()
assert(#tiles == 3 and loopRenders == 1 and backgroundRenders == 1)

modules.settings.preferences.gridXZoom.value = 4
timeline.fillTimeline()
checkTile(1, "1.1", 0, 17)
checkTile(2, "2.1", 18, 39)
checkTile(3, "3.1", 58, 9)
checkTile(4, "4.1", 68, 39)
assert(backgroundRenders == 2)
local allocated = #tiles
view.setStart(3)
timeline.fillTimeline()
checkTile(1, "1.1", 0, 9, -7)
checkTile(2, "2.1", 10, 39)
assert(tiles[1][1].visible and tiles[2][1].visible)
assert(views.blockloop.origin.x == 0 and views.blockloop.width == 13)

modules.settings.preferences.gridXZoom.value = 0.5
view.setStart(0)
timeline.fillTimeline()
assert(#tiles == allocated and not tiles[4].visible)
assert(tiles[1][1].visible)

second.number_of_lines = 24
second.number_of_lines_observable:notify()
view.sync()
view.setStart(0)
modules.settings.preferences.gridXZoom.value = 1
timeline.fillTimeline()
for beat = 1, 4 do
    checkTile(beat, "1." .. beat, (beat - 1) * 40, beat == 4 and 40 or 39)
end
modules.settings.preferences.gridXZoom.value = 1.1
timeline.fillTimeline()
checkTile(1, "1.1", 0, 70)
checkTile(2, "1.3", 71, 70)
checkTile(3, "2.1", 142, 18)
assert(not tiles[4].visible)

modules.settings.preferences.gridXZoom.value = 0.5
view.setStart(20)
timeline.fillTimeline()
checkTile(1, "2.2", 0, 79)
checkTile(2, "3.1", 80, 80)
second.number_of_lines = 7
second.number_of_lines_observable:notify()
view.sync()

modules.settings.preferences.gridXZoom.value = 2
modules.settings.preferences.songSequenceView.value = false
geometry.stepOffset = 1
timeline.fillTimeline()
assert(tiles[1].origin.x == -5 and tiles[1][1].visible and tiles[2][1].visible)
barEvent("down", 2)
barEvent("up", 2)
assert(played == 2)

view.reset()
assert(last.linesChanged:count() == 0)
modules.host.phraseContext = {phrase = {number_of_lines = 20}, editLine = 2}
modules.host.isPhraseMode = function() return true end
modules.host.isPinnedPhraseSelected = function() return false end
modules.host.noteTarget = function()
    return {numberOfLines = 20, lpb = 4, isPhrase = true}
end
timeline.fillTimeline()
assert(not views.blockloop.visible)
barEvent("down", 13)
barEvent("up", 13)
assert(editLine == 3 and played == 2)
barEvent("down", 159)
barEvent("up", 159)
assert(editLine == 3)
timeline.refreshPlaybackPosIndicator()
assert(not views.sp.visible)
assert(not view.enabled())

-- A line of horizontal scroll can change hit targets without changing a pixel in the upper bar.
local zoomBeforeScroll, offsetBeforeScroll = modules.settings.preferences.gridXZoom.value, geometry.stepOffset
modules.settings.preferences.gridXZoom.value = 1.05
geometry.stepOffset = 0
timeline.fillTimeline()
barEvent("down", 13)
barEvent("up", 13)
assert(editLine == 2)
modules.host.phraseContext.editLine = editLine
timeline.refreshEditPosIndicator()
local previousRepaints, markerX, markerWidth = repaints, views.se.origin.x, views.se.width

geometry.stepOffset = 1
timeline.fillTimeline()
assert(repaints == previousRepaints)
barEvent("down", 13)
barEvent("up", 13)
assert(editLine == 3)
modules.host.phraseContext.editLine = editLine
timeline.refreshEditPosIndicator()
assert(views.se.origin.x == markerX and views.se.width == markerWidth)

modules.settings.preferences.gridXZoom.value, geometry.stepOffset = zoomBeforeScroll, offsetBeforeScroll
timeline.fillTimeline()
assert(repaints == previousRepaints + 1)

geometry.continuousHorizontalZoom = true
modules.settings.preferences.gridXZoom.value = 1.05
geometry.setHorizontalStart(1.5, 20)
timeline.fillTimeline()
barEvent("down", 10)
barEvent("up", 10)
assert(editLine == 3)
modules.host.phraseContext.editLine = editLine
timeline.refreshEditPosIndicator()
assert(views.se.origin.x == 7 and views.se.width == 5)

-- Switching targets rebuilds the views even when the timeline geometry stays the same.
local viewMeta = {__eq = function() error("Renoise views do not support __eq") end}
setmetatable(views.position_steps, viewMeta)
setmetatable(ruler, viewMeta)
local phraseContext = modules.host.phraseContext
timeline.loopingrange = false
timeline.setPlaybackPos = function() error("A click cannot finish on a replacement canvas") end
for _, isPhrase in ipairs({false, true, false}) do
    barEvent("down", 13)
    modules.host.phraseContext = isPhrase and phraseContext or nil
    modules.host.isPhraseMode = function() return isPhrase end
    modules.host.noteTarget = function() return {numberOfLines = 20, lpb = 4, isPhrase = isPhrase} end
    views.position_steps = setmetatable({update = views.position_steps.update}, viewMeta)
    local rebuiltLabels = {}
    views.timelinemousecontrol = setmetatable({
        width = ruler.width,
        height = ruler.height,
        add_child = function(_, tile) rebuiltLabels[#rebuiltLabels + 1] = tile end,
    }, viewMeta)

    local positionRendersBefore, backgroundRendersBefore = repaints, backgroundRenders
    timeline.fillTimeline()
    assert(repaints == positionRendersBefore + 1 and backgroundRenders == backgroundRendersBefore + 1)
    barEvent("up", 13)
    local labelCount = #rebuiltLabels
    assert(labelCount > 0)
    timeline.fillTimeline()
    assert(repaints == positionRendersBefore + 1 and backgroundRenders == backgroundRendersBefore + 1)
    assert(#rebuiltLabels == labelCount)
end

-- Folded mouse gestures use the full canvas for the rectangle and the visible rows for note hits.
geometry.resetHorizontalViewport()
geometry.setFoldPitches({48, 60, 67})
modules.settings.preferences.gridXZoom.value = 1
modules.settings.preferences.enableInvisibleLasso = {value = false}
modules.controls.checkMode = function(mode)
    return (mode == "pen" and penMode and not modules.input.modifier.keyControl) or (mode == "preview" and previewMode)
end
modules.grid.findNoteByButtonId = function() end
modules.grid.finishFoldGesture = function() end
modules.grid.finishDragMeasurement = function() end
modules.session.finishNoteDrag = function() end
modules.selection.updateNoteSelection = function(notes) modules.selection.noteSelection = notes or {} end
local note = {step = 2, line = 2, note = 60, len = 2, ins = 0, column = 1, vel = 64}
local function foldMouse(kind, x, y, control, direction, button, shift)
    button = button or "left"
    mouse.handleMouse({type = kind, position = {x = x, y = y}, button = button,
        button_flags = {[button] = kind == "down" or kind == "drag"}, modifier_flags = {control = control, shift = shift},
        hover_views = {{id = "canvas"}}, direction = direction})
end
local scrolled = 0
mouse.handleScrollWheel = function() scrolled = scrolled + 1 end
local nativeConstants = renoise
renoise = {Track = {TRACK_TYPE_SEQUENCER = 1}, Instrument = {PHRASES_OFF = 1}}
song.selected_track.type = renoise.Track.TRACK_TYPE_SEQUENCER
phraseContext.song, phraseContext.sample, phraseContext.instrumentIndex = song, 0, 1
phraseContext.instrument = {phrase_playback_mode = renoise.Instrument.PHRASES_OFF, phrase_program = 0}
for _, context in ipairs({"pattern", "song", "phrase"}) do
    local phrase = context == "phrase"
    modules.host.phraseContext = phrase and phraseContext or nil
    modules.host.isPhraseMode = function() return phrase end
    modules.host.noteTarget = function()
        return {numberOfLines = 20, tpl = 12, lpb = 4, columns = song.selected_track, isPhrase = phrase}
    end
    modules.settings.preferences.songSequenceView.value = context == "song"
    geometry.stepOffset, geometry.horizontalPhase = 0, 0
    if context == "song" then view.sync() view.setStart(view.activeSlot().start) end
    mouse.cancelNoteInteraction()
    modules.grid.noteData = {note}
    modules.selection.noteSelection = {note}
    penMode, previewMode = true, false

    foldMouse("down", 5, 115)
    assert(not mouse.noteGestureActive() and views.pianorollColumns.cursor == "default")
    foldMouse("drag", 29, 5)
    foldMouse("up", 29, 5)
    assert(not scrubCursor.visible and modules.selection.noteSelection[1] == note)
    foldMouse("down", 5, 115, false, nil, "right")
    assert(#modules.selection.noteSelection == 0)
    foldMouse("drag", 29, 12, false, nil, "right")
    foldMouse("up", 29, 12, false, nil, "right")
    assert(#modules.selection.noteSelection == 0 and not mouse.xypadpos.removemode)
    assert(modules.grid.noteData[1] == note)
    foldMouse("move", 29, 5)
    assert(views.pianorollColumns.cursor == "pencil")
    foldMouse("wheel", 5, 115, false, "down")

    modules.selection.noteSelection = {}
    foldMouse("down", 5, 115, true)
    foldMouse("drag", 29, 12, true)
    assert(scrubCursor.visible and mouse.xypadpos.ny < 1 and modules.selection.noteSelection[1] == note)
    foldMouse("up", 29, 12, true)
    assert(not mouse.noteGestureActive() and not scrubCursor.visible)

    foldMouse("down", 5, 12, true)
    foldMouse("drag", 29, 115, true)
    assert(scrubCursor.visible and mouse.xypadpos.y < 1 and modules.selection.noteSelection[1] == note)
    foldMouse("up", 29, 115, true)
    assert(not mouse.noteGestureActive() and not scrubCursor.visible)

    penMode = false
    foldMouse("down", 5, 115, false)
    foldMouse("drag", 29, 110, false)
    assert(scrubCursor.visible and #modules.selection.noteSelection == 0)
    foldMouse("up", 29, 110, false)

    if context ~= "song" then
        modules.grid.noteData = {note,
            {line = 3, len = 2, note = 60, ins = 255, column = 2},
            {line = 5, len = 1, note = 60, ins = 0, column = 1}}
        for _, button in ipairs({"left", "middle"}) do
            previewMode, penMode = button == "left", button == "middle"
            local before = #audio
            foldMouse("down", 15, 115, false, nil, button)
            for _, x in ipairs({25, 35, 35}) do foldMouse("drag", x, 115, false, nil, button) end
            assert(scrubCursor.visible and views.pianorollColumns.cursor == "play")
            assert(#audio == before + 1 and audio[#audio] == "+1:60", context)
            foldMouse("drag", 45, 115, false, nil, button)
            assert(#audio == before + 3 and audio[#audio - 1] == "-1:60" and audio[#audio] == "+1:60")
            if button == "left" then foldMouse("up", 45, 115, false, nil, button)
            else mouse.cancelNoteInteraction() end
            assert(not scrubCursor.visible and #audio == before + 4 and audio[#audio] == "-1:60")
        end
    end
end

-- Select from either side of the active target, even on a neighboring Song Sequence slot.
do
    local originalSequence, originalSlot = song.sequencer.pattern_sequence, song.selected_sequence_index
    local updateNoteSelection = modules.selection.updateNoteSelection
    local clearSelection
    modules.selection.updateNoteSelection = function(notes, clear)
        clearSelection = clear
        updateNoteSelection(notes)
    end
    modules.input.updatePointerModifiers = function(flags)
        modules.input.modifier.keyControl = flags.control == true
        modules.input.modifier.keyShift = flags.shift == true
    end
    for _, context in ipairs({"pattern", "song", "phrase"}) do
        local phrase, songMode = context == "phrase", context == "song"
        modules.host.phraseContext = phrase and phraseContext or nil
        modules.host.isPhraseMode = function() return phrase end
        modules.host.noteTarget = function()
            return {numberOfLines = 8, tpl = 12, lpb = 4, columns = song.selected_track, isPhrase = phrase}
        end
        modules.settings.preferences.songSequenceView.value = songMode
        if songMode then
            song.sequencer.pattern_sequence = {2, 2, 2}
            song.sequencer.pattern_sequence_observable:notify()
            song.selected_sequence_index = 2
            view.sync()
            view.setStart(4)
        else
            geometry.stepOffset, geometry.horizontalPhase = -4, 0
        end
        mouse.cancelNoteInteraction()
        previewMode = false
        local activeSlot = song.selected_sequence_index
        local insideNote = {step = 2 - geometry.stepOffset, line = 2, note = 60, len = 2, column = 1}
        modules.grid.noteData = {insideNote}
        local insideX = geometry.lineToX(insideNote.step - 1, geometry.pixelsPerLine(views.pianorollColumns.width)) + 1
        for _, pen in ipairs({false, true}) do
            penMode = pen
            for _, outsideX in ipairs({5, 145}) do
                modules.selection.noteSelection = {}
                foldMouse("down", outsideX, 12, pen)
                assert(song.selected_sequence_index == activeSlot and mouse.noteGestureActive(), context)
                foldMouse("drag", insideX, 12, false)
                assert(scrubCursor.visible and modules.selection.noteSelection[1] == insideNote, context)
                foldMouse("up", outsideX == 5 and 145 or 5, 12, false)
                assert(not scrubCursor.visible and not mouse.noteGestureActive(), context)
                assert(song.selected_sequence_index == activeSlot and modules.selection.noteSelection[1] == insideNote, context)
            end
        end
        penMode = false
        foldMouse("down", 5, 12, false, nil, nil, true)
        foldMouse("drag", 16, 12, false)
        foldMouse("up", 16, 12, false)
        assert(clearSelection == false and #modules.selection.noteSelection == 0, context)
        assert(song.selected_sequence_index == activeSlot, context)
    end
    modules.selection.updateNoteSelection = updateNoteSelection
    song.sequencer.pattern_sequence = originalSequence
    song.sequencer.pattern_sequence_observable:notify()
    song.selected_sequence_index = originalSlot
end
renoise = nativeConstants
assert(scrolled == 3)

-- A rectangle entirely below the fold must never read any note or clear an additive selection.
modules.grid.noteData = {setmetatable({}, {__index = function() error("Empty Fold rectangle inspected a note") end})}
modules.selection.noteSelection = {note}
modules.selection.selectRectangle(1, -3, 10, 0, true)
assert(modules.selection.noteSelection[1] == note)
modules.selection.selectRectangle(1, -3, 10, 0, false)
assert(#modules.selection.noteSelection == 0)

-- A linked resize in Song Sequence view uses pattern-local time and projects the guide through the viewport phase.
do
    geometry.setFoldPitches(nil)
    geometry.noteOffset = 60
    geometry.continuousHorizontalZoom = true
    modules.host.phraseContext = nil
    modules.host.isPhraseMode = function() return false end
    modules.host.noteTarget = function()
        return {numberOfLines = first.number_of_lines, tpl = 12, lpb = 4, columns = song.selected_track}
    end
    modules.settings.preferences.songSequenceView.value = true
    modules.settings.preferences.clickAreaSizeForScalingPx = {value = 3}
    modules.settings.preferences.resizeNotesFromLeftEdge = {value = false}
    song.sequencer.pattern_sequence = {1, 2}
    song.selected_sequence_index = 1
    song.sequencer.pattern_sequence_observable:notify()
    view.sync()
    view.setStart(1.25)
    assert(geometry.stepOffset == 1 and geometry.horizontalPhase == 0.25)
    -- Both notes are one coarse division long and their seam sits off the coarse grid.
    geometry.computeAlignedGridSkipX = function() return 4 end
    mouse.cancelNoteInteraction()
    previewMode, penMode = false, false
    local left = {line = 2, step = 2 - geometry.stepOffset, len = 4, column = 1, note = 60,
        ins = 0, vel = 64, end_vel = 255, pan = 255, dly = 0, end_dly = 0, idx = "linked"}
    local right = {line = 6, step = 6 - geometry.stepOffset, len = 4, column = 1, note = 55,
        ins = 0, vel = 64, end_vel = 255, pan = 255, dly = 0, end_dly = 0}
    modules.grid.noteData = {linked = left, right = right}
    modules.grid.findNoteByButtonId = function(id) return modules.grid.noteData[id] end
    modules.grid.noteRowForIndex = function(pitch) return geometry.noteValue2GridRowOffset(pitch, true) end
    modules.grid.findNoteAt = function(step) return step == left.step and left or right end
    modules.grid.startDragMeasurement = function() end
    modules.selection.noteSelection = {left, right}
    modules.selection.updateNoteSelection = function() end
    modules.session.editDraggedNotes = function(edit, ...) return edit(...) end
    modules.editor.resizeAdjacentNotes = function(ends, starts, boundary)
        assert(#ends == 1 and ends[1] == left and #starts == 1 and starts[1] == right)
        assert(boundary == 6 * 256)
        left.len = 5
        right.line, right.step, right.len = 7, 7 - geometry.stepOffset, 3
        return true
    end
    local w = geometry.pixelsPerLine(views.pianorollColumns.width)
    local edge = geometry.lineToX(right.step - 1, w)
    views.linked = {origin = {x = edge - 4 * w}, width = 4 * w}
    local function dragEvent(kind, x, shift)
        mouse.handleMouse({type = kind, position = {x = x, y = 115}, button = "left",
            button_flags = {left = kind == "down" or kind == "drag"}, modifier_flags = {shift = shift},
            hover_views = {{id = "linked"}}})
    end
    local redrawn = false
    modules.grid.redrawNotes = function(notes) redrawn = #notes == 2 end
    local before = #audio
    dragEvent("down", edge - 1, false)
    assert(#audio == before + 1 and audio[#audio] == "+1:60")
    dragEvent("drag", edge + w - 1, true)
    assert(redrawn and scrubCursor.visible and math.abs(scrubCursor.origin.x - (edge + w)) < 1e-8)
    assert(song.selected_sequence_index == 1 and #modules.selection.noteSelection == 2)
    dragEvent("up", edge + w - 1, true)
    assert(not mouse.xypadpos.adjacentResize and not scrubCursor.visible)
    assert(#audio == before + 2 and audio[#audio] == "-1:60")

    -- Ctrl-click may remove the auditioned note from the selection before mouse-up.
    modules.settings.preferences.songSequenceView.value = false
    modules.input.modifier.keyControl = true
    modules.selection.updateNoteSelection = function(note, clear)
        assert(note == left and clear == left)
        modules.selection.noteSelection = {right}
    end
    local center = edge - 2 * w
    before = #audio
    dragEvent("down", center, false)
    assert(modules.selection.noteSelection[1] == right and #audio == before + 1 and audio[#audio] == "+1:60")
    dragEvent("up", center, false)
    assert(#audio == before + 2 and audio[#audio] == "-1:60")

    -- The next mouse move without a held button finishes a missed mouse-up.
    modules.input.modifier.keyControl = false
    modules.selection.updateNoteSelection = function(note) modules.selection.noteSelection = {note} end
    before = #audio
    dragEvent("down", center, false)
    dragEvent("move", center, false)
    assert(not mouse.noteGestureActive() and #audio == before + 2 and audio[#audio] == "-1:60")
end

-- Playback highlights use the active sequence entry even when the marker is offscreen.
do
    local grid = modules.grid
    local keys, keyUpdates = {}, 0
    modules.colors.setKeyboardKeyColor = function(row, _, highlighted)
        if row < 1 or row > geometry.gridHeight then return end
        keys[row] = highlighted
        keyUpdates = keyUpdates + 1
    end
    modules.selection.noteInSelection = function() return false end
    modules.music, modules.scale = {}, {}
    require("pianoroll.music")(modules)
    require("pianoroll.scale")(modules)
    views.currentnotes, views.currentchord, views.chordprog = {}, {}, {}

    geometry.resetHorizontalViewport()
    modules.settings.preferences.songSequenceView.value = true
    modules.settings.preferences.gridXZoom.value = 2
    song.sequencer.pattern_sequence = {3, 3, 3}
    song.sequencer.pattern_sequence_observable:notify()
    song.selected_sequence_index = 2
    view.sync()
    view.setStart(view.slots[2].start + 20)
    grid.noteData, grid.noteOnStep, grid.playbackIndexRevision = {}, {}, 1

    local function entry(key, pitch, row)
        local data = {note = pitch}
        grid.noteData[key] = data
        return {index = key, data = data, note = pitch, row = row}
    end

    local leftStep, rightStep = 1 - geometry.stepOffset, 64 - geometry.stepOffset
    local entries = {entry("root", 60, 1), entry("third", 76, -120), entry("fifth", 67, 3)}
    grid.noteOnStep[leftStep], grid.noteOnStep[rightStep] = entries, entries
    timeline.notesPlaying = {}
    song.transport.playing, song.transport.follow_player = true, false
    song.transport.playback_pos = {sequence = 2, line = 1}
    timeline.refreshPlaybackPosIndicator(false)
    assert(not views.sp.visible and keys[1] and not keys[2] and keys[3])
    modules.scale.refreshDetectedChord()
    assert(views.currentnotes.text == "C,G,E" and views.currentchord.text ~= "-")
    assert(timeline.notesOnStep[2] == 76, "Chord analysis must preserve absolute playback pitches")
    local updates = keyUpdates
    timeline.refreshPlaybackPosIndicator(false)
    assert(keyUpdates == updates, "Unchanged playback should reuse the highlights")

    entries[1] = entry("root", 61, 4)
    grid.playbackIndexRevision = 2
    timeline.refreshPlaybackPosIndicator(false)
    assert(not keys[1] and keys[4] and #timeline.notesOnStep == 3)
    song.transport.playback_pos.line = 64
    timeline.refreshPlaybackPosIndicator(false)
    assert(not views.sp.visible and keys[4])

    for _, other in ipairs({1, 3}) do
        song.transport.playback_pos.sequence = other
        timeline.refreshPlaybackPosIndicator(false)
        assert(not timeline.lastStepOn and not keys[4] and not keys[2] and not keys[3])
        modules.scale.refreshDetectedChord()
        assert(views.currentnotes.text == "-" and views.currentchord.text == "-")
        song.transport.playback_pos.sequence = 2
        timeline.refreshPlaybackPosIndicator(false)
        assert(keys[4])
    end

    modules.settings.preferences.songSequenceView.value = false
    song.selected_pattern_index = 3
    function song.sequencer:pattern(sequence) return self.pattern_sequence[sequence] end
    song.transport.playback_pos.line = 1
    timeline.refreshPlaybackPosIndicator(false)
    assert(keys[4])
    entries[1] = entry("root", 62, 5)
    grid.playbackIndexRevision = 3
    timeline.refreshPlaybackPosIndicator(false)
    assert(not keys[4] and keys[5])

    song.transport.playing = false
    timeline.refreshPlaybackPosIndicator(false)
    assert(not keys[5] and #timeline.notesOnStep == 0)
end
