local function testRedraw()
    local views, rendered = {}, {}
    local removed = {}
    views.pianorollColumns = {
        add_child = function(_, button) rendered[#rendered + 1] = button end,
        remove_child = function(_, button) removed[button] = true end,
    }
    local viewBuilder = {}
    function viewBuilder:button(props)
        props.visible = true
        views[props.id] = props
        return props
    end
    local lines = {}
    for i = 1, 16 do lines[i] = {note_column = function() return {note_string="C-4"} end} end
    local modules = {
        geometry = {gridWidth=12, gridHeight=24, gridSpacing=4, gridStepSizeW=16, gridStepSizeH=15,
            stepOffset=1, noteValue2GridRowOffset=function(note) return note-47 end},
        host = {song={selected_pattern_track={lines=lines},selected_track={
            volume_column_visible=true,panning_column_visible=true,delay_column_visible=true}, transport={tpl=12}}},
        settings = {preferences={gridXZoom={value=1},minSizeOfNoteButton={value=6}}},
        colors = {setNoteColor = function() end},
        dialog={vb=viewBuilder,vbw=views}, timeline={lastStepOn=2}, session={refreshStates={}},
        grid={}, selection={}, pattern={}, scale={}, controls={},
    }
    modules.host.noteTarget = function()
        return require("pianoroll.note_target").forSong(modules.host.song)
    end
    require("pianoroll.selection")(modules)
    require("pianoroll.ui.grid")(modules)
    local notes = {
        {column = 1, line = 2, step = 1, rowIndex = 13, note = 60, len = 3, noteString = "C-4",
            vel = 435, pan = 64, dly = 32, end_dly = 64, ins = 0, noteoff = true},
        {column = 2, line = 2, step = 1, rowIndex = 17, note = 64, len = 3, noteString = "E-4",
            vel = 198, pan = 64, dly = 0, end_dly = 0, ins = 0, noteoff = false},
        {column = 3, line = 2, step = 1, rowIndex = 21, note = 68, len = 5, noteString = "G#4",
            end_vel = 200, ins = 1, noteoff = false},
        {column = 2, line = 4, step = 3, rowIndex = 15, note = 62, len = 3, noteString = "D-4",
            dly = 16, end_dly = 0, ins = 1, noteoff = false},
        {column = 2, line = 1, step = 0, rowIndex = 1, note = 48, len = 2, noteString = "C-3",
            dly = 0, end_dly = 0, ins = 1, noteoff = false},
    }
    modules.selection.noteSelection={{line=2,column=1}}
    modules.grid.drawNotesToGrid(notes)
    local grid = modules.grid
    local function selected()
        return assert(modules.selection.noteSelection[1])
    end
    local note = selected()
    local button = assert(grid.getNoteButtons(note.idx))
    local retrigger
    for _, view in ipairs(rendered) do
        local owner, isRetrigger = grid.findNoteByButtonId(view.id)
        if owner == note and isRetrigger then
            retrigger = view
            break
        end
    end
    assert(retrigger)
    assert(grid.findNoteAt(1, 13, 1) == note)
    assert(grid.findNoteAt(1, 13, 2) == nil)
    assert(grid.findNoteByButtonId(button.id) == note)
    local retriggerNote, isRetrigger = grid.findNoteByButtonId(retrigger.id)
    assert(retriggerNote == note and isRetrigger)
    assert(grid.getNoteButtons("1_17_2").size.width < grid.getNoteButtons("1_21_3").size.width)
    assert(grid.findNoteAt(1, 21, 3).vel == 255)

    local allocated = #rendered
    local oldX = button.origin.x
    local oldWidth = button.size.width
    local reports = {}
    local originalPrint = print
    print = function(report) reports[#reports + 1] = report end
    modules.host.isDevelopmentBuild = true
    grid.startDragMeasurement()
    for step = 4, 6 do
        note = selected()
        note.step, note.line, note.column = step, step + 1, 2
        note.len = 4
        grid.redrawNotes(modules.selection.noteSelection)
        assert(grid.findNoteAt(step, 13, 2) == selected())
        assert(grid.findNoteAt(step - 1, 13, 2) == nil)
        assert(grid.findNoteByButtonId(button.id) == selected())
        assert(grid.findNoteByButtonId(retrigger.id) == selected())
        assert(grid.getNoteButtons(selected().idx) == button)
        assert(#rendered == allocated)
        local playback = assert(grid.noteOnStep[step + 3])
        assert(playback[selected().idx].data == selected())
        for _, entries in pairs(grid.noteOnStep) do
            for key, entry in pairs(entries) do
                assert(grid.noteData[key] == entry.data)
            end
        end
    end
    grid.finishDragMeasurement()
    grid.finishDragMeasurement()
    assert(#reports == 1 and reports[1]:find("3 quick redraws, 0 full refreshes, 0 new note buttons, 0 new retrigger segments", 1, true))
    assert(grid.findNoteAt(1, 13, 1) == nil)
    assert(button.origin.x > oldX and button.size.width > oldWidth)
    assert(retrigger.origin.x > button.origin.x)

    selected().vel = 434
    grid.redrawNotes(modules.selection.noteSelection)
    assert(#rendered == allocated + 2)
    selected().vel = 64
    grid.redrawNotes(modules.selection.noteSelection)
    assert(not retrigger.visible and grid.findNoteByButtonId(retrigger.id) == nil)
    assert(grid.findNoteByButtonId(button.id) == selected())

    note = selected()
    note.step, note.line = 13, 14
    grid.redrawNotes(modules.selection.noteSelection)
    assert(not button.visible and grid.findNoteByButtonId(button.id) == nil)
    note = selected()
    note.step, note.line = 7, 8
    grid.redrawNotes(modules.selection.noteSelection)
    assert(button.visible and grid.findNoteByButtonId(button.id) == selected())
    assert(#rendered == allocated + 2)
    assert(not modules.session.refreshStates.refreshPianoRollNeeded)

    modules.host.canEditNotes = function() return true end
    modules.host.song.selected_pattern = {number_of_lines = 12}
    modules.settings.preferences.setLastEditedTrackAsGhost = {value = false}
    modules.session.takePatternLineChanges = function() return {} end
    modules.pattern.readPatternNotes = function() return notes, #notes, {}, 0 end
    modules.dialog.setScrollbarMax = function() end
    modules.geometry.noteOffset = 0
    views.locked_track_label, views.pianoKeys, views.canvas = {}, {}, {height = 540}
    grid.startDragMeasurement()
    grid.fillPianoRoll(true)
    grid.finishDragMeasurement()
    assert(#reports == 2 and reports[2]:find("0 quick redraws, 1 full refreshes, 5 new note buttons, 3 new retrigger segments", 1, true))
    assert(removed[button] and removed[retrigger])
    assert(grid.getNoteButtons("1_13_1") ~= button)

    grid.startDragMeasurement()
    grid.cancelDragMeasurement()
    grid.finishDragMeasurement()
    modules.host.isDevelopmentBuild = false
    grid.startDragMeasurement()
    grid.fillPianoRoll(true)
    grid.finishDragMeasurement()
    print = originalPrint
    assert(#reports == 2)
end

testRedraw()
