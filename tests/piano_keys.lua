local canEdit = true
local events = {}
local keys = {k1 = {}, k2 = {}, k3 = {}}
local modules = {
    host = {song = {transport = {}}, app = {}, canEditNotes = function() return canEdit end,
        isPhraseMode = function() return false end},
    input = {}, mouse = {}, geometry = {},
    colors = {}, dialog = {vbw = keys}, timeline = {notesPlaying = {}, notesOnStep = {}},
    settings = {preferences = {swapCtrlAlt = {value = false}, useTrackColorFor = {value = 1}}},
    preview = {triggerNoteOfCurrentInstrument = function(_, pitch, pressed)
        assert(pressed)
        events[#events + 1] = pitch
        return function() events[#events + 1] = -pitch end
    end},
    grid = {noteData = {{note = 60}, {note = 64}}},
    selection = {
        noteInSelection = function() end,
        updateNoteSelection = function(notes, clear)
            assert(#notes == 1 and notes[1].note == 60 and not clear)
            events[#events + 1] = "select"
        end,
    },
}
local pitches = {60, 64, 72}
modules.geometry.gridOffset2NoteValue = function(row) return pitches[row] end
modules.geometry.noteValue2GridRowOffset = function(pitch)
    for row, value in ipairs(pitches) do
        if value == pitch then return row end
    end
end
require("pianoroll.input")(modules)
require("pianoroll.mouse")(modules)
require("pianoroll.ui.colors")(modules)
local colors = modules.colors
colors.defaultColor = {k1 = "white", k2 = "black", k3 = "white"}
colors.colorStepOn, colors.colorNoteHighlight = "pressed", "playing"

local function event(kind, row, modifiers, button)
    return modules.mouse.handlePianoKeys({
        type = kind, button = button or "left", modifier_flags = modifiers,
        hover_views = row and {{id = "overlay"}, {id = "k" .. row}} or {},
    })
end

event("down", 1)
assert(keys.k1.color == "pressed")
event("drag", 1)
event("drag", 2, {control = true})
assert(keys.k1.color == "white" and keys.k2.color == "pressed")
colors.setKeyboardKeyColor(2, false, false)
assert(keys.k2.color == "pressed")
event("drag", 3)
event("drag", 4)
assert(keys.k2.color == "black" and keys.k3.color == "white")
event("drag", 2)
event("up")
assert(keys.k2.color == "black")
assert(table.concat(events, ",") == "60,-60,64,-64,72,-72,64,-64")

event("down", 1)
event("exit")
assert(keys.k1.color == "white")
event("drag", 2)
event("up")
event("down", 4)
event("drag", 2)
event("down", 1, nil, "right")
assert(table.concat(events, ",", 9) == "60,-60")

event("down", 1, {control = true, shift = true})
assert(keys.k1.color == "pressed")
event("drag", 2)
event("up", 1)
assert(keys.k1.color == "white")
event("down", 2)
modules.timeline.notesOnStep = {64}
modules.mouse.cancelPianoKeys()
assert(keys.k2.color == "playing")
event("up", 2)
canEdit = false
event("down", 2)
assert(table.concat(events, ",", 11) == "select,64,-64")
