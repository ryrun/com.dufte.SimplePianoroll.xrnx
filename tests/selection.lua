local notes = {
    {line = 4, step = 4, column = 1, note = 64, len = 1, dly = 0, end_dly = 0},
    {line = 2, step = 2, column = 1, note = 60, len = 1, dly = 0, end_dly = 0},
}
local writes = {}
local modules = {
    editor = {}, selection = {}, grid = {}, mouse = {xypadpos = {}}, session = {refreshStates = {}},
    settings = {preferences = {setEditPosToSelectedNote = {value = false}}},
    host = {song = {transport = {}, describe_undo = function() end}},
    geometry = {noteValue2GridRowOffset = function(pitch) return pitch - 47 end},
    pattern = {
        removeNoteInPattern = function() return true end,
        returnColumnWhenEnoughSpaceForNote = function(_, line)
            if line == 5 then return 2 end
        end,
        writeNote = function(_, note)
            writes[#writes + 1] = {line = note.line, column = note.column}
            return true
        end,
    },
}
require("pianoroll.editor")(modules)
require("pianoroll.selection")(modules)
require("pianoroll.ui.grid")(modules)
modules.selection.noteSelection = notes

assert(modules.editor.moveSelectedNotes(1) == false)
assert(#notes == 2 and #writes == 2)
assert(notes[1].line == 5 and notes[1].step == 5 and notes[1].column == 2)
assert(writes[1].line == 5 and writes[1].column == 2)
assert(notes[2].line == 2 and notes[2].step == 2 and notes[2].column == 1)
assert(writes[2].line == 2 and writes[2].column == 1)

local grid = modules.grid
local moved = {step = 2, note = 60, column = 2, idx = grid.noteKey(2, 13, 1)}
local inserted = {step = 2, note = 60, column = 1, idx = moved.idx}
grid.noteData[moved.idx] = moved
grid.reindexNotes({inserted, moved})
assert(grid.findNoteAt(2, 13, 1) == inserted)
assert(grid.findNoteAt(2, 13, 2) == moved)
