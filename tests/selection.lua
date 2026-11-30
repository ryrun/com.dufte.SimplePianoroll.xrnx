local notes = {
    {line = 4, step = 4, column = 1, note = 64, len = 1, dly = 0, end_dly = 0},
    {line = 2, step = 2, column = 1, note = 60, len = 1, dly = 0, end_dly = 0},
}
local writes = {}
local rollbacks = 0
local modules = {
    editor = {}, selection = {}, grid = {}, mouse = {xypadpos = {}}, session = {refreshStates = {}},
    input = {modifier = {}},
    settings = {preferences = {setEditPosToSelectedNote = {value = false}}},
    host = {isPhraseMode = function() return false end, canEditNotes = function() return true end, song = {transport = {}, describe_undo = function() end}},
    geometry = {noteValue2GridRowOffset = function(pitch) return pitch - 47 end},
    pattern = {
        journalNoteWrites = function()
            return function() end, function() rollbacks = rollbacks + 1 end
        end,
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
assert(#notes == 2 and #writes == 1 and rollbacks == 1)
assert(notes[1].line == 4 and notes[1].step == 4 and notes[1].column == 1)
assert(modules.editor.afterEditProcessTime == nil)
assert(writes[1].line == 5 and writes[1].column == 2)
assert(notes[2].line == 2 and notes[2].step == 2 and notes[2].column == 1)

local grid = modules.grid
local moved = {step = 2, note = 60, column = 2, idx = grid.noteKey(2, 13, 1)}
local inserted = {step = 2, note = 60, column = 1, idx = moved.idx}
grid.noteData[moved.idx] = moved
grid.reindexNotes({inserted, moved})
assert(grid.findNoteAt(2, 13, 1) == inserted)
assert(grid.findNoteAt(2, 13, 2) == moved)

local selection = modules.selection
local function patternNote(line, column, pitch, velocity)
    return {
        line = line, column = column, note = pitch, len = 2,
        ins = 0, vel = velocity, end_vel = 255, dly = 0, end_dly = 0, noteoff = true,
    }
end

local same = patternNote(1, 1, 48, 64)
local switched = patternNote(2, 1, 60, 64)
local deleted = patternNote(3, 1, 62, 64)
local replaced = patternNote(4, 1, 63, 64)
local ambiguousBefore = patternNote(5, 1, 64, 64)
local ambiguousAfter = patternNote(6, 1, 65, 64)
local shiftedLine = patternNote(7, 1, 66, 64)
local ownEdit = patternNote(9, 1, 67, 64)
selection.noteSelection = {same, switched, deleted, replaced, ambiguousBefore, ambiguousAfter, shiftedLine, ownEdit}
selection.syncPatternNotes({
    same, switched, deleted, replaced, ambiguousBefore, patternNote(5, 2, 64, 64),
    ambiguousAfter, shiftedLine, ownEdit,
}, false)
modules.mouse.xypadpos.selection_key = 8

-- The snapshot remains independent when an editor operation mutates its note in-place.
ownEdit.column = 2
selection.syncPatternNotes({
    patternNote(1, 1, 48, 64), patternNote(2, 2, 60, 64), patternNote(2, 1, 61, 64),
    patternNote(4, 1, 63, 80), patternNote(5, 3, 64, 64), patternNote(6, 2, 65, 64),
    patternNote(6, 3, 65, 64), patternNote(8, 1, 66, 64), patternNote(9, 2, 67, 64),
}, true)
assert(#selection.noteSelection == 3)
assert(selection.noteSelection[1] == same)
assert(selection.noteSelection[2] == switched and switched.column == 2)
assert(selection.noteSelection[3] == ownEdit and ownEdit.column == 2)
assert(modules.mouse.xypadpos.selection_key == 3)

-- A matching newly occupied slot cannot also receive a second selection entry.
selection.noteSelection = {switched, patternNote(2, 2, 60, 64)}
selection.syncPatternNotes({patternNote(2, 2, 60, 64)}, true)
assert(#selection.noteSelection == 1 and selection.noteSelection[1] == switched)

-- Renoise's own undo/redo notifications use the same pending refresh as the tool buttons.
modules.actions = {}
local undoCalls, redoCalls = 0, 0
modules.host.song.undo = function() undoCalls = undoCalls + 1 end
modules.host.song.redo = function() redoCalls = redoCalls + 1 end
require("pianoroll.actions")(modules)
local states = modules.session.refreshStates
for _, action in ipairs({"undo", "redo"}) do
    states.refreshPianoRollNeeded = false
    modules.actions.executeToolAction(action)
    assert(states.refreshPianoRollNeeded and selection.noteSelection[1] == switched)
end
assert(undoCalls == 1 and redoCalls == 1)

require("pianoroll.geometry")(modules)
local geometry = modules.geometry
geometry.gridHeight, geometry.noteOffset = 16, 0
local selected, clearSelection, revealed
selection.updateNoteSelection = function(note, clear) selected, clearSelection = note, clear end
grid.revealNotePitch = function(pitch) revealed = pitch end
local start = {step = 4, line = 4, column = 1, note = 60, len = 1}
local closePitch = {step = 8, line = 8, column = 1, note = 61, len = 1}
local closeRow = {step = 5, line = 5, column = 1, note = 68, len = 1}
selection.noteSelection = {start}
grid.noteData = {start, closePitch, closeRow}
assert(selection.moveSelectionThroughNotes(0, 1, false) and selected == closePitch)
assert(geometry.setFoldClasses({[0] = true, [1] = true, [8] = true}))
assert(selection.moveSelectionThroughNotes(0, 1, true) and selected == closeRow)
assert(not clearSelection and revealed == 68)

modules.host.isPhraseMode = function() return true end
modules.host.song.transport.edit_pos = {line = 22}
modules.timeline = {getPhraseEditLine = function() return 27 end}
geometry.stepOffset = 20
closePitch.step, closePitch.line = 2, 22
closeRow.step, closeRow.line, closeRow.note = 7, 27, 61
selection.noteSelection = {}
grid.noteData = {closePitch, closeRow}
assert(selection.moveSelectionThroughNotes(0, 1, false) and selected == closeRow)
assert(clearSelection and revealed == 61)
