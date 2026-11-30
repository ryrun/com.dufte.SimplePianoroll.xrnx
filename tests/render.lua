local function testRedraw()
    local views, rendered = {}, {}
    views.pianorollColumns = {add_child = function(_, button) rendered[#rendered + 1] = button end}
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
        grid={}, selection={},
    }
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
    assert(rendered[1].id == "b0_1_2")
    assert(views["br1_13_1_1"], "retrigger was not rendered")
    assert(#modules.selection.noteSelection==1 and modules.selection.noteSelection[1].note==60)
    local selection=modules.selection.noteSelection[1]
    local grid = modules.grid
    assert(grid.findNoteAt(1, 13, 1) == selection)
    assert(grid.findNoteAt(1, 13, 2) == nil)
    local kind, step, row, column = grid.noteButtonPosition("br1_13_1_1")
    assert(kind == "br" and grid.findNoteAt(step, row, column) == selection)
    assert(grid.getNoteButtons(selection.idx) == views["b1_13_1"])
    selection.step=4
    selection.line=5
    selection.column=2
    grid.redrawNotes(modules.selection.noteSelection)
    assert(views["b4_13_2"] and not views["b1_13_1"].visible)
    for segment = 1, 3 do
        assert(not views["br1_13_1_" .. segment].visible)
        assert(views["br4_13_2_" .. segment].visible)
    end
    assert(modules.session.refreshStates.refreshPianoRollNeeded)
    assert(grid.findNoteAt(4, 13, 2) == modules.selection.noteSelection[1])
    assert(views["b1_17_2"].width < views["b1_21_3"].width)
    assert(modules.grid.noteData["1_21_3"].vel == 255)
end

testRedraw()
