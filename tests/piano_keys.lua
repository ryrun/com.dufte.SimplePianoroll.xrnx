local canEdit = true
local events = {}
local keys = {k1 = {}, k2 = {}, k3 = {}}
local firstC, secondC, e = {note = 60}, {note = 60}, {note = 64}
local selected = {firstC, e}
local modules = {
    host = {song = {transport = {}}, app = {}, canEditNotes = function() return canEdit end,
        isPhraseMode = function() return false end},
    input = {}, mouse = {}, geometry = {},
    colors = {}, dialog = {vbw = keys}, timeline = {notesPlaying = {}, notesOnStep = {}},
    settings = {preferences = {swapCtrlAlt = {value = false}, useTrackColorFor = {value = 1}}},
    preview = {holdPianoKey = function(_, pitch)
        events[#events + 1] = pitch
        return function() events[#events + 1] = -pitch end
    end},
    grid = {noteData = {firstC, secondC, e}},
    selection = {
        noteInSelection = function(note)
            for index, current in ipairs(selected) do
                if current == note then return index end
            end
        end,
        updateNoteSelection = function(notes, clear)
            if clear then selected = {} end
            for _, note in ipairs(notes) do selected[#selected + 1] = note end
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
assert(#selected == 3 and selected[1] == firstC and selected[2] == e and selected[3] == secondC)
event("down", 2)
modules.timeline.notesOnStep = {64}
modules.mouse.cancelPianoKeys()
assert(keys.k2.color == "playing")
event("up", 2)
canEdit = false
event("down", 2)
assert(table.concat(events, ",", 11) == "select,64,-64")
canEdit = true
selected = {firstC, e}
event("down", 1, {control = true})
event("up", 1)
assert(#selected == 2 and selected[1] == firstC and selected[2] == secondC)

modules.timeline.notesPlaying[60] = 1
event("down", 1)
event("drag", 3)
assert(keys.k1.color == "pressed" and keys.k3.color == "pressed")
event("up", 3)
assert(keys.k1.color == "pressed" and keys.k3.color == "white")
modules.timeline.notesPlaying[60] = nil
colors.setKeyboardKeyColor(1, false)
assert(keys.k1.color == "white")
