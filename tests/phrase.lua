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
    pattern = {}, editor = {}, controls = {}, selection = {}, mouse = {xypadpos = {}},
    dialog = {windowObj = {visible = true}},
    grid = {noteData = {}}, colors = {setNoteColor = function() end, setKeyboardKeyColor = function() end},
    input = {}, timeline = {notesPlaying = {}, notesPlayingLine = {}}, scale = {noteInScale = function() return true end},
    chordStamping = {chordPainter = {0}, chordPainterUpperNoteLimit = 119},
    preview = {stopInstrumentNoteIfPlaying = function() end, triggerNoteOfCurrentInstrument = function() end},
    settings = {preferences = {
        addNoteColumnsIfNeeded = {value = true},
        setVelPanDlyLenFromLastNote = {value = false},
    }},
    session = {refreshStates = {}},
    geometry = {gridWidth = 64, clamp = function(value, min, max) return math.max(min, math.min(max, value)) end},
}
require("pianoroll.pattern")(modules)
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

local moving = note(1, 1, 60, 2)
local blocker = note(1, 4, 67, 1)
assert(pattern.writeNote(song, moving))
assert(pattern.writeNote(song, blocker))
local notes = pattern.readPatternNotes(song, 0, function(pitch) return pitch end, {})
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

renoise = savedRenoise
