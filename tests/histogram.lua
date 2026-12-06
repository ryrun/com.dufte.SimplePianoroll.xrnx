local modules = {geometry = {}, histogramValues = {}, settings = {}, dialog = {}, host = {}}
require("pianoroll.geometry")(modules)
require("pianoroll.histogram_values")(modules)

local notes = {
    {line = 1, vel = 255, pan = 255, dly = 0, note = 60},
    {line = 2, vel = 64, pan = 32, dly = 255, note = 67},
}
local options = {mode = 1, pitchmode = 1, asctype = 1, ascgroup = false, asc = 0, chaos = 0, scale = 1, offset = 0}
local random = {-0.25, 0.25}
local calculate = modules.histogramValues.calculateHistogram
local expected = {{255, 64}, {255, 32}, {0, 255}, {60, 67}}
for mode, values in ipairs(expected) do
    options.mode = mode
    local bars, result = calculate(notes, options, random)
    assert(result[1] == values[1] and result[2] == values[2])
    local count = 0
    for _, bar in ipairs(bars) do count = count + bar end
    assert(count == #notes)
end
options.mode = 4
options.chaos = 0.2
local _, first = calculate(notes, options, random)
local _, second = calculate(notes, options, random)
assert(first[1] < 60 and first[2] > 67)
assert(first[1] == second[1] and first[2] == second[2])

do
    local scaleModules = {music = {}, scale = {}, settings = {preferences = {}}}
    require("pianoroll.music")(scaleModules)
    require("pianoroll.scale")(scaleModules)
    local scale = scaleModules.scale
    scale.currentScale = scaleModules.music.instrumentScales["Blues Major"]
    scale.currentScaleOffset = 1
    local pitchOptions = {mode = 4, pitchmode = 2, asctype = 1, ascgroup = false,
        asc = 0, chaos = 0, scale = 1, offset = 2 / 119}
    local _, pitches = calculate({{line = 1, note = 64}, {line = 2, note = 117}},
        pitchOptions, random, scale.fitNoteToScale)
    assert(pitches[1] == 67 and pitches[2] == 117)
end

-- Forum #428: open from the Pattern Editor immediately after changing tracks/patterns.
do
    local views, buttons, entries = {}, {}, {}
    local builder = setmetatable({}, {__index = function()
        return function(_, properties)
            if properties.id then views[properties.id] = properties end
            properties.value = properties.value or (properties.items and 1)
            properties.add_child = function() end
            if properties.text and properties.notifier then buttons[properties.text] = properties end
            return properties
        end
    end})
    local states = {}
    local data = {}
    for pattern = 1, 2 do
        data[pattern] = {}
        for track = 1, 2 do
            local columns, notes = {}, {}
            for line = 1, 2 do
                local velocity = 24 * pattern + 8 * track + line
                columns[line] = {volume_string = string.format("%02X", velocity)}
                notes[line] = {idx = tostring(line), line = line, column = 1, len = 1, note = 60 + line,
                    vel = velocity, dly = 0}
            end
            data[pattern][track] = {columns = columns, notes = notes, lines = {
                {note_column = function() return columns[1] end},
                {note_column = function() return columns[2] end},
            }}
        end
    end
    local song = {selected_pattern_index = 1, selected_track_index = 1, transport = {}, describe_undo = function() end}
    local function target() return data[song.selected_pattern_index][song.selected_track_index] end
    local integration = {
        host = {song = song, canEditNotes = function() return true end, isPhraseMode = function() return false end,
            noteTarget = function() return {sequence = target()} end,
            manifest = {property = function() return {value = "test"} end},
            app = {show_custom_dialog = function()
                return {visible = true, show = function() end}
            end},
            tool = {add_menu_entry = function(_, entry) entries[entry.name] = entry.invoke end,
                add_keybinding = function(_, entry) entries[entry.name] = entry.invoke end}},
        dialog = {vb = builder, windowObj = {visible = true}}, auxiliaryUi = {vbp = builder, vbwp = views, vbc = {}},
        histogramValues = modules.histogramValues, geometry = modules.geometry, scale = {}, controls = {}, colors = {setNoteColor = function() end},
        histogram = {}, editor = {}, pattern = {}, grid = {}, selection = {}, actions = {}, commands = {},
        mouse = {xypadpos = {}}, session = {refreshStates = states, main_function = function()
            states.refreshPianoRollNeeded = true -- The open dialog defers its normal redraw to idle.
        end},
        settings = {preferences = {setEditPosToSelectedNote = {value = false}, setVelPanDlyLenFromLastNote = {value = false}}},
    }
    function integration.grid.fillPianoRoll()
        integration.grid.noteData = target().notes
        states.refreshPianoRollNeeded = false
    end
    for _, name in ipairs({"pattern", "selection", "editor", "histogram", "actions", "commands"}) do
        require("pianoroll." .. name)(integration)
    end
    local savedRenoise = renoise
    renoise = {song = function() return song end}
    integration.commands.registerCommands()
    integration.grid.fillPianoRoll()
    song.selection_in_pattern = {start_track = 1, end_track = 1, start_column = 1, end_column = 1, start_line = 2, end_line = 2}
    integration.selection.updateNoteSelection({target().notes[1]}, true)
    assert(integration.actions.executeToolAction("histogram"))
    assert(integration.selection.noteSelection[1] == target().notes[1])
    assert(views.histocount.text == "Humanizing 1 note values.")

    local old = target()
    for _, entry in ipairs({"Pattern Editor:Edit with Histogram ...", "Pattern Editor:Tools:Edit with Histogram ..."}) do
        song.selected_pattern_index, song.selected_track_index = 2, 2
        song.selection_in_pattern.start_track, song.selection_in_pattern.end_track = 2, 2
        entries[entry]()
        assert(integration.selection.noteSelection[1] == target().notes[2], "Histogram must read the new target before the next idle event")
        local unchanged = target().columns[1].volume_string
        local original = target().columns[2].volume_string
        views.histogramoffset.value = 0.1
        views.histogramoffset.notifier()
        assert(target().columns[2].volume_string == original)
        buttons.Apply.notifier()
        assert(target().columns[1].volume_string == unchanged and target().columns[2].volume_string ~= original)
        assert(old.columns[1].volume_string == "21" and old.columns[2].volume_string == "22")
        song.selected_pattern_index, song.selected_track_index = 1, 1
        integration.grid.fillPianoRoll()
    end
    renoise = savedRenoise
end
