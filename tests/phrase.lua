local targets = require("pianoroll.note_target")
local savedRenoise = renoise
renoise = {InstrumentPhrase = {MAX_NUMBER_OF_NOTE_COLUMNS = 2}}

local function cell()
    local note = setmetatable({}, {__index = function(self, key)
        if key == "is_empty" then
            return self.note_value == 121 and self.instrument_value == 255 and self.effect_number_value == 0
                and self.effect_amount_value == 0 and self.volume_string == ".." and self.panning_string == ".."
                and self.delay_string == ".."
        end
    end})
    function note:clear()
        self.note_value, self.instrument_value = 121, 255
        self.volume_value, self.delay_value = 255, 0
        self.volume_string, self.panning_string, self.delay_string = "..", "..", ".."
        self.effect_number_value, self.effect_amount_value = 0, 0
    end
    note:clear()
    note.note_string = "C-4"
    return note
end

local function sequence(length)
    local data = {number_of_lines = length, lpb = 7, lines = {}, visible_note_columns = 1}
    function data:line(index) return assert(self.lines[index]) end
    function data:column_is_muted() return false end
    for index = 1, length do
        local columns = {cell(), cell()}
        data.lines[index] = {
            is_empty = false,
            note_column = function(_, column) return assert(columns[column]) end,
        }
    end
    return data
end

local phrase = sequence(8)
local songData = sequence(64)
local song = {
    selected_pattern = songData, selected_pattern_track = songData, selected_track = songData,
    transport = {lpb = 4, tpl = 10, edit_mode = true, follow_player = true},
    describe_undo = function() end,
}
local instrument = {}
local modules = {
    host = {
        song = song,
        app = {show_status = function() end},
        isPhraseMode = function() return true end,
        isPinnedPhraseSelected = function() return false end,
        phraseContext = {phrase = phrase, editLine = 1},
        noteTarget = function() return targets.forPhrase(song, instrument, phrase) end,
    },
    pattern = {}, editor = {}, controls = {}, selection = {}, mouse = {xypadpos = {}}, noteBrush = {},
    dialog = {windowObj = {visible = true}},
    grid = {noteData = {}}, colors = {setNoteColor = function() end, setKeyboardKeyColor = function() end},
    input = {}, timeline = {notesPlaying = {}, notesPlayingLine = {}}, scale = {}, music = {},
    chordStamping = {},
    preview = {stopInstrumentNoteIfPlaying = function() end, triggerNoteOfCurrentInstrument = function() end,
        holdPianoKey = function() end},
    settings = {preferences = {
        addNoteColumnsIfNeeded = {value = true},
        setVelPanDlyLenFromLastNote = {value = false},
    }, defaultPreferences = {gridXZoomMin = 0.05, gridXZoomMax = 4}},
    session = {refreshStates = {}},
    geometry = {gridWidth = 64, stepOffset = 0, clamp = function(value, min, max) return math.max(min, math.min(max, value)) end},
}
require("pianoroll.pattern")(modules)
require("pianoroll.music")(modules)
require("pianoroll.scale")(modules)
require("pianoroll.chord_stamping")(modules)
require("pianoroll.editor")(modules)
require("pianoroll.selection")(modules)
local pattern, editor = modules.pattern, modules.editor

local target = modules.host.noteTarget()
assert(target.numberOfLines == 8 and target.lpb == 7 and target.instrument == instrument)
assert(target.sequence ~= song.selected_pattern_track and target.lpb ~= targets.forSong(song).lpb)

local function note(column, line, pitch, sample)
    return {
        column = column, line = line, step = line, len = 2, note = pitch, ins = sample,
        vel = 64, end_vel = 255, pan = 32, dly = 16, end_dly = 32,
        sampleEffect = 9, sampleEffectAmount = 48,
    }
end

for _, phraseMode in ipairs({true, false}) do
    local data = sequence(8)
    data.visible_note_columns, data.max_note_columns, data.delay_column_visible = 2, 2, true
    local getTarget, isPhraseMode = modules.host.noteTarget, modules.host.isPhraseMode
    modules.host.noteTarget = function()
        if phraseMode then return targets.forPhrase(song, instrument, data) end
        return targets.forSong({selected_pattern = data, selected_pattern_track = data,
            selected_track = data, transport = song.transport})
    end
    modules.host.isPhraseMode = function() return phraseMode end
    local follow = song.transport.follow_player
    song.transport.follow_player = false
    local left, right = note(1, 2, 60, 0), note(2, 5, 60, 0)
    left.len, left.dly, left.end_dly = 3, 0, 0
    right.len, right.dly, right.end_dly = 3, 0, 0
    left.noteoff = pattern.writeNote(song, left)
    right.noteoff = pattern.writeNote(song, right)
    assert(editor.resizeAdjacentNotes({left}, {right}, 4 * 256 + 96))
    assert(left.len == 3 and left.end_dly == 96 and right.line == 5 and right.dly == 96)
    assert(data:line(5):note_column(1).delay_string == "60")
    assert(data:line(5):note_column(2).delay_string == "60")
    local blocker = data:line(6):note_column(2)
    blocker.effect_number_value, blocker.effect_amount_value = 9, 48
    assert(not editor.resizeAdjacentNotes({left}, {right}, 5 * 256))
    assert(data:line(5):note_column(1).note_value == 120 and data:line(5):note_column(2).note_value == 60)
    assert(left.end_dly == 96 and right.line == 5 and right.dly == 96 and blocker.effect_amount_value == 48)
    blocker:clear()
    blocker.volume_string, blocker.panning_string, blocker.delay_string = "FF", "FF", "00"
    local offDestination = data:line(6):note_column(1)
    offDestination.volume_string, offDestination.delay_string = "FF", "00"
    assert(not blocker.is_empty and not offDestination.is_empty)
    assert(editor.resizeAdjacentNotes({left}, {right}, 5 * 256))
    assert(left.line == 2 and left.len == 4 and right.line == 6 and right.len == 2)
    assert(data:line(8):note_column(2).note_value == 120)

    data = sequence(8)
    data.max_note_columns, data.delay_column_visible = 2, true
    left, right = note(1, 2, 60, 0), note(1, 5, 60, 0)
    left.len, left.dly, left.end_dly, left.noteoff = 3, 0, 0, false
    right.len, right.dly, right.end_dly = 3, 0, 0
    pattern.writeNote(song, left)
    right.noteoff = pattern.writeNote(song, right)
    local tailFx = data:line(6):note_column(1)
    tailFx.effect_number_value, tailFx.effect_amount_value = 9, 48
    blocker = data:line(5):note_column(2)
    blocker.note_value = 64
    assert(not editor.resizeAdjacentNotes({left}, {right}, 4 * 256 + 96))
    assert(right.column == 1 and data:line(5):note_column(1).note_value == 60 and blocker.note_value == 64)
    blocker:clear()
    assert(editor.resizeAdjacentNotes({left}, {right}, 4 * 256 + 96))
    assert(right.column == 2 and data.visible_note_columns == 2)
    assert(left.noteoff and data:line(5):note_column(1).delay_string == "60")
    assert(data:line(5):note_column(2).note_value == 60 and data:line(5):note_column(2).delay_string == "60")
    assert(tailFx.is_empty and data:line(6):note_column(2).effect_amount_value == 48)
    assert(data:line(8):note_column(1).note_value == 121 and data:line(8):note_column(2).note_value == 120)

    -- Preserve the end of an unselected note that originally ended at the moved Note-On.
    data = sequence(8)
    data.max_note_columns = 2
    left, right = note(1, 2, 55, 0), note(2, 5, 50, 1)
    local previous = note(2, 2, 61, 1)
    left.len, left.dly, left.end_dly = 3, 0, 0
    previous.len, previous.dly, previous.end_dly = 3, 0, 0
    right.len, right.dly, right.end_dly = 3, 0, 0
    left.noteoff = pattern.writeNote(song, left)
    pattern.writeNote(song, previous)
    right.noteoff = pattern.writeNote(song, right)
    assert(editor.resizeAdjacentNotes({left}, {right}, 5 * 256))
    assert(data:line(2):note_column(2).note_value == 61 and data:line(5):note_column(2).note_value == 120)
    assert(right.line == 6 and right.len == 2 and left.len == 4)
    assert(editor.resizeAdjacentNotes({left}, {right}, 4 * 256))
    assert(data:line(5):note_column(2).note_value == 50 and data:line(6):note_column(2).is_empty)

    modules.host.noteTarget, modules.host.isPhraseMode = getTarget, isPhraseMode
    song.transport.follow_player = follow
end

-- In both editors, a failed group move restores every cell before a shorter retry.
local function testGroupMove(phraseMode, microsteps)
    local data = sequence(8)
    data.max_note_columns = 2
    local getTarget, isPhraseMode = modules.host.noteTarget, modules.host.isPhraseMode
    modules.host.noteTarget = function()
        if phraseMode then return targets.forPhrase(song, instrument, data) end
        return targets.forSong({selected_pattern = data, selected_pattern_track = data,
            selected_track = data, transport = song.transport})
    end
    modules.host.isPhraseMode = function() return phraseMode end
    local follow = song.transport.follow_player
    song.transport.follow_player = false
    modules.settings.preferences.setEditPosToSelectedNote = {value = false}

    local function place(column, line, pitch, length)
        local entry = note(column, line, pitch, 0)
        entry.idx = tostring(column) .. ":" .. tostring(line)
        entry.len, entry.dly, entry.end_dly = length or 1, 0, 0
        entry.noteoff = pattern.writeNote(song, entry)
        return entry
    end

    local left, right = place(1, 2, 60), place(1, 5, 64)
    place(1, 4, 67)
    place(2, 4, 69)
    place(1, 6, 71, 2)
    data.visible_note_columns = 1

    local function serializeCells()
        local fields = {}
        for line = 1, data.number_of_lines do
            for column = 1, data.max_note_columns do
                local cell = data:line(line):note_column(column)
                fields[#fields + 1] = table.concat({cell.note_value, cell.instrument_value, cell.volume_string,
                    cell.panning_string, cell.delay_string, cell.effect_number_value, cell.effect_amount_value}, ":")
            end
        end
        return table.concat(fields, "|")
    end

    local before = serializeCells()
    modules.selection.noteSelection = {left, right}
    modules.mouse.xypadpos.selection_key = 1
    local move = microsteps and editor.moveSelectedNotesByMicroSteps or editor.moveSelectedNotes
    local step = microsteps and 256 or 1
    assert(not move(step * 2))
    assert(serializeCells() == before and data.visible_note_columns == 1)
    assert(left.line == 2 and right.line == 5 and modules.selection.noteSelection[1] == left)
    assert(modules.mouse.xypadpos.selection_key == 1)

    assert(move(step))
    assert(left.line == 3 and right.line == 6 and right.column == 2)
    assert(data:line(6):note_column(1).note_value == 71 and data:line(6):note_column(2).note_value == 64)
    assert(data.visible_note_columns == 2)

    -- An Alt move of exactly one line still clamps. A regular line move must fail atomically.
    for _, direction in ipairs({-1, 1}) do
        data = sequence(8)
        data.max_note_columns = 2
        local delayed = note(1, direction < 0 and 2 or 5, 60, 0)
        delayed.noteoff = pattern.writeNote(song, delayed)
        modules.selection.noteSelection = {delayed}
        assert(editor.moveSelectedNotes(direction) == true)
        local line = direction < 0 and 1 or 6
        assert(delayed.line == line and delayed.step == line and delayed.len == 2)
        assert(delayed.dly == 16 and delayed.end_dly == 32)
        assert(data:line(line):note_column(1).delay_string == "10")
        assert(data:line(line + 2):note_column(1).delay_string == "20")
        local atBoundary = serializeCells()
        assert(editor.moveSelectedNotes(direction < 0 and -1 or 2) == false)
        assert(serializeCells() == atBoundary and delayed.line == line and delayed.end_dly == 32)

        assert(editor.moveSelectedNotesByMicroSteps(direction * 256) == (direction < 0 and -16 or 224))
        assert(delayed.line == line and delayed.dly == (direction < 0 and 0 or 240))
        assert(delayed.end_dly == (direction < 0 and 16 or 0))
    end

    modules.host.noteTarget, modules.host.isPhraseMode = getTarget, isPhraseMode
    song.transport.follow_player = follow
    song.transport.edit_mode = true
    editor.afterEditProcessTime = nil
    modules.selection.noteSelection = {}
end

testGroupMove(false, false)
testGroupMove(false, true)
testGroupMove(true, false)
testGroupMove(true, true)

local function testResizeStarts(phraseMode)
    local data = sequence(8)
    data.max_note_columns = 2
    local getTarget, isPhraseMode = modules.host.noteTarget, modules.host.isPhraseMode
    modules.host.noteTarget = function()
        if phraseMode then return targets.forPhrase(song, instrument, data) end
        return targets.forSong({selected_pattern = data, selected_pattern_track = data,
            selected_track = data, transport = song.transport})
    end
    modules.host.isPhraseMode = function() return phraseMode end
    modules.geometry.stepOffset = 0
    local follow = song.transport.follow_player
    song.transport.follow_player = false
    local left, right = note(1, 2, 60, 0), note(1, 6, 64, 1)
    local blocker = note(1, 5, 65, 0)
    blocker.len, blocker.dly, blocker.end_dly = 1, 0, 0
    for _, entry in ipairs({left, right, blocker}) do
        entry.noteoff = pattern.writeNote(song, entry)
    end
    modules.selection.noteSelection = {left, right}
    modules.mouse.xypadpos.selection_key = 2
    local canAddColumns = modules.settings.preferences.addNoteColumnsIfNeeded
    canAddColumns.value = false
    assert(not editor.resizeSelectedNoteStarts(-32))
    assert(left.line == 2 and right.line == 6 and data.visible_note_columns == 1)
    assert(data:line(1):note_column(1).note_value == 121)
    assert(data:line(2):note_column(1).delay_string == "10")
    assert(data:line(4):note_column(1).delay_string == "20")
    assert(data:line(5):note_column(1).note_value == 65)
    assert(modules.selection.noteSelection[2] == right and modules.mouse.xypadpos.selection_key == 2)

    canAddColumns.value = true
    assert(editor.resizeSelectedNoteStarts(-32))
    assert(left.line == 1 and left.step == 1 and left.len == 3 and left.dly == 240)
    assert(right.line == 5 and right.len == 3 and right.dly == 240 and right.column == 2)
    local off = data:line(8):note_column(2)
    assert(off.note_value == 120 and off.delay_string == "20")
    assert(data:line(4):note_column(1).delay_string == "20")
    local resized = data:line(5):note_column(2)
    assert(resized.instrument_value == 1 and resized.volume_string == "40")
    assert(resized.effect_number_value == (phraseMode and 9 or 0))
    assert(resized.effect_amount_value == (phraseMode and 48 or 0))
    assert(not editor.resizeSelectedNoteStarts(-256))
    assert(not editor.resizeSelectedNoteStarts(3 * 256))
    assert(left.line == 1 and right.line == 5 and off.note_value == 120)

    data = sequence(8)
    data.max_note_columns = 2
    local extended = note(1, 4, 60, 0)
    extended.noteoff = pattern.writeNote(song, extended)
    data:line(3):note_column(1).note_value = 120
    modules.selection.noteSelection = {extended}
    assert(editor.resizeSelectedNoteStarts(-2 * 256))
    assert(extended.line == 2 and extended.column == 2 and extended.len == 4)
    assert(data:line(3):note_column(1).note_value == 120)
    assert(data:line(6):note_column(2).delay_string == "20")

    modules.host.noteTarget, modules.host.isPhraseMode = getTarget, isPhraseMode
    song.transport.follow_player = follow
    song.transport.edit_mode = true
    editor.afterEditProcessTime = nil
    modules.selection.noteSelection = {}
end

testResizeStarts(false)
testResizeStarts(true)

local function testDuplicateRollback(phraseMode)
    local data = sequence(8)
    data.max_note_columns = 2
    local getTarget, isPhraseMode = modules.host.noteTarget, modules.host.isPhraseMode
    modules.host.noteTarget = function()
        if phraseMode then return targets.forPhrase(song, instrument, data) end
        return targets.forSong({selected_pattern = data, selected_pattern_track = data,
            selected_track = data, transport = song.transport})
    end
    modules.host.isPhraseMode = function() return phraseMode end
    modules.controls.showStatus = function() end
    local follow = song.transport.follow_player
    song.transport.follow_player = false
    local function place(column, line, pitch)
        local entry = note(column, line, pitch, 0)
        entry.idx = column .. ":" .. line
        entry.len, entry.dly, entry.end_dly = 1, 0, 0
        entry.noteoff = pattern.writeNote(song, entry)
        return entry
    end
    local left, right = place(1, 2, 60), place(2, 5, 64)
    place(1, 5, 67)
    data.visible_note_columns = 1
    modules.selection.noteSelection = {left, right}
    modules.mouse.xypadpos.selection_key = 1
    local writeNote = pattern.writeNote
    local attemptedCopies = 0
    pattern.writeNote = function(...)
        attemptedCopies = attemptedCopies + 1
        return writeNote(...)
    end
    assert(not editor.duplicateSelectedNotes(0) and attemptedCopies == 1)
    pattern.writeNote = writeNote
    assert(data:line(2):note_column(2).is_empty and data:line(3):note_column(2).is_empty)
    assert(data:line(2):note_column(1).note_value == 60 and data:line(5):note_column(2).note_value == 64)
    assert(data.visible_note_columns == 1)
    assert(modules.selection.noteSelection[1] == left and modules.selection.noteSelection[2] == right)
    assert(left.column == 1 and right.column == 2 and modules.mouse.xypadpos.selection_key == 1)

    data:line(5):note_column(1):clear()
    assert(editor.duplicateSelectedNotes(0))
    assert(data:line(2):note_column(2).note_value == 60 and data:line(5):note_column(1).note_value == 64)
    assert(data.visible_note_columns == 2)
    modules.host.noteTarget, modules.host.isPhraseMode = getTarget, isPhraseMode
    song.transport.follow_player = follow
    song.transport.edit_mode = true
    modules.selection.noteSelection = {}
end

testDuplicateRollback(false)
testDuplicateRollback(true)

local moving = note(1, 1, 60, 2)
local blocker = note(1, 4, 67, 1)
assert(pattern.writeNote(song, moving))
assert(pattern.writeNote(song, blocker))
local notes = pattern.readPatternNotes(song, 0, {})
assert(#notes == 2 and notes[1].ins == 2 and notes[1].dly == 16 and notes[1].end_dly == 32)
assert(notes[1].sampleEffect == 9 and notes[1].sampleEffectAmount == 48)
modules.selection.noteSelection = {moving}
assert(editor.moveSelectedNotes(3))
assert(moving.line == 4 and moving.column == 2 and phrase.visible_note_columns == 2)
local movedCell = phrase:line(4):note_column(2)
assert(movedCell.note_value == 60 and movedCell.instrument_value == 2)
assert(movedCell.effect_number_value == 9 and movedCell.effect_amount_value == 48)
assert(phrase:line(4):note_column(1).note_value == 67)
assert(songData:line(4):note_column(2).note_value == 121)

-- Both destination columns contain notes. A failed move restores the source.
assert(pattern.writeNote(song, note(1, 7, 72, 0)) == false)
assert(pattern.writeNote(song, note(2, 7, 74, 0)) == false)
assert(not editor.moveSelectedNotes(3))
assert(moving.line == 4 and moving.column == 2 and movedCell.note_value == 60)
assert(phrase:line(7):note_column(1).note_value == 72 and phrase:line(7):note_column(2).note_value == 74)
phrase:line(7):note_column(1):clear()
phrase:line(7):note_column(2):clear()
assert(editor.changeSizeSelectedNotesByMicroSteps(256))
assert(moving.len == 3 and movedCell.instrument_value == 2)
assert(song.transport.edit_mode and song.transport.follow_player)
assert(editor.afterEditProcessTime == nil)

assert(editor.changePropertiesOfSelectedNotes(72, 24, 0, 64, 40))
assert(movedCell.volume_string == "48" and movedCell.panning_string == "28")
assert(phrase:line(6):note_column(2).volume_string == "18")
assert(phrase:line(7):note_column(2).delay_string == "40")
editor.applyHistogramValues(3, {32})
assert(phrase.delay_column_visible and not songData.delay_column_visible)
assert(movedCell.delay_string == "20")
assert(not modules.selection.posInNoteRange(4, moving))
assert(modules.selection.posInNoteRange(4.125, moving))

-- Delete only the selection. Neighbouring notes and song columns remain intact.
local updateNoteSelection = modules.selection.updateNoteSelection
modules.selection.updateNoteSelection = function() modules.selection.noteSelection = {} end
editor.removeSelectedNotes()
assert(phrase:line(4):note_column(moving.column).note_value == 121)
assert(phrase:line(4):note_column(1).note_value == 67)
assert(songData:line(4):note_column(1).note_value == 121)
-- Exercise the same actions invoked by the Tool Panel, including the clipboard and Quick Arp.
phrase = sequence(8)
local context = {phrase = phrase, sample = 1}
modules.host.phraseContext = context
modules.host.canEditNotes = function() return true end
modules.controls.showStatus = function() end
modules.geometry.stepOffset = 0
modules.actions, modules.sequencing = {}, {}
require("pianoroll.sequencing")(modules)
require("pianoroll.actions")(modules)
local action = modules.actions.executeToolAction

local source = note(1, 2, 60, 0)
source.idx, source.dly, source.end_dly = 1, 0, 0
assert(pattern.writeNote(song, source))
modules.selection.noteSelection = {source}
assert(action("octup_selected_notes"))
assert(phrase:line(2):note_column(1).note_value == 72)
assert(action("copy"))
context.phrase.instrument_column_visible = false
assert(not action("paste_with_current_instrument"))
assert(phrase:line(4):note_column(1).note_value == 120)
context.phrase.instrument_column_visible = true
assert(action("paste_with_current_instrument"))
assert(phrase:line(2):note_column(1).instrument_value == 0)
assert(phrase:line(4):note_column(1).instrument_value == 1)
assert(phrase:line(4):note_column(1).effect_number_value == 9)
assert(editor.clipboard[1].line == 2 and editor.clipboard[1].ins == 0)
assert(action("cut"))
assert(phrase:line(4):note_column(1).note_value == 120)
assert(action("paste"))
assert(phrase:line(4):note_column(1).note_value == 72)
assert(action("arpeggio", false, 1, 1))
assert(phrase:line(5):note_column(1).note_value == 72)
assert(phrase:line(5):note_column(1).instrument_value == 1)

-- A multi-note paste writes one note before discovering that the second does not fit.
local later = note(1, 5, 65, 0)
later.dly, later.end_dly = 0, 0
modules.selection.noteSelection = {source, later}
editor.copyNoteSelectionToClipboard()
editor.pasteCursor = {6, 72}
assert(not action("paste"))
assert(phrase:line(6):note_column(1).note_value == 120)
assert(phrase:line(6):note_column(2).note_value == 121)
assert(phrase:line(5):note_column(1).instrument_value == 1)
assert(phrase.visible_note_columns == 1)
assert(#modules.selection.noteSelection == 2)
assert(songData:line(4):note_column(1).note_value == 121)

-- Instrument and sample slot numbers belong to different sources.
editor.clipboardIsPhrase = false
editor.clipboard = {source}
editor.pasteCursor = {7, 72}
assert(action("paste"))
assert(phrase:line(7):note_column(1).instrument_value == 255)
assert(songData:line(7):note_column(1).note_value == 121)

-- Quick Arp can finish on the last line even if its requested length is larger.
assert(action("arpeggio", false, 1, 4))
assert(phrase:line(7):note_column(1).note_value == 72)
assert(modules.selection.noteSelection[1].len == 2)

-- Real input handlers must select notes even when Renoise lists a canvas before the button.
phrase = sequence(8)
context.phrase, context.editLine, context.sample = phrase, 1, 0
local first, second = note(1, 1, 61, 0), note(1, 4, 63, 1)
for id, value in pairs({first = first, second = second}) do
    value.idx, value.dly, value.end_dly = id, 0, 0
    value.rowIndex = value.note - 59
    pattern.writeNote(song, value)
end
local prefs = modules.settings.preferences
for name, value in pairs({
    gridXZoom = 1, swapCtrlAlt = false, enableInvisibleLasso = false, resetVolPanDlyControlOnClick = false,
    clickAreaSizeForScalingPx = 3, disableKeyHandler = false, azertyMode = false, autoEnableDelayWhenNeeded = true,
    restrictNotesToScale = false, useChordStampingForNotePreview = false, scrollWheelSpeed = 4,
    setVelocityWhenDrawingNotes = false, notePreview = true, phraseNotePreview = true, triggerTime = 250,
}) do
    prefs[name] = {value = value}
end
local views = {
    canvas = {width = 128}, pianorollColumns = {width = 128, height = 80},
    canvas_selection = {update = function() end}, key_state = {},
    first = {origin = {x = 0}, width = 32}, second = {origin = {x = 48}, width = 32},
}
modules.dialog.vbw = views
local geometry = modules.geometry
require("pianoroll.geometry")(modules)
geometry.gridWidth, geometry.gridHeight = 8, 8
geometry.gridStepSizeW, geometry.gridStepSizeH, geometry.noteOffset = 16, 10, 60
modules.grid.noteData = {first = first, second = second}
modules.grid.findNoteByButtonId = function(id) return modules.grid.noteData[id] end
modules.grid.finishDragMeasurement = function() end
modules.grid.finishFoldGesture = function() end
modules.grid.fillPianoRoll = function() end
modules.session.finishNoteDrag = function() end
renoise.Track = {TRACK_TYPE_SEQUENCER = 1}
renoise.Instrument = {PHRASES_OFF = 1}
instrument.samples, instrument.phrase_playback_mode, instrument.phrase_program = {{}, {}}, 1, 0
context.song, context.instrument, context.instrumentIndex = song, instrument, 1
song.selected_track_index, songData.type = 1, 1
local audio = {}
function song:trigger_instrument_note_on(ins, track, pitch, velocity)
    assert(ins == 1 and track == 1)
    audio[#audio + 1] = {kind = "on", pitch = pitch, velocity = velocity}
end
function song:trigger_instrument_note_off(ins, track, pitch)
    assert(ins == 1 and track == 1)
    audio[#audio + 1] = {kind = "off", pitch = pitch}
end
function song:trigger_sample_note_on(ins, sample, track, pitch, velocity)
    self:trigger_instrument_note_on(ins, track, pitch, velocity)
    audio[#audio].sample = sample
end
function song:trigger_sample_note_off(ins, sample, track, pitch)
    self:trigger_instrument_note_off(ins, track, pitch)
    audio[#audio].sample = sample
end
require("pianoroll.preview")(modules)
local function assertAudioSince(before, ...)
    local expected, actual = {...}, {}
    for i = before + 1, #audio do
        local event = audio[i]
        actual[#actual + 1] = event.kind .. ":" .. event.pitch
    end
    assert(table.concat(actual, " ") == table.concat(expected, " "), table.concat(actual, " "))
end
modules.timeline.getPhraseEditLine = function() return context.editLine end
modules.selection.updateNoteSelection = updateNoteSelection
modules.selection.noteSelection = {}
local savedPlatform = os.platform
os.platform = function() return "MACINTOSH" end
require("pianoroll.input")(modules)
os.platform = savedPlatform
require("pianoroll.ui.controls")(modules)
require("pianoroll.note_brush")(modules)
require("pianoroll.mouse")(modules)

local function mouseEvent(kind, x, y, hovered, flags, button)
    button = button or "left"
    return modules.mouse.handleMouse({
        type = kind, position = {x = x, y = y}, button = button,
        button_flags = {[button] = kind ~= "up"}, hover_views = hovered or {},
        modifier_flags = flags or {control = false, shift = false, alt = false},
    })
end

local function key(name, modifiers, state, noteValue)
    return modules.input.handleKeyEvent({name = name, modifiers = modifiers or "", state = state or "pressed", note = noteValue})
end

do
    local originalPhrase, originalNotes = phrase, modules.grid.noteData
    local originalFirst, originalSecond = views.first, views.second
    local originalEdit = modules.session.editDraggedNotes
    local originalLeftResize = prefs.resizeNotesFromLeftEdge
    prefs.resizeNotesFromLeftEdge = {value = true}
    modules.session.editDraggedNotes = function(edit, ...) return edit(...) end
    modules.grid.startDragMeasurement = function() end
    modules.grid.noteRowForIndex = function(pitch) return geometry.noteValue2GridRowOffset(pitch, true) end
    modules.grid.findNoteAt = function(step, row, column)
        for _, entry in pairs(modules.grid.noteData) do
            if entry.step == step and entry.column == column and modules.grid.noteRowForIndex(entry.note) == row then
                return entry
            end
        end
    end
    local redrawn
    modules.grid.redrawNotes = function(notes) redrawn = #notes end

    for _, case in ipairs({{"select", "right"}, {"select", "left"}, {"pen", "right"}, {"pen", "left"}}) do
        local mode, edge = unpack(case)
        modules.input.setNoteEditMode(mode)
        phrase = sequence(8)
        phrase.visible_note_columns, context.phrase = 2, phrase
        local notes, selected = {}, {}
        for column, pitch in ipairs({60, 55}) do
            local left = note(column, 2, pitch, 0)
            local right = note(column, 5, column == 1 and pitch or 50, column - 1)
            left.len, left.dly, left.end_dly, left.noteoff = 3, 0, 0, false
            right.len, right.dly, right.end_dly = 3, 0, 0
            left.idx, right.idx = "left" .. column, "right" .. column
            pattern.writeNote(song, left)
            right.noteoff = pattern.writeNote(song, right)
            notes[left.idx], notes[right.idx] = left, right
            selected[#selected + 1] = left
            if column == 1 or edge == "right" then selected[#selected + 1] = right end
        end
        local anchorId = edge == "right" and "left2" or "right1"
        views[anchorId] = {origin = {x = edge == "right" and 16 or 64}, width = 48}
        modules.grid.noteData, modules.selection.noteSelection = notes, selected
        local downX, dragX = edge == "right" and 63 or 65, edge == "right" and 79 or 49
        local before, pitch = #audio, notes[anchorId].note
        mouseEvent("down", downX, 75, {{id = anchorId}})
        assertAudioSince(before, "on:" .. pitch)
        assert(key("lshift", "shift", "pressed"))
        assert(views.canvas_selection.visible and views.canvas_selection.origin.x == 64)
        mouseEvent("drag", dragX, 75, nil, {shift = true})
        local seam = edge == "right" and 6 or 4
        assert(notes.left1.line == 2 and notes.left1.len == seam - 2)
        assert(notes.right1.line == seam and notes.right1.line + notes.right1.len == 8)
        assert(phrase:line(seam):note_column(1).note_value == 60 and phrase:line(5):note_column(1).is_empty)
        assert(notes.right2.line == (edge == "right" and seam or 5))
        assert(notes.left2.len == seam - 2)
        assert(phrase:line(seam):note_column(2).note_value == (edge == "right" and 50 or 120))
        if edge == "left" then assert(phrase:line(5):note_column(2).note_value == 50) end
        assert(redrawn == (edge == "right" and 4 or 3))
        assert(#modules.selection.noteSelection == (edge == "right" and 4 or 3))
        assert(views.canvas_selection.visible and views.canvas_selection.origin.x == (seam - 1) * 16)
        assert(key("lshift", "", "released"))
        assert(not views.canvas_selection.visible and notes.right1.line == seam and notes.left1.len == seam - 2)
        mouseEvent("drag", dragX, 75)
        assert(notes.right1.line == seam and notes.left1.len == seam - 2)
        mouseEvent("up", dragX, 75)
        assertAudioSince(before, "on:" .. pitch, "off:" .. pitch)
        assert(not modules.mouse.xypadpos.adjacentResize)
    end
    modules.input.setNoteEditMode("select")

    -- Shift can latch onto a boundary reached through an ordinary resize in the same gesture.
    phrase = sequence(8)
    context.phrase = phrase
    local left, right = note(1, 2, 60, 0), note(1, 5, 60, 0)
    left.idx, left.dly, left.end_dly = "left1", 0, 0
    right.idx, right.len, right.dly, right.end_dly = "right1", 2, 0, 0
    left.noteoff = pattern.writeNote(song, left)
    right.noteoff = pattern.writeNote(song, right)
    modules.grid.noteData, modules.selection.noteSelection = {left1 = left, right1 = right}, {left, right}
    views.left1 = {origin = {x = 16}, width = 32}
    mouseEvent("down", 47, 75, {{id = "left1"}})
    mouseEvent("drag", 48, 75)
    mouseEvent("drag", 64, 75)
    assert(left.len == 3 and right.line == 5 and not views.canvas_selection.visible)
    -- Renoise keeps the numeric and string volume properties in sync.
    local oldTail = phrase:line(6):note_column(1)
    assert(oldTail.volume_value == 255)
    oldTail.volume_string = ".."
    assert(key("lshift", "shift", "pressed") and views.canvas_selection.visible)
    mouseEvent("drag", 80, 75, nil, {shift = true})
    assert(left.len == 4 and right.line == 6 and #modules.selection.noteSelection == 2)
    mouseEvent("up", 80, 75)
    assert(key("lshift", "", "released") and not views.canvas_selection.visible)

    modules.session.editDraggedNotes = originalEdit
    prefs.resizeNotesFromLeftEdge = originalLeftResize
    views.first, views.second = originalFirst, originalSecond
    phrase, context.phrase = originalPhrase, originalPhrase
    modules.grid.noteData, modules.selection.noteSelection = originalNotes, {}
end

do
    for _, mode in ipairs({"select", "pen"}) do
        modules.input.setNoteEditMode(mode)
        local before = #audio
        mouseEvent("down", 10, 63, {{id = "first"}})
        assertAudioSince(before, "on:61")
        mouseEvent("up", 10, 63)
        assertAudioSince(before, "on:61", "off:61")
    end
    modules.input.setNoteEditMode("select")
    song.transport.octave = 5
    local before = #audio
    assert(key("z", "", "pressed", 0))
    mouseEvent("down", 10, 63, {{id = "first"}})
    mouseEvent("up", 10, 63)
    assertAudioSince(before, "on:60", "on:61", "off:61")
    assert(key("z", "", "released", 0))
    assertAudioSince(before, "on:60", "on:61", "off:61", "off:60")

    before = #audio
    mouseEvent("down", 10, 63, {{id = "first"}})
    modules.input.setNoteEditMode("pen")
    assertAudioSince(before, "on:61", "off:61")
    mouseEvent("up", 10, 63)
    assertAudioSince(before, "on:61", "off:61")
    modules.input.setNoteEditMode("select")
end

mouseEvent("down", 10, 63, {{id = "canvas_selection"}, {id = "first"}})
assert(#modules.selection.noteSelection == 1 and modules.selection.noteSelection[1] == first)
mouseEvent("up", 10, 63)
mouseEvent("down", 53, 46, {{id = "canvas"}, {id = "second"}}, {shift = true})
assert(#modules.selection.noteSelection == 2)
mouseEvent("up", 53, 46)
mouseEvent("down", 10, 63, {{id = "first"}}, {control = true})
mouseEvent("up", 10, 63)
assert(#modules.selection.noteSelection == 1 and modules.selection.noteSelection[1] == second)
mouseEvent("down", 2, 73)
mouseEvent("drag", 65, 35)
assert(#modules.selection.noteSelection == 2)
mouseEvent("up", 65, 35)
assert(not views.canvas_selection.visible)

-- Ctrl-drag can start over a note. Apply the selection on drag and keep it when Ctrl is released first.
assert(key("esc"))
mouseEvent("down", 10, 63, {{id = "first"}}, {control = true})
mouseEvent("drag", 65, 35, nil, {control = true})
assert(views.canvas_selection.visible and #modules.selection.noteSelection == 2)
mouseEvent("up", 65, 35)
assert(not views.canvas_selection.visible and #modules.selection.noteSelection == 2)

-- macOS can report physical Ctrl as meta, with right button flags and no button on the drag event.
assert(key("esc") and key("f1"))
mouseEvent("down", 2, 73, nil, {meta = true}, "right")
modules.mouse.handleMouse({
    type = "drag", position = {x = 65, y = 35}, button_flags = {right = true},
    hover_views = {}, modifier_flags = {meta = true},
})
assert(views.canvas_selection.visible and #modules.selection.noteSelection == 2)
mouseEvent("up", 65, 35, nil, nil, "right")
assert(not views.canvas_selection.visible and phrase:line(1):note_column(1).note_value == 61)
-- A physical Control modifier can also travel with a left-button event.
assert(key("esc"))
mouseEvent("down", 10, 63, {{id = "first"}}, {meta = true})
mouseEvent("drag", 65, 35, nil, {meta = true})
assert(views.canvas_selection.visible and #modules.selection.noteSelection == 2)
mouseEvent("up", 65, 35)

-- The host state can be the only indication that Control was held on mouse-down.
assert(key("esc"))
modules.host.app.key_modifier_states = {control = "pressed"}
modules.mouse.handleMouse({
    type = "down", position = {x = 2, y = 73}, button_flags = {left = true},
    hover_views = {}, modifier_flags = {},
})
modules.host.app.key_modifier_states.control = "released"
mouseEvent("drag", 65, 35)
assert(views.canvas_selection.visible and #modules.selection.noteSelection == 2)
mouseEvent("up", 65, 35)

assert(key("f2"))

local function selectAllWithFlags(flags, modifiers)
    return modules.input.handleKeyEvent({name = "a", state = "pressed", modifier_flags = flags, modifiers = modifiers})
end
for _, flags in ipairs({{meta = true}, {super = true}, {control = true}}) do
    assert(key("esc"))
    assert(selectAllWithFlags(flags))
    assert(#modules.selection.noteSelection == 2)
end
assert(key("esc"))
assert(key("a", "meta") and #modules.selection.noteSelection == 2)
assert(key("esc"))
assert(selectAllWithFlags({}, "control") and #modules.selection.noteSelection == 2)
assert(key("esc"))
modules.host.app.key_modifier_flags = {meta = true}
assert(selectAllWithFlags({}, "") and #modules.selection.noteSelection == 2)
assert(key("esc"))
modules.host.app.key_modifier_flags = {meta = true, shift = true}
assert(modules.input.handleKeyEvent({
    name = "lmeta", state = "pressed", modifier_flags = {meta = true, shift = true}, modifiers = "control",
}) == false)
assert(views.key_state.text == "CONTROL + LMETA")
assert(selectAllWithFlags({meta = true, shift = true}, "control") and #modules.selection.noteSelection == 2)
assert(key("esc"))
assert(selectAllWithFlags({meta = true}, "") and #modules.selection.noteSelection == 2)
assert(key("esc"))
selectAllWithFlags({meta = true}, "shift + control")
assert(#modules.selection.noteSelection == 0)
modules.host.app.key_modifier_flags = nil
for _, flags in ipairs({{meta = true, shift = true}, {meta = true, alt = true}}) do
    assert(key("esc"))
    selectAllWithFlags(flags)
    assert(#modules.selection.noteSelection == 0)
end
local swapCtrlAlt = modules.settings.preferences.swapCtrlAlt
swapCtrlAlt.value = true
-- The scroll-wheel path applies only the wheel event's explicit Control/Alt flags.
modules.input.updateModifiers({meta = true})
assert(not modules.input.modifier.keyAlt)
selectAllWithFlags({meta = true})
assert(#modules.selection.noteSelection == 0)
assert(selectAllWithFlags({alt = true}) and #modules.selection.noteSelection == 2)
swapCtrlAlt.value = false

assert(key("esc"))
assert(#modules.selection.noteSelection == 0)
assert(key("a", "command"))
assert(#modules.selection.noteSelection == 2)
assert(key("c", "command") and #editor.clipboard == 2)
assert(key("up"))
assert(phrase:line(1):note_column(1).note_value == 62 and phrase:line(4):note_column(1).note_value == 64)
assert(key("right", "control"))
assert(first.len == 3 and second.len == 3)
assert(key("right", "shift + control"))
assert(key("right", "shift + control", "released"))
assert(phrase.delay_column_visible and not songData.delay_column_visible)
assert(key("del"))
assert(phrase:line(1):note_column(1).note_value >= 120 and phrase:line(4):note_column(1).note_value >= 120)
assert(key("f1") and modules.input.penMode)
assert(key("f3") and modules.input.audioPreviewMode)
assert(key("f2") and not modules.input.audioPreviewMode)

-- Chord preview uses the startup preset and releases the pitches from key-down.
do
    local input, stamping = modules.input, modules.chordStamping
    assert(stamping.chordPainterForceInScale and table.concat(stamping.chordPainter, ",") == "0,4,7")
    local held = {}
    local previousHold = modules.preview.holdPianoKey
    modules.preview.holdPianoKey = function(_, pitch)
        assert(not held[pitch])
        held[pitch] = true
        return function() held[pitch] = nil end
    end
    song.transport.octave = 5
    prefs.useChordStampingForNotePreview.value = true
    input.setPenSubmode("normal")
    assert(key("z", "", "pressed", 0) and held[60] and not held[64])
    assert(key("z", "", "released", 0) and not next(held))
    input.setPenSubmode("chord")
    assert(key("f2") and key("f1") and input.isChordPenMode())
    assert(key("z", "", "pressed", 0) and held[60] and held[64] and held[67])
    input.setPenSubmode("normal")
    assert(key("x", "", "pressed", 4) and held[64])
    assert(key("z", "", "released", 0) and not held[60] and held[64] and not held[67])
    assert(key("x", "", "released", 4) and not next(held))
    prefs.useChordStampingForNotePreview.value = false
    modules.preview.holdPianoKey = previousHold
    input.setNoteEditMode("select")
end

-- A held keyboard note and the right arrow enter a note at the Phrase cursor.
context.editLine = 2
song.transport.octave = 5
assert(key("z", "", "pressed", 0))
assert(key("right"))
assert(phrase:line(2):note_column(1).note_value == 60 and context.editLine == 3)
assert(key("z", "", "released", 0))
assert(next(modules.timeline.notesPlaying) == nil)
assert(song.transport.edit_mode and song.transport.follow_player)
assert(songData:line(2):note_column(1).note_value == 121)

do
    local previousPhrase, previousSelection = phrase, modules.selection.noteSelection
    phrase = sequence(8)
    context.phrase = phrase
    local scale = modules.scale
    scale.currentScale, scale.currentScaleOffset = modules.music.instrumentScales["Blues Major"], 1
    local middle, top = note(1, 2, 64, 0), note(1, 5, 117, 0)
    pattern.writeNote(song, middle)
    pattern.writeNote(song, top)
    modules.selection.noteSelection = {middle}
    assert(action("semiinscaleup_selected_notes") and phrase:line(2):note_column(1).note_value == 67)
    assert(action("semiinscaledown_selected_notes") and phrase:line(2):note_column(1).note_value == 64)
    modules.selection.noteSelection = {middle, top}
    assert(not action("semiinscaleup_selected_notes"))
    assert(middle.note == 64 and top.note == 117 and phrase:line(2):note_column(1).note_value == 64)
    assert(phrase:line(5):note_column(1).note_value == 117)

    local heldPitch
    local previousHold = modules.preview.holdPianoKey
    modules.preview.holdPianoKey = function(_, pitch)
        heldPitch = pitch
        return function() heldPitch = nil end
    end
    prefs.restrictNotesToScale.value = true
    assert(key("z", "", "pressed", 6) and heldPitch == 64)
    assert(key("z", "", "released", 6) and heldPitch == nil)
    modules.input.midiInCallback({0x90, 66, 100})
    assert(heldPitch == 64)
    modules.input.midiInCallback({0x80, 66, 0})
    assert(heldPitch == nil)
    prefs.restrictNotesToScale.value = false
    modules.preview.holdPianoKey = previousHold
    modules.chordStamping.chordPainterForceInScale = true
    assert(editor.modifyNoteValueChord(66) == 64 and editor.modifyNoteValueChord(66, 64) == 67)
    modules.chordStamping.chordPainterForceInScale = false
    scale.currentScale = nil
    phrase, context.phrase = previousPhrase, previousPhrase
    modules.selection.noteSelection = previousSelection
end

-- Dragging and right-click erasing use the selected phrase even when note buttons are overlaid.
local dragged = pattern.readPatternNotes(song, 0, {})[1]
dragged.idx, dragged.end_vel = "dragged", 255
modules.grid.noteData = {dragged = dragged}
views.dragged = {origin = {x = 16}, width = 16}
modules.grid.redrawNotes = function() end
modules.grid.startDragMeasurement = function() end
modules.session.editDraggedNotes = function(edit, ...) return edit(...) end
prefs.setVelocityWhenDrawingNotes = {value = false}
mouseEvent("down", 19, 75, {{id = "canvas"}, {id = "dragged"}})
mouseEvent("drag", 20, 75)
mouseEvent("drag", 37, 75)
mouseEvent("up", 37, 75)
assert(dragged.line == 3 and phrase:line(3):note_column(1).note_value == 60)
assert(key("f1"))
mouseEvent("down", 37, 75, {{id = "canvas"}, {id = "dragged"}}, nil, "right")
assert(phrase:line(3):note_column(1).note_value >= 120)
mouseEvent("up", 37, 75, nil, nil, "right")
assert(songData:line(3):note_column(1).note_value == 121)

-- Find empty grid space by coordinates and draw with the same pen handler.
modules.grid.noteData = {}
modules.grid.reindexNotes = function(notes)
    for _, value in ipairs(notes) do modules.grid.noteData[value.idx] = value end
end
modules.grid.noteKey = function(step, row, column) return step .. "_" .. row .. "_" .. column end
modules.grid.noteRowForIndex = function(pitch) return geometry.noteValue2GridRowOffset(pitch, true) or -120 end
prefs.resetNoteSizeOnNoteDraw = {value = true}
context.phrase.instrument_column_visible = false
local beforeDrawing = #audio
mouseEvent("down", 50, 64)
assert(phrase:line(4):note_column(1).note_value == 61)
assert(#modules.selection.noteSelection == 1)
assertAudioSince(beforeDrawing, "on:61")
prefs.setVelocityWhenDrawingNotes.value = true
mouseEvent("drag", 50, 64)
mouseEvent("drag", 82, 64)
assert(modules.mouse.xypadpos.scaling)
local drawn = modules.selection.noteSelection[1]
local originalVelocity = drawn.vel
modules.mouse.xypadpos.lastmousepreviewtime = os.clock()
mouseEvent("drag", 82, 72)
assert(drawn.vel ~= originalVelocity)
assertAudioSince(beforeDrawing, "on:61")
modules.mouse.xypadpos.lastmousepreviewtime = -math.huge
mouseEvent("drag", 82, 76)
assertAudioSince(beforeDrawing, "on:61", "off:61", "on:61")
assert(audio[#audio].velocity == math.min(drawn.vel, 127) / 127)
mouseEvent("up", 82, 76)
assertAudioSince(beforeDrawing, "on:61", "off:61", "on:61", "off:61")
prefs.setVelocityWhenDrawingNotes.value = false

-- Both targets route pen strokes through the same chord settings.
do
    local previousPhrase, previousNotes = phrase, modules.grid.noteData
    local previousSelection = modules.selection.noteSelection
    local host, input, stamping = modules.host, modules.input, modules.chordStamping
    local isPhraseMode, noteTarget = host.isPhraseMode, host.noteTarget
    local previousChord, previousLimit = stamping.chordPainter, stamping.chordPainterUpperNoteLimit
    prefs.sortNewNotesMode = {value = 1}
    prefs.dragNewNoteMode = {value = 1}
    song.instruments = {}
    modules.controls.currentInstrument = 0

    local function useEmptyTarget(inPhrase)
        local data = sequence(8)
        data.visible_note_columns, data.max_note_columns = 2, 2
        host.isPhraseMode = function() return inPhrase end
        if inPhrase then
            phrase, context.phrase, host.phraseContext = data, data, context
            host.noteTarget = noteTarget
        else
            host.phraseContext = nil
            song.selected_pattern, song.selected_pattern_track, song.selected_track = data, data, data
            host.noteTarget = function() return targets.forSong(song) end
        end
        modules.grid.noteData = {}
        return data
    end

    for _, inPhrase in ipairs({true, false}) do
        stamping.chordPainter, stamping.chordPainterUpperNoteLimit = {0, 4}, 61
        prefs.dragNewNoteMode.value = 1
        input.setPenSubmode("normal")
        input.setNoteEditMode(inPhrase and "select" or "preview")
        input.pressPenButton()
        assert(input.penMode and not input.audioPreviewMode and not input.isChordPenMode())
        for _, submode in ipairs({"normal", "brush", "chord"}) do
            local data = useEmptyTarget(inPhrase)
            assert(input.isBrushPenMode() == (submode == "brush"))
            assert(input.isChordPenMode() == (submode == "chord"))
            if submode == "brush" then
                local controls = modules.controls
                local selection = modules.selection.noteSelection
                local selectedNote, selectionSize = selection[1], #selection
                local length = controls.currentNoteLength
                local oldUndo = song.describe_undo
                local oldPause = modules.session.pauseFollowPlayerWhileEditing
                local undoCount = 0
                song.describe_undo = function() undoCount = undoCount + 1 end
                modules.session.pauseFollowPlayerWhileEditing = function() end
                controls.currentNoteLength = 1
                mouseEvent("down", 50, 64, {{id = "canvas"}})
                assert(data:line(4):note_column(1).note_value == 61)
                mouseEvent("drag", 200, -30)
                for line = 4, 8 do assert(data:line(line):note_column(1).note_value == 61) end
                mouseEvent("drag", 10, 64)
                assert(data:line(4):note_column(1).note_value == 61)
                assert(data:line(5):note_column(1).note_value == 120)
                assert(data:line(6):note_column(1).note_value == 121)
                mouseEvent("drag", 82, 90)
                assert(data:line(6):note_column(1).note_value == 61)
                mouseEvent("up", 82, 90)
                assert(not modules.mouse.xypadpos.brushPress)
                assert(modules.selection.noteSelection == selection and undoCount == 1)
                assert(#selection == selectionSize and selection[1] == selectedNote)
                assert(data:line(7):note_column(1).note_value == 120)
                controls.currentNoteLength, song.describe_undo = length, oldUndo
                modules.session.pauseFollowPlayerWhileEditing = oldPause
            else
                mouseEvent("down", 50, 64, {{id = "canvas"}})
                mouseEvent("up", 50, 64)
                assert(data:line(4):note_column(1).note_value == 61,
                    tostring(inPhrase) .. " " .. submode .. " " .. data:line(4):note_column(1).note_value)
                assert(data:line(4):note_column(2).note_value == (submode == "chord" and 53 or 121))
            end
            input.pressPenButton()
        end
        assert(input.penMode and not input.isChordPenMode())

        prefs.dragNewNoteMode.value = 2
        prefs.setVelocityWhenDrawingNotes.value = true
        local controls = modules.controls
        local savedLength, savedVelocity = controls.currentNoteLength, controls.currentNoteVelocity
        local savedPause = modules.session.pauseFollowPlayerWhileEditing
        modules.session.pauseFollowPlayerWhileEditing = function() end
        stamping.chordPainter, stamping.chordPainterUpperNoteLimit = {0, 2}, 72
        for _, submode in ipairs({"normal", "chord"}) do
            local data = useEmptyTarget(inPhrase)
            input.setPenSubmode(submode)
            controls.currentNoteLength, controls.currentNoteVelocity = 2, 64
            local canvas = {{id = "canvas"}}
            mouseEvent("down", 18, 64, canvas)
            mouseEvent("up", 18, 64)
            assert(data:line(2):note_column(1).note_value == 61 and data:line(4):note_column(1).note_value == 120)

            data = useEmptyTarget(inPhrase)
            mouseEvent("down", 18, 64, canvas)
            mouseEvent("drag", 50, 64) -- A first drag event already moves from the original click.
            assert(data:line(2):note_column(1).note_value == 121)
            assert(data:line(4):note_column(1).note_value == 61)
            mouseEvent("drag", 50, 54)
            mouseEvent("up", 50, 54)
            assert(data:line(4):note_column(1).note_value == 62)
            assert(data:line(4):note_column(1).volume_string == "40")
            assert(data:line(6):note_column(1).note_value == 120)
            assert(data:line(4):note_column(2).note_value == (submode == "chord" and 64 or 121))
            for _, moved in ipairs(modules.selection.noteSelection) do assert(moved.len == 2 and moved.vel == 64) end

            local allocate = pattern.returnColumnWhenEnoughSpaceForNote
            pattern.returnColumnWhenEnoughSpaceForNote = function() end
            local selectedNote = modules.selection.noteSelection[1]
            mouseEvent("down", 18, 64, canvas)
            mouseEvent("drag", 98, 54)
            mouseEvent("up", 98, 54)
            assert(data:line(4):note_column(1).note_value == 62)
            assert(modules.selection.noteSelection[1] == selectedNote and selectedNote.line == 4)
            pattern.returnColumnWhenEnoughSpaceForNote = allocate
        end
        prefs.setVelocityWhenDrawingNotes.value = false
        controls.currentNoteLength, controls.currentNoteVelocity = savedLength, savedVelocity
        modules.session.pauseFollowPlayerWhileEditing = savedPause
    end

    stamping.chordPainter, stamping.chordPainterUpperNoteLimit = previousChord, previousLimit
    host.isPhraseMode, host.noteTarget, host.phraseContext = isPhraseMode, noteTarget, context
    song.selected_pattern, song.selected_pattern_track, song.selected_track = songData, songData, songData
    song.transport.edit_mode = true
    phrase, context.phrase = previousPhrase, previousPhrase
    modules.grid.noteData, modules.selection.noteSelection = previousNotes, previousSelection
    prefs.dragNewNoteMode.value = 1
    input.setPenSubmode("normal")
end

do
    local data = sequence(12)
    data.visible_note_columns, data.delay_column_visible = 2, true
    local target = targets.forPhrase(song, instrument, data)
    local brush = modules.noteBrush
    local settings = {
        pitch = 60, length = 2, delay = 0x20, endDelay = 0x60,
        velocity = 64, endVelocity = 255, pan = 255, instrument = 3,
    }
    data:line(7):note_column(2).note_value = 60
    data:line(8):note_column(2).note_value = 120
    local stroke = assert(brush.start(song, target, 2, settings, function() end))
    local changed = brush.update(stroke, 12)
    assert(changed)
    assert(#stroke.notes == 2, "Stop at an existing note of the same pitch")
    assert(data:line(2):note_column(1).delay_string == "20")
    assert(data:line(4):note_column(1).note_value == 120)
    assert(data:line(4):note_column(1).delay_string == "60")
    assert(data:line(4):note_column(2).note_value == 60)
    assert(data:line(4):note_column(2).delay_string == "60")
    assert(data:line(4):note_column(2).instrument_value == 3)
    changed = brush.update(stroke, 1)
    assert(changed)
    assert(data:line(4):note_column(2).is_empty)
    assert(data:line(4):note_column(1).delay_string == "60")
    assert(data:line(7):note_column(2).note_value == 60 and data:line(8):note_column(2).note_value == 120)

    -- An edit received while the brush is held keeps ownership of its cell.
    changed = brush.update(stroke, 5)
    assert(changed and #stroke.notes == 2)
    data:line(4):note_column(2).instrument_value = 5
    local active
    changed, active = brush.update(stroke, 1)
    assert(not changed and not active and data:line(4):note_column(2).instrument_value == 5)
end

-- A folded drag moves each selected note by the same number of folded rows.
phrase = sequence(8)
context.phrase = phrase
assert(geometry.setFoldClasses({[0] = true, [4] = true}))
geometry.noteOffset = 10
local foldedC, foldedE = note(1, 2, 60, 0), note(1, 5, 64, 0)
foldedC.idx, foldedE.idx = "first", "second"
foldedC.dly, foldedC.end_dly, foldedE.dly, foldedE.end_dly = 0, 0, 0, 0
pattern.writeNote(song, foldedC)
pattern.writeNote(song, foldedE)
modules.grid.noteData = {first = foldedC, second = foldedE}
modules.selection.noteSelection = {foldedC, foldedE}
views.first.origin.x, views.second.origin.x = 16, 64
assert(key("f2"))
modules.preview.stopPhraseNotePreviews()
local beforeMove = #audio
mouseEvent("down", 19, 75, {{id = "first"}})
mouseEvent("drag", 19, 75)
mouseEvent("drag", 19, 65)
assertAudioSince(beforeMove, "on:60", "off:60", "on:72", "on:64")
assert(phrase:line(2):note_column(1).note_value == 64 and phrase:line(5):note_column(1).note_value == 72)
mouseEvent("drag", 19, 55)
assert(phrase:line(2):note_column(1).note_value == 72 and phrase:line(5):note_column(1).note_value == 76)
mouseEvent("drag", 19, 75)
mouseEvent("up", 19, 75)
assert(phrase:line(2):note_column(1).note_value == 60 and phrase:line(5):note_column(1).note_value == 64)
local revealedPitch
modules.grid.revealNotePitch = function(pitch) revealedPitch = pitch end
assert(key("up"))
assert(phrase:line(2):note_column(1).note_value == 64 and phrase:line(5):note_column(1).note_value == 72)
assert(revealedPitch == 64)
assert(key("down"))
assert(phrase:line(2):note_column(1).note_value == 60 and phrase:line(5):note_column(1).note_value == 64)
assert(key("up", "shift") and key("up", "shift", "released"))
assert(phrase:line(2):note_column(1).note_value == 72 and phrase:line(5):note_column(1).note_value == 76)

foldedE.note = 112
phrase:line(5):note_column(1).note_value = foldedE.note
revealedPitch = nil
assert(key("up"))
assert(phrase:line(2):note_column(1).note_value == 72 and phrase:line(5):note_column(1).note_value == 112)
assert(revealedPitch == nil)
foldedE.note = 116
phrase:line(5):note_column(1).note_value = foldedE.note
modules.preview.stopPhraseNotePreviews()
beforeMove = #audio
mouseEvent("down", 19, 75, {{id = "first"}})
mouseEvent("drag", 19, 75)
mouseEvent("drag", 19, 65)
assert(phrase:line(2):note_column(1).note_value == 72 and phrase:line(5):note_column(1).note_value == 116)
assertAudioSince(beforeMove, "on:72")
mouseEvent("up", 19, 65)
assertAudioSince(beforeMove, "on:72", "off:72")

-- A short folded keyboard starts at the top and the blank rows cannot receive notes.
geometry.gridHeight, geometry.noteOffset = 24, 0
views.pianorollColumns.height = 240
assert(key("f1"))
mouseEvent("down", 98, 200, {{id = "canvas"}})
mouseEvent("up", 98, 200)
assert(phrase:line(7):note_column(1).note_value >= 120)
mouseEvent("down", 98, 5)
mouseEvent("up", 98, 5)
assert(phrase:line(7):note_column(1).note_value == 112)

-- A duplicate drag with no destination column must never turn into a move.
assert(geometry.setFoldClasses(nil))
geometry.gridHeight, geometry.noteOffset = 8, 60
views.pianorollColumns.height = 80
phrase = sequence(8)
context.phrase = phrase
local original = note(1, 2, 60, 0)
original.idx, original.dly, original.end_dly = "first", 0, 0
pattern.writeNote(song, original)
modules.grid.noteData = {first = original}
modules.selection.noteSelection = {original}
prefs.addNoteColumnsIfNeeded.value = false
assert(key("f2"))
mouseEvent("down", 19, 75, {{id = "first"}}, {shift = true})
mouseEvent("drag", 20, 75, nil, {shift = true})
mouseEvent("drag", 37, 75, nil, {shift = true})
assert(modules.mouse.xypadpos.duplicateFailed)
mouseEvent("drag", 54, 65)
mouseEvent("up", 54, 65)
assert(phrase:line(2):note_column(1).note_value == 60 and phrase:line(4):note_column(1).note_value >= 120)
assert(original.line == 2 and original.note == 60 and modules.selection.noteSelection[1] == original)

local duplicateBlocker = note(1, 4, 67, 0)
duplicateBlocker.dly, duplicateBlocker.end_dly = 0, 0
pattern.writeNote(song, duplicateBlocker)
assert(not action("duplicate_selected_notes"))
assert(modules.selection.noteSelection[1] == original)

-- A small left-edge Alt-drag crosses a line without moving Note-Off, then stays in resize mode.
prefs.resizeNotesFromLeftEdge, prefs.snapToGridSize = {value = false}, {value = 0}
prefs.addNoteColumnsIfNeeded.value = true
phrase.delay_column_visible = true
local delayed = note(1, 6, 60, 0)
delayed.idx = "first"
pattern.writeNote(song, delayed)
modules.grid.noteData = {first = delayed}
views.first.origin.x, views.first.width = 81, 32
local hoverNote = {{id = "first"}}
mouseEvent("move", 82, 75, hoverNote)
assert(views.pianorollColumns.cursor == "move")
mouseEvent("move", 112, 75, hoverNote)
assert(views.pianorollColumns.cursor == "resize_horizontal")
prefs.resizeNotesFromLeftEdge.value = true
local findNoteByButtonId = modules.grid.findNoteByButtonId
modules.grid.findNoteByButtonId = function() return delayed, true end
mouseEvent("move", 82, 75, hoverNote)
assert(views.pianorollColumns.cursor == "move")
modules.grid.findNoteByButtonId = findNoteByButtonId
views.first.width = 6
mouseEvent("move", 84, 75, hoverNote)
assert(views.pianorollColumns.cursor == "move")
mouseEvent("move", 86, 75, hoverNote)
assert(views.pianorollColumns.cursor == "resize_horizontal")
delayed.step = 0
mouseEvent("move", 82, 75, hoverNote)
assert(views.pianorollColumns.cursor == "move")
delayed.step, views.first.origin.x, views.first.width = 7, 96, 32
mouseEvent("move", 127, 75, hoverNote)
assert(views.pianorollColumns.cursor == "move", "A clipped delayed end must not offer a resize grip")
mouseEvent("move", 97, 75, hoverNote)
assert(views.pianorollColumns.cursor == "resize_horizontal")
views.first.origin.x = 81
delayed.step, views.first.width = 6, 32
modules.grid.startDragMeasurement = function() end
local redrawn
modules.grid.redrawNotes = function(notes) redrawn = notes[1] end
modules.session.editDraggedNotes = function(edit, ...) return edit(...) end
prefs.dragNewNoteMode.value = 2
assert(key("f1"))
mouseEvent("down", 82, 75, hoverNote, {alt = true})
mouseEvent("drag", 82, 75, nil, {alt = true})
assert(delayed.line == 6 and delayed.dly == 16 and delayed.note == 60 and redrawn == nil)
mouseEvent("drag", 78, 75, nil, {alt = true})
assert(redrawn == delayed and delayed.line == 5 and delayed.dly == 208 and delayed.len == 3)
local delayedOff = phrase:line(8):note_column(delayed.column)
assert(delayedOff.note_value == 120 and delayedOff.delay_string == "20")
mouseEvent("drag", 78, 64, nil, {alt = true})
assert(delayed.note == 60 and views.pianorollColumns.cursor == "resize_horizontal")
mouseEvent("up", 78, 64, nil, {alt = true})
assert(not modules.mouse.xypadpos.leftResize)
prefs.dragNewNoteMode.value = 1
assert(key("f2"))

-- A vertical left-edge drag moves the note in either direction without changing its length or delays.
do
    local originalPhrase = phrase
    local originalNotes, originalSelection = modules.grid.noteData, modules.selection.noteSelection
    for _, direction in ipairs({-1, 1}) do
        phrase = sequence(8)
        phrase.delay_column_visible, context.phrase = true, phrase
        local dragged = note(1, 4, 64, 0)
        dragged.idx = "first"
        pattern.writeNote(song, dragged)
        modules.grid.noteData, modules.selection.noteSelection = {first = dragged}, {dragged}
        views.first.origin.x, views.first.width = 49, 32
        local y = 35 - 11 * direction
        mouseEvent("down", 50, 35, hoverNote)
        mouseEvent("drag", 50, y)
        assert(views.pianorollColumns.cursor == "move" and dragged.note == 64 + direction and dragged.line == 4)
        mouseEvent("drag", 66, y)
        assert(dragged.line == 5 and dragged.len == 2 and dragged.dly == 16 and dragged.end_dly == 32)
        assert(phrase:line(5):note_column(dragged.column).note_value == 64 + direction)
        mouseEvent("up", 66, y)
    end
    phrase, context.phrase = originalPhrase, originalPhrase
    modules.grid.noteData, modules.selection.noteSelection = originalNotes, originalSelection
end

-- A stationary pointer outside the grid scrolls one step per timer tick.
local scrollTimer
modules.host.tool = {
    add_timer = function(_, callback, interval)
        assert(not scrollTimer and interval == 50)
        scrollTimer = callback
    end,
    remove_timer = function(_, callback)
        assert(callback == scrollTimer)
        scrollTimer = nil
    end,
}
local dialog = modules.dialog
dialog.windowObj = {visible = true}
dialog.stepSlider = {min = 0, max = 24, pagestep = 8, value = 4}
dialog.noteSlider = {min = 0, max = 120, pagestep = 8, value = 52}
dialog.setScrollbarValue = function(value, slider)
    slider.value = geometry.clamp(value, slider.min, slider.max - slider.pagestep)
    geometry.stepOffset = dialog.stepSlider.value
    geometry.noteOffset = dialog.noteSlider.max - dialog.noteSlider.pagestep - dialog.noteSlider.value
end
prefs.resizeNotesFromLeftEdge.value = false
prefs.gridXZoom.value = 1
local redrawsAfterScroll = 0
modules.grid.fillPianoRoll = function() redrawsAfterScroll = redrawsAfterScroll + 1 end
local phraseBeforeScrollTests = phrase
for _, edge in ipairs({
    {line = 9, pitch = 67, x = 70, y = 5, outsideX = 70, outsideY = -40, lines = 0, rows = 1},
    {line = 9, pitch = 60, x = 70, y = 75, outsideX = 70, outsideY = 120, lines = 0, rows = -1},
    {line = 5, pitch = 64, x = 6, y = 35, outsideX = -40, outsideY = 35, lines = -1, rows = 0},
    {line = 22, pitch = 64, x = 118, y = 35, outsideX = 170, outsideY = 35, start = 14, lines = 1, rows = 0},
}) do
    local start = edge.start or 4
    dialog.setScrollbarValue(start, dialog.stepSlider)
    dialog.setScrollbarValue(52, dialog.noteSlider)
    phrase = sequence(24)
    context.phrase = phrase
    local draggedNote = note(1, edge.line, edge.pitch, 0)
    draggedNote.idx = "first"
    draggedNote.step = edge.line - geometry.stepOffset
    draggedNote.len, draggedNote.dly, draggedNote.end_dly = 1, 0, 0
    pattern.writeNote(song, draggedNote)
    modules.grid.noteData = {first = draggedNote}
    modules.selection.noteSelection = {draggedNote}
    views.first.origin.x, views.first.width = (draggedNote.step - 1) * 16, 16
    mouseEvent("down", edge.x, edge.y, hoverNote)
    mouseEvent("drag", edge.x, edge.y)
    mouseEvent("drag", edge.outsideX, edge.outsideY)
    local timer = assert(scrollTimer)
    mouseEvent("drag", edge.outsideX, edge.outsideY)
    assert(scrollTimer == timer and geometry.stepOffset == start and geometry.noteOffset == 60)
    local previousRedraws = redrawsAfterScroll
    for tick = 1, 2 do
        timer()
        assert(geometry.stepOffset == start + tick * edge.lines)
        assert(geometry.noteOffset == 60 + tick * edge.rows)
        assert(draggedNote.line == edge.line + tick * edge.lines and draggedNote.note == edge.pitch + tick * edge.rows)
        assert(phrase:line(draggedNote.line):note_column(draggedNote.column).note_value == draggedNote.note)
        assert(redrawsAfterScroll == previousRedraws + tick)
    end
    if edge.rows ~= 0 then
        mouseEvent("drag", edge.x, edge.y)
        assert(not scrollTimer)
    elseif edge.lines > 0 then
        assert(not scrollTimer)
    end
    mouseEvent("up", edge.outsideX, edge.outsideY)
    assert(not scrollTimer)
    timer()
    assert(redrawsAfterScroll == previousRedraws + 2)
end
phrase, context.phrase = phraseBeforeScrollTests, phraseBeforeScrollTests

-- Phrase navigation keeps the same fractional timeline anchor and still clicks whole lines.
require("pianoroll.ui.dialog")(modules)
geometry.resetHorizontalViewport()
prefs.gridXZoom.value = 1
geometry.stepOffset = 0
views.timelinemousecontrol = {width = 128}
local function timelineEvent(kind, button, x, y)
    modules.mouse.handleTimelineMouse({type = kind, button = button, position = {x = x, y = y}})
end
for _, button in ipairs({"middle", "left"}) do
    geometry.resetHorizontalViewport()
    prefs.gridXZoom.value = 1
    timelineEvent("down", button, 58, 10)
    timelineEvent("drag", button, 58, 16)
    timelineEvent("up", button, 58, 16)
    local span = geometry.horizontalSpan()
    assert(span < 8 and span > 7 and geometry.stepOffset == 0 and geometry.horizontalPhase > 0)
    assert(math.abs(geometry.xToLine(58, geometry.pixelsPerLine(128)) - 58 / 128 * 8) < 1e-8)
    timelineEvent("down", "left", 58, 16)
    timelineEvent("up", "left", 58, 16)
    assert(context.editLine == 4)
end

-- Locked Phrase Scripts yield mouse and keyboard events without editing.
modules.host.canEditNotes = function() return false end
assert(mouseEvent("down", 10, 63, {{id = "first"}}).type == "down")
assert(not key("del") and phrase:line(2):note_column(1).note_value == 60)

renoise = savedRenoise
