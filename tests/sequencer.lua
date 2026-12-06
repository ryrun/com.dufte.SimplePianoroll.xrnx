local targets = require("pianoroll.note_target")
local savedRenoise = renoise
renoise = {InstrumentPhrase = {MAX_NUMBER_OF_NOTE_COLUMNS = 3}}

local function newCell()
    local cell = {note_string = "C-4"}
    function cell:clear()
        self.note_value, self.instrument_value = 121, 255
        self.volume_string, self.panning_string, self.delay_string = "..", "..", ".."
        self.effect_number_value, self.effect_amount_value = 0, 0
    end
    cell:clear()
    return setmetatable(cell, {__index = function(self, key)
        if key == "delay_value" then return tonumber(self.delay_string, 16) or 0 end
    end})
end

local function sequence()
    local data = {number_of_lines = 10, lines = {}, alias_pattern_index = 0, automation = {{value = 0.75}}}
    for index = 1, data.number_of_lines do
        local columns = {newCell(), newCell(), newCell(), newCell()}
        data.lines[index] = {
            is_empty = false,
            effect_columns = {{number_string = "0N", amount_string = "80"}},
            note_column = function(_, column) return assert(columns[column]) end,
        }
    end
    function data:line(index) return self.lines[index] end
    return data
end

local function pattern()
    local data = {number_of_lines = 10, tracks = {sequence(), sequence()}}
    function data:track(index) return self.tracks[index] end
    return data
end

local function columns()
    return {
        max_note_columns = 4,
        visible_note_columns = 3,
        column_is_muted = function(_, index) return index == 2 end,
    }
end

local song = {
    selected_track_index = 1, selected_pattern_index = 1, selected_instrument_index = 2,
    transport = {lpb = 4, tpl = 12}, tracks = {columns(), columns()}, instruments = {{}, {}},
    patterns = {pattern(), pattern()},
}
song.selected_track, song.selected_pattern = song.tracks[1], song.patterns[1]
song.selected_pattern_track = song.selected_pattern:track(1)
local first, second = song.selected_pattern_track, song.selected_pattern:track(2)
local other = song.patterns[2]:track(1)
local function cell(data, line, column)
    return data:line(line):note_column(column or 1)
end
local function seed()
    for _, data in ipairs({first, second}) do
        for line = 1, data.number_of_lines do
            for column = 1, 4 do cell(data, line, column):clear() end
        end
        cell(data, 7).note_value = 61
        cell(data, 7).volume_string = "30"
        cell(data, 8).note_value = 120
        cell(data, 7, 2).note_value = 62
        cell(data, 7, 3).note_value = 63
        cell(data, 7, 4).note_value = 65
    end
    cell(other, 7).note_value = 64
end

local undoCount, selectionClears, status = 0, 0
local modules = {
    host = {song = song, canEditNotes = function() return true end, noteTarget = targets.forSong},
    controls = {},
    music = {}, scale = {}, pattern = {}, sequencer = {}, scaleDialog = {}, sequencerDialog = {},
    session = {refreshStates = {}},
    editor = {setUndoDescription = function(description)
        assert(description == "Generate sequence")
        undoCount = undoCount + 1
    end},
    selection = {updateNoteSelection = function(notes, refresh, force)
        assert(notes == nil and refresh and force)
        selectionClears = selectionClears + 1
    end},
    settings = {preferences = {
        addNoteColumnsIfNeeded = {value = true},
        scaleHighlightingMethod = {value = 1}, manualScale = {value = 2}, keyForSelectedScale = {value = 2},
        noteLengthDisplay = {value = 2},
    }},
}
function modules.host.isPhraseMode() return modules.host.phraseContext ~= nil end
modules.host.noteTarget = function() return targets.forSong(song) end
for _, name in ipairs({"music", "pattern", "scale", "sequencer", "ui.controls", "ui.scale_dialog"}) do
    require("pianoroll." .. name)(modules)
end
local sequencer, sharedPattern = modules.sequencer, modules.pattern
local settings = {steps = {1 / 12, 0.5}, stepLength = 3, octaveRange = 1, rootOctave = 4, scaleIndex = 2, key = 1}

local notes = assert(sequencer.buildNotes(settings, 10))
assert(#notes == 2 and notes[1].note == 48 and notes[2].note == 53)
assert(notes[1].line == 1 and notes[2].line == 4 and notes[2].len == 3)
settings.key = 3
notes = assert(sequencer.buildNotes(settings, 10))
assert(notes[1].note == 49 and notes[2].note == 54)
settings.scaleIndex, settings.key = 1, 1
notes = assert(sequencer.buildNotes(settings, 10))
assert(notes[1].note == 49 and notes[2].note == 54)
assert(not sequencer.buildNotes(settings, 5))

local voltageSettings = {steps = {0, 0.5, 1}, stepLength = 1, octaveRange = 3, rootOctave = 4, scaleIndex = 1}
notes = assert(sequencer.buildNotes(voltageSettings, 10))
assert(notes[1].note == 48 and notes[2].note == 66 and notes[3].note == 84)
voltageSettings.octaveRange = 2
notes = assert(sequencer.buildNotes(voltageSettings, 10))
assert(notes[1].note == 48 and notes[2].note == 60 and notes[3].note == 72)

do
    local transposed = {steps = {0, 0.25, 1}, stepLength = 1, rootOctave = 4,
        octaveRange = 1, scaleIndex = 2, key = 1, transpose = 0}
    for _, offset in ipairs({0, -12, 12}) do
        transposed.transpose = offset
        local pitches = assert(sequencer.buildNotes(transposed, 10))
        assert(pitches[1].note == 48 + offset and pitches[2].note == 50 + offset and pitches[3].note == 60 + offset)
    end
    transposed.transpose = 1
    -- D# moves to E before the scale is applied. Quantizing D# first would choose D.
    assert(sequencer.buildNotes(transposed, 10)[2].note == 52)
    transposed.transpose = 2
    assert(sequencer.buildNotes(transposed, 10)[1].note == 50)
    transposed.scaleIndex = 1
    assert(sequencer.buildNotes(transposed, 10)[2].note == 53)

    transposed.rootOctave, transposed.transpose = 0, -5
    local pitches = assert(sequencer.buildNotes(transposed, 10))
    assert(pitches[1].note == 0 and pitches[3].note == 7)
    transposed.rootOctave, transposed.transpose = 9, 5
    transposed.scaleIndex = modules.music.instrumentScales["Pentatonic Major"]
    pitches = assert(sequencer.buildNotes(transposed, 10))
    assert(pitches[1].note == 115 and pitches[3].note == 117)
end

settings.steps, settings.octaveRange, settings.rootOctave, settings.loop = {0, 1}, 8, 4, true
notes = assert(sequencer.buildNotes(settings, 10))
assert(#notes == 4 and notes[1].note == 48 and notes[2].note == 119)
assert(notes[3].line == 7 and notes[3].note == 48)
assert(notes[4].line == 10 and notes[4].len == 1 and notes[4].note == 119)

settings.rootOctave = 0
notes = assert(sequencer.buildNotes(settings, 10))
assert(notes[1].note == 0 and notes[2].note == 96)

settings.octaveRange, settings.rootOctave, settings.loop = 1, 4, false
seed()
second.alias_pattern_index = 2
local success, count = sequencer.generate(settings)
second.alias_pattern_index = 0
assert(success and count == 2 and undoCount == 1 and selectionClears == 1)
assert(song.selected_track_index == 1)
assert(cell(first, 1).note_value == 48 and cell(first, 4).note_value == 60 and cell(first, 7).note_value == 120)
assert(cell(first, 1).instrument_value == 1 and cell(first, 8).note_value == 121)
assert(cell(first, 7, 3).note_value == 121)
assert(cell(second, 7).note_value == 61 and cell(second, 8).note_value == 120)
assert(cell(second, 7).volume_string == "30" and cell(second, 7, 3).note_value == 63)
assert(first:line(7).effect_columns[1].number_string == "0N" and first.automation[1].value == 0.75)
for _, data in ipairs({first, second}) do
    assert(cell(data, 7, 2).note_value == 62 and cell(data, 7, 4).note_value == 65)
end
assert(song.selected_track.visible_note_columns == 3 and cell(other, 7).note_value == 64)

seed()
settings.loop = true
success, count = sequencer.generate(settings)
assert(success and count == 4 and undoCount == 2)
assert(cell(first, 1).note_value == 48 and cell(first, 4).note_value == 60)
assert(cell(first, 7).note_value == 48 and cell(first, 10).note_value == 60)
notes = sharedPattern.readPatternNotes(song, 0, {})
assert(notes[4].line == 10 and notes[4].len == 1)

seed()
local function snapshot()
    local values = {}
    for _, data in ipairs({first, second, other}) do
        for line = 1, data.number_of_lines do
            for column = 1, 4 do
                values[#values + 1] = table.concat(sharedPattern.readNoteColumn(cell(data, line, column)), "/")
            end
        end
    end
    return table.concat(values, ",")
end
local previous = snapshot()
settings.rootOctave, settings.transpose = 9, 12
local didGenerate, message = sequencer.generate(settings)
assert(not didGenerate and message == "No notes in the resulting pitch range and scale.")
assert(snapshot() == previous and undoCount == 2)
settings.rootOctave, settings.transpose = 4, 0
settings.stepLength = 6
assert(not sequencer.generate(settings) and snapshot() == previous and undoCount == 2)
settings.stepLength = 3
other.alias_pattern_index = 1
assert(not sequencer.generate(settings) and snapshot() == previous and undoCount == 2)
other.alias_pattern_index = 0
first.alias_pattern_index = 2
assert(not sequencer.generate(settings) and snapshot() == previous and undoCount == 2)
first.alias_pattern_index = 0

local isMuted = song.selected_track.column_is_muted
song.selected_track.column_is_muted = function() return true end
assert(not sequencer.generate(settings) and snapshot() == previous and undoCount == 2)
song.selected_track.column_is_muted = isMuted

local write = sharedPattern.writeNote
local writes = 0
sharedPattern.writeNote = function(...)
    writes = writes + 1
    local result = write(...)
    if writes == 2 then error("write failed") end
    return result
end
local ok, failure = pcall(sequencer.generate, settings)
assert(not ok and failure:find("write failed", 1, true))
assert(writes == 2 and snapshot() == previous and not modules.session.refreshStates.blockLineModifier)
assert(undoCount == 3 and selectionClears == 2)
sharedPattern.writeNote = write

local phrase = sequence()
phrase.visible_note_columns, phrase.column_is_muted = 2, isMuted
phrase.instrument_column_visible, phrase.lpb = true, 8
modules.host.phraseContext = {sample = 0}
modules.host.noteTarget = function() return targets.forPhrase(song, song.instruments[1], phrase) end
cell(phrase, 8).note_value = 67
cell(phrase, 9).note_value = 120
cell(phrase, 8, 2).note_value = 69
cell(phrase, 8, 3).note_value = 71
cell(phrase, 4).effect_number_value = 9
settings.loop = false
assert(not sequencer.generate(settings)) -- Standalone sample FX occupies the only eligible column.
assert(cell(phrase, 4).effect_number_value == 9 and cell(phrase, 8).note_value == 67)
cell(phrase, 4).effect_number_value = 0
assert(sequencer.generate(settings))
assert(cell(phrase, 1).instrument_value == 0 and cell(phrase, 4).note_value == 60)
assert(cell(phrase, 8).note_value == 121 and cell(phrase, 9).note_value == 121)
assert(cell(phrase, 8, 2).note_value == 69 and cell(phrase, 8, 3).note_value == 71)
assert(snapshot() == previous)

-- Construct the dialog and exercise its callbacks through a ViewBuilder stub.
local vb = setmetatable({}, {__index = function(_, kind)
    return function(_, properties)
        local view = {kind = kind, children = {}}
        function view:add_view(child)
            assert(not child.parent)
            child.parent = self
            self.children[#self.children + 1] = child
        end
        function view:remove_view(child)
            assert(child.parent == self)
            for i, current in ipairs(self.children) do
                if current == child then
                    table.remove(self.children, i)
                    child.parent = nil
                    return
                end
            end
            error("View is not a child of this rack")
        end
        for name, value in pairs(properties) do
            if type(name) ~= "number" and name ~= "value" then view[name] = value end
        end
        for _, child in ipairs(properties) do view:add_view(child) end
        local value = properties.value
        return setmetatable(view, {
            __index = function(_, key) if key == "value" then return value end end,
            __newindex = function(self, key, newValue)
                if key == "value" then
                    if newValue == value then return end
                    value = newValue
                    if self.notifier then self.notifier(value) end
                else
                    rawset(self, key, newValue)
                end
            end,
        })
    end
end})
local window, menu
modules.host.manifest = {property = function(_, name)
    assert(name == "Version")
    return {value = "test"}
end}
modules.host.app = {
    show_menu = function(_, owner, entries)
        assert(owner == window)
        menu = entries
    end,
    show_status = function(_, message) status = message end,
    show_custom_dialog = function(_, title, view, handler)
        assert(title == "Sequencer - Simple Pianoroll vtest")
        window = {visible = true, view = view, handler = handler, close = function(self) self.visible = false end}
        return window
    end,
}
modules.auxiliaryUi = {vbp = vb, dialogVars = {}}
modules.dialog = {restoreFocus = function() end}
require("pianoroll.ui.sequencer_dialog")(modules)
modules.controls.currentNoteLength = 3
modules.sequencerDialog.show()
local options, group, scope, buttons = unpack(window.view.children)
local steps, range, octave, transpose, length, scale, key = unpack(options.children)
local rows = group.children[1].children
local stepField, rangeField, lengthField = steps.children[2], range.children[2], length.children[2]
local transposeField = transpose.children[2]
local scaleButton, keyField = scale.children[2], key.children[2]
local randomize, shiftLeft, shiftRight, loop, _, generate, live, liveLabel = unpack(buttons.children)
assert(stepField.value == 8 and #rows == 1 and #rows[1].children == 8)
assert(options.mode == "center" and buttons.mode == "center" and scope.align == "center")
assert(rangeField.value == 3 and generate.active and not live.value and liveLabel.text == "Live Generate")
assert(stepField.tonumber("17") == 17 and stepField.tonumber("17.5") == nil)
assert(stepField.tonumber("0") == nil and stepField.tonumber("65") == nil)
assert(transposeField.value == 0 and transposeField.tostring(0) == "0")
assert(transposeField.tonumber("-12") == -12 and transposeField.tonumber("+12") == 12)
assert(transposeField.tonumber("-13") == nil and transposeField.tonumber("+13") == nil)
assert(transposeField.tonumber("2.5") == nil and transposeField.tostring(2) == "+2")
assert(lengthField.value == 3 and lengthField.tonumber("1/16") == 2 and lengthField.tostring(2) == "1/16")
assert(scaleButton.text == modules.music.manualScaleNames[2] .. " ▾" and keyField.value == 2)
assert(scope.text:find("current phrase", 1, true))
stepField.value = 9
assert(#rows == 2 and #rows[1].children == 8 and #rows[2].children == 1)
stepField.value = 16
assert(#rows == 2 and #rows[2].children == 8)
stepField.value = 17
assert(#rows == 3 and #rows[3].children == 1)
stepField.value = 64
assert(#rows == 8)
for _, row in ipairs(rows) do assert(#row.children == 8) end
local firstKnob, lastKnob = rows[1].children[1], rows[8].children[8]
firstKnob.children[2].children[1].value = 0.125
lastKnob.children[2].children[1].value = 0.75
assert(firstKnob.children[3].text == "1.0000 V")
stepField.value = 1
assert(#rows == 1 and #rows[1].children == 1)
assert(rows[1].mode == "center" and rows[1].width == "100%")
rangeField.value = 2
assert(firstKnob.children[3].text == "1.0000 V")
rangeField.value = 8
assert(firstKnob.children[3].text == "1.0000 V")
local random = math.random
math.random = function() return 0.03125 end
randomize.notifier()
math.random = random
assert(firstKnob.children[3].text == "0.2500 V")
stepField.value = 64
assert(lastKnob.children[3].text == "6.0000 V")

scaleButton.notifier()
assert(menu[2].selected and menu[4].name:find("5-tone Scales", 1, true))
menu[1].invoke()
assert(not keyField.active and modules.settings.preferences.manualScale.value == 2)
stepField.value, loop.value = 1, true
transposeField.value = -2
assert(firstKnob.children[3].text == "0.2500 V")
local generateNotes = sequencer.generate
sequencer.generate = function(values)
    assert(#values.steps == 1 and values.steps[1] == 0.03125)
    assert(values.rootOctave == octave.children[2].value and values.octaveRange == 8)
    assert(values.transpose == -2)
    assert(values.loop and values.scaleIndex == 1 and values.stepLength == 3)
    return true, 4
end
generate.notifier()
assert(status == "Simple Pianoroll: 4 notes generated.")

local generationCount, generated
generationCount = 0
sequencer.generate = function(values)
    generationCount = generationCount + 1
    generated = values
    return true, #values.steps
end
local firstRotary = firstKnob.children[2].children[1]
firstRotary.value = 0.125
assert(generationCount == 0)
live.value = true
assert(not generate.active and generationCount == 0)
firstRotary.value = 0.25
assert(generationCount == 1 and generated.steps[1] == 0.25)
assert(firstKnob.children[3].text == "2.0000 V")
stepField.value = 3
assert(generationCount == 2 and #generated.steps == 3)
rangeField.value = 4
assert(generationCount == 3 and generated.octaveRange == 4)
assert(firstKnob.children[3].text == "2.0000 V")
octave.children[2].value = 3
assert(generationCount == 4 and generated.rootOctave == 3)
lengthField.value = 2
assert(generationCount == 5 and generated.stepLength == 2)
loop.value = false
assert(generationCount == 6 and not generated.loop)
scaleButton.notifier()
menu[2].invoke()
assert(generationCount == 7 and generated.scaleIndex == 2)
keyField.value = 4
assert(generationCount == 8 and generated.key == 4)
math.random = function() return 0.5 end
randomize.notifier()
math.random = random
assert(generationCount == 9 and #generated.steps == 3)
for _, position in ipairs(generated.steps) do assert(position == 0.5) end
live.value = false
firstRotary.value = 0.75
assert(generate.active and generationCount == 9)

local secondRotary = rows[1].children[2].children[2].children[1]
local thirdRotary = rows[1].children[3].children[2].children[1]
secondRotary.value, thirdRotary.value = 0.25, 0.5
shiftLeft.notifier()
assert(firstRotary.value == 0.25 and secondRotary.value == 0.5 and thirdRotary.value == 0.75)
assert(firstKnob.children[3].text == "2.0000 V" and generationCount == 9)

live.value = true
shiftRight.notifier()
assert(generationCount == 10 and #generated.steps == 3)
assert(generated.steps[1] == 0.75 and generated.steps[2] == 0.25 and generated.steps[3] == 0.5)
assert(lastKnob.children[2].children[1].value == 0.75)
stepField.value = 1
shiftLeft.notifier()
shiftRight.notifier()
assert(generationCount == 11 and firstRotary.value == 0.75)
transposeField.value = 12
assert(generationCount == 12 and generated.transpose == 12 and firstKnob.children[3].text == "6.0000 V")

window.handler(window, {name = "esc"})
assert(not window.visible)
modules.host.phraseContext = nil
modules.sequencerDialog.show()
assert(scope.text:find("selected track in the current pattern", 1, true))
assert(scaleButton.text == modules.music.manualScaleNames[2] .. " ▾" and keyField.active)
assert(not live.value and generate.active and generationCount == 12)
sequencer.generate = generateNotes

renoise = savedRenoise
