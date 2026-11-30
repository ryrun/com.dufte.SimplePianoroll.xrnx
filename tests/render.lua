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
            volume_column_visible=true,panning_column_visible=true,delay_column_visible=true}, transport={tpl=12,lpb=4}}},
        settings = {preferences={gridXZoom={value=1},minSizeOfNoteButton={value=6}},
            defaultPreferences={gridXZoomMax=4}},
        colors = {setNoteColor = function() end},
        dialog={vb=viewBuilder,vbw=views}, timeline={lastStepOn=2}, session={refreshStates={}},
        grid={}, selection={}, pattern={}, scale={}, controls={},
    }
    modules.host.noteTarget = function()
        return require("pianoroll.note_target").forSong(modules.host.song)
    end
    local rowForNote = modules.geometry.noteValue2GridRowOffset
    require("pianoroll.geometry")(modules)
    modules.geometry.stepOffset = 1
    modules.geometry.noteValue2GridRowOffset = rowForNote
    require("pianoroll.ui.dialog")(modules)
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
    assert(#rendered == allocated + 1)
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
    assert(#rendered == allocated + 1)
    assert(not modules.session.refreshStates.refreshPianoRollNeeded)

    modules.host.canEditNotes = function() return true end
    modules.host.song.selected_pattern = {number_of_lines = 13}
    modules.settings.preferences.setLastEditedTrackAsGhost = {value = false}
    modules.session.takePatternLineChanges = function() return {} end
    modules.session.markPatternNotesCurrent = function() end
    modules.pattern.readPatternNotes = function() return notes, #notes, {}, 0 end
    modules.dialog.stepSlider = {min = 0, max = 1, pagestep = 1, value = 0}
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
    local geometry = modules.geometry
    local prefs = modules.settings.preferences
    local states = modules.session.refreshStates
    geometry.gridWidth = 64
    geometry.stepOffset = 12
    prefs.gridXZoom.value = 4
    modules.host.song.selected_pattern.number_of_lines = 256
    views.canvas.width = 1024
    views.canvas.update = function() end
    views.gridresolution, views.gridresolutiontooltip = {}, {}
    grid.fillPianoRoll(true)
    assert(prefs.gridXZoom.value == 4 and geometry.stepOffset == 0)
    assert(modules.dialog.stepSlider.value == 0 and modules.dialog.stepSlider.pagestep == 256)

    modules.host.song.selected_pattern.number_of_lines = 64
    grid.fillPianoRoll(true)
    assert(prefs.gridXZoom.value == 1 and states.refreshTimeline)
    assert(geometry.stepOffset == 0 and modules.dialog.stepSlider.value == 0)

    prefs.gridXZoom.value = 0.5
    geometry.stepOffset = 50
    modules.host.song.selected_pattern.number_of_lines = 48
    grid.fillPianoRoll(true)
    assert(prefs.gridXZoom.value == 0.5 and geometry.stepOffset == 16)
    assert(modules.dialog.stepSlider.value == 16 and modules.dialog.stepSlider.pagestep == 32)

    grid.clearNoteButtons()
    local recorded
    local canvas = {
        begin_path = function() end,
        move_to = function(_, x) recorded.x = x end,
        line_to = function() end,
        stroke = function(view) recorded.lines[recorded.x] = view.stroke_color end,
    }
    geometry.stepOffset = 0
    local primary, secondary = {}, {}
    for _, visibleLines in ipairs({80, 81, 256}) do
        prefs.gridXZoom.value = (visibleLines - 0.25) / geometry.gridWidth
        local pixelsPerLine = views.canvas.width / visibleLines
        recorded = {lines = {}}
        modules.dialog.drawVerticalGrid(canvas, visibleLines, pixelsPerLine, 100, primary, secondary)
        assert(recorded.lines[pixelsPerLine] == (visibleLines == 80 and primary or secondary))
        assert(recorded.lines[0] == primary and recorded.lines[visibleLines * pixelsPerLine])
        for line = 0, visibleLines do assert(recorded.lines[line * pixelsPerLine]) end
    end
    prefs.gridXZoom.value = 4
    prefs.minSizeOfNoteButton.value = 10
    local short = {column = 1, line = 2, step = 2, rowIndex = 13, note = 60, len = 1,
        noteString = "C-4", ins = 0}
    local delayed = {column = 1, line = 5, step = 5, rowIndex = 13, note = 60, len = 1,
        noteString = "C-4", ins = 0, dly = 32}
    grid.drawNotesToGrid({short, delayed})
    local shortButton = assert(grid.getNoteButtons("2_13_1"))
    local delayedButton = assert(grid.getNoteButtons("5_13_1"))
    assert(shortButton.origin.x == 4 and shortButton.size.width == 4)
    assert(delayedButton.origin.x == 16.5 and delayedButton.size.width == 3.5)
    local retriggered = {column = 2, line = 6, step = 6, rowIndex = 14, note = 61, len = 1,
        noteString = "C#4", ins = 0, vel = 435, pan = 200, dly = 32}
    grid.drawNotesToGrid({retriggered})
    local cutButton = assert(grid.getNoteButtons("6_14_2"))
    local marks = {}
    for _, view in ipairs(rendered) do
        local owner, isRetrigger = grid.findNoteByButtonId(view.id)
        if views[view.id] == view and isRetrigger and owner.note == 61 then marks[#marks + 1] = view end
    end
    assert(#marks == 1 and marks[1].origin.x == 21.5 and marks[1].width == 1)
    assert(marks[1].origin.x + marks[1].width <= cutButton.origin.x + cutButton.size.width)

    local cutNote = assert(grid.findNoteAt(6, 14, 2))
    cutNote.line, cutNote.step = 7, 7
    grid.redrawNotes({cutNote})
    assert(marks[1].visible and marks[1].origin.x == 25.5)
    assert(grid.findNoteByButtonId(marks[1].id) == grid.findNoteAt(7, 14, 2))

    local clipped = {column = 2, line = 5, step = 0, rowIndex = 14, note = 61, len = 3,
        noteString = "C#4", ins = 0, vel = 435, dly = 32}
    geometry.stepOffset = 5
    grid.clearNoteButtons()
    grid.drawNotesToGrid({clipped})
    local clippedButton = assert(grid.getNoteButtons("0_14_2"))
    assert(clippedButton.origin.x == 0 and clippedButton.size.width == 8)
    for _, view in ipairs(grid.noteButtons) do
        local _, isRetrigger = grid.findNoteByButtonId(view.id)
        assert(not isRetrigger)
    end
    print = originalPrint
    assert(#reports == 2)
end

testRedraw()
