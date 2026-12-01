local modules = {host = {noteTarget = require("pianoroll.note_target").forSong}, pattern = {}, settings = {preferences = {addNoteColumnsIfNeeded = {value = false}}}}
require("pianoroll.pattern")(modules)

local function column(note, instrument, volume, delay)
    return {
        clear = function(self) self.note_value = 121 end,
        delay_value = tonumber(delay or "0", 16),
        note_value = note,
        note_string = tostring(note),
        instrument_value = instrument or 255,
        volume_string = volume or "..",
        panning_string = "..",
        delay_string = delay or "..",
    }
end

local function line(first, second, muted)
    local columns = {first, second, muted or column(121)}
    return {is_empty = false, note_column = function(_, index) return columns[index] end}
end

local lines = {
    line(column(60, 1), column(48, 2, "R3"), column(71, 3)),
    line(column(121, nil, "C4"), column(121)),
    line(column(62, 1, "40", "10"), column(120, nil, nil, "30")),
    line(column(120, nil, nil, "20"), column(65, 2)),
}
local song = {
    transport = {},
    selected_pattern = {number_of_lines = #lines},
    selected_pattern_track = {lines = lines},
    selected_track = {visible_note_columns = 3, column_is_muted = function(_, index) return index == 3 end},
}
local scaleNotes = {}
local notes, count, instruments, firstInstrument =
    modules.pattern.readPatternNotes(song, 1, scaleNotes)
assert(count == 4 and #notes == 4)
assert(instruments[1] == 2 and instruments[2] == 2 and instruments[3] == nil)
assert(firstInstrument == 1)
assert(scaleNotes["1_1"] == 0 and scaleNotes["1_3"] == nil)
assert(notes[1].line == 1 and notes[1].column == 1 and notes[1].step == 0)
assert(notes[1].len == 2 and notes[1].note == 60 and notes[1].noteString == "60")
assert(notes[1].vel == nil and notes[1].end_vel == 0xC4 and notes[1].pan == nil)
assert(notes[1].noteoff == false)
assert(notes[2].len == 1 and notes[2].dly == 0x10 and notes[2].end_dly == 0x20 and notes[2].noteoff)
assert(notes[3].column == 2 and notes[3].vel == 435 and notes[3].end_dly == 0x30 and notes[3].noteoff)
assert(notes[4].line == 4 and notes[4].len == 1 and notes[4].noteoff == false)

local pattern = modules.pattern
local shifted = pattern.readPatternNotes(song, -8, {})
assert(shifted[1].step == 9 and shifted[1].line == 1)
local partial = pattern.readPatternNotes(song, 0, {}, nil, nil, {first = 3, last = 3})
assert(#partial == 2 and partial[1].line == 3 and partial[1].note == 62)
assert(partial[2].line == 1 and partial[2].note == 48 and partial[2].end_dly == 0x30)
function song.selected_pattern_track:line(index)
    return self.lines[index]
end
assert(pattern.returnColumnWhenEnoughSpaceForNote(song, 0, 1, 0, 0) == nil)
assert(pattern.returnColumnWhenEnoughSpaceForNote(song, 4, 2, 0, 0) == nil)

-- Both visible, unmuted columns already contain a note at line 1.
assert(pattern.returnColumnWhenEnoughSpaceForNote(song, 1, 1, 0, 0) == nil)

-- An edit can expand the visible columns and write a delayed Note-Off.
song.selected_track.visible_note_columns = 2
local writtenNote = {
    column = 3, line = 2, len = 2, note = 67,
    vel = 64, end_vel = 196, pan = 32, dly = 16, end_dly = 48, ins = 1,
}
assert(pattern.writeNote(song, writtenNote))
assert(song.selected_track.visible_note_columns == 3)
assert(lines[2]:note_column(3).note_value == 67)
assert(lines[2]:note_column(3).delay_string == "10")
assert(lines[3]:note_column(3).volume_string == "C4")
assert(lines[4]:note_column(3).note_value == 120 and lines[4]:note_column(3).delay_string == "30")
assert(pattern.removeNoteInPattern(song, 3, 2, 2))
assert(lines[3]:note_column(3).note_value == 121 and lines[4]:note_column(3).note_value == 121)

-- Pasting can override the instrument without modifying the clipboard record.
assert(pattern.writeNote(song, writtenNote, 0))
assert(lines[2]:note_column(3).instrument_value == 0 and writtenNote.ins == 1)

-- Writing through the end of the pattern wraps the Note-Off to line 1.
local lastNote = {
    column = 3, line = 4, len = 1, note = 69,
    vel = 64, end_vel = 255, pan = 32, dly = 0, end_dly = 0, ins = 1,
}
lines[1]:note_column(3):clear()
assert(pattern.writeNote(song, lastNote) == false)
assert(lines[1]:note_column(3).note_value == 120)

-- A following note keeps its pitch and delay.
local following = lines[4]:note_column(3)
following.delay_string = "15"
assert(pattern.writeNote(song, writtenNote) == false)
assert(following.note_value == 69 and following.delay_string == "15")
