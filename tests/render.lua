local function testRedraw()
    local views, rendered = {}, {}
    local removed = {}
    views.pianorollColumns = {
        add_child = function(_, button) rendered[#rendered + 1] = button end,
        remove_child = function(_, button) removed[button] = true end,
    }
    local viewBuilder = {}
    local autoSizeLabels = false
    function viewBuilder:button(props)
        props.visible = true
        local resizesToLabel = autoSizeLabels and props.text ~= nil
        local function applyLabel(text)
            props.text = text
            if text ~= "" then props.size = {width = 28, height = 17} end
        end
        if resizesToLabel then applyLabel(props.text) end
        local button = setmetatable({}, {
            __index = function(_, key)
                if key == "visible" and views.pianorollColumns.visible == false then return false end
                return props[key]
            end,
            __newindex = function(_, key, value)
                if key == "text" and resizesToLabel then applyLabel(value) else props[key] = value end
            end,
        })
        views[props.id] = button
        return button
    end
    local lines = {}
    for i = 1, 16 do lines[i] = {note_column = function() return {note_string="C-4"} end} end
    local modules = {
        geometry = {gridWidth=12, gridHeight=24, gridSpacing=4, gridStepSizeW=16, gridStepSizeH=15,
            stepOffset=1, noteValue2GridRowOffset=function(note) return note-47 end},
        host = {song={selected_pattern_track={lines=lines},selected_track={
            volume_column_visible=true,panning_column_visible=true,delay_column_visible=true}, transport={tpl=12,lpb=4}}},
        settings = {preferences={gridXZoom={value=1}},
            defaultPreferences={gridXZoomMax=4}},
        colors = {setNoteColor = function() end, setKeyboardKeyColor = function() end},
        dialog={vb=viewBuilder,vbw=views}, timeline={lastStepOn=2}, session={refreshStates={}},
        grid={}, selection={}, pattern={}, scale={}, controls={}, mouse={}, music={},
    }
    modules.host.noteTarget = function()
        return require("pianoroll.note_target").forSong(modules.host.song)
    end
    local rowForNote = modules.geometry.noteValue2GridRowOffset
    require("pianoroll.geometry")(modules)
    local normalRowForNote = modules.geometry.noteValue2GridRowOffset
    modules.geometry.stepOffset = 1
    modules.geometry.noteValue2GridRowOffset = rowForNote
    require("pianoroll.ui.dialog")(modules)
    require("pianoroll.selection")(modules)
    require("pianoroll.ui.controls")(modules)
    require("pianoroll.ui.grid")(modules)
    require("pianoroll.music")(modules)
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
    grid.recordCanvasRender("background")
    grid.recordCanvasRender("selection")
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
    assert(reports[1]:find("1 background renders, 0 ghost renders, 1 selection renders", 1, true))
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

    -- Move one selected note out of the viewport while the grabbed note stays inside.
    local higherNote = assert(grid.findNoteAt(1, 17, 2))
    local higherButton = assert(grid.getNoteButtons(higherNote.idx))
    local selectedNotes = modules.selection.noteSelection
    selectedNotes[2] = higherNote
    selected().vel = 435
    grid.redrawNotes(selectedNotes)
    assert(retrigger.visible)
    local function moveSelectionByPitch(delta)
        for _, selectedNote in ipairs(selectedNotes) do selectedNote.note = selectedNote.note + delta end
        grid.redrawNotes(selectedNotes)
    end
    local buttonCount = #rendered
    for _, delta in ipairs({9, -14}) do
        moveSelectionByPitch(delta)
        assert(#selectedNotes == 2 and selectedNotes[1].note == 60 + delta and selectedNotes[2].note == 64 + delta)
        assert(button.visible == (delta > 0) and retrigger.visible == button.visible)
        assert(higherButton.visible == (delta < 0))
        moveSelectionByPitch(-delta)
        assert(grid.findNoteByButtonId(button.id) == selectedNotes[1])
        assert(grid.findNoteByButtonId(retrigger.id) == selectedNotes[1])
        assert(grid.findNoteByButtonId(higherButton.id) == selectedNotes[2])
        assert(#rendered == buttonCount)
    end
    selectedNotes[2] = nil
    selected().vel = 64
    grid.redrawNotes(selectedNotes)
    assert(not modules.session.refreshStates.refreshPianoRollNeeded)

    modules.host.canEditNotes = function() return true end
    modules.host.song.selected_pattern = {number_of_lines = 13}
    modules.settings.preferences.setLastEditedTrackAsGhost = {value = false}
    modules.session.takePatternLineChanges = function() return {} end
    modules.session.markPatternNotesCurrent = function() end
    modules.pattern.readPatternNotes = function() return notes, #notes, {}, 0 end
    modules.dialog.stepSlider = {min = 0, max = 1, pagestep = 1, value = 0}
    modules.geometry.noteOffset = 0
    views.locked_track_label, views.pianoKeys, views.canvas = {}, {}, {height = 540, update = function() end}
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
    -- Tracker rows 01+60 and 02+A0, next to a note from row 00 to row 02.
    for step = #lines + 1, 256 do lines[step] = lines[1] end
    autoSizeLabels = true
    for _, zoom in ipairs({1, 1.05, 1.25, 2.5, 4}) do
        prefs.gridXZoom.value = zoom
        local edge = math.ceil(geometry.gridWidth * zoom)
        local lineScale = edge / geometry.gridWidth
        grid.clearNoteButtons()
        local function checkBounds(step, pitch, length, startDelay, endDelay, offset, expectedLeft, expectedRight)
            geometry.stepOffset = offset
            local row = pitch - 47
            grid.drawNotesToGrid({{column = 1, line = step + offset, step = step, rowIndex = row, note = pitch,
                len = length, noteString = "Note", ins = 0, dly = startDelay, end_dly = endDelay}})
            local key = grid.noteKey(step, row, 1)
            local button = assert(grid.getNoteButtons(key))
            local function assertBounds()
                assert(button.origin.x == math.floor(expectedLeft / lineScale + 0.5))
                assert(button.origin.x + button.size.width == math.floor(expectedRight / lineScale + 0.5))
            end
            assertBounds()
            grid.redrawNotes({assert(grid.findNoteAt(step, row, 1))})
            assert(grid.getNoteButtons(key) == button)
            assertBounds()
        end
        checkBounds(1, 60, 2, 0, 0, 0, 0, 32)
        checkBounds(2, 61, 1, 0x60, 0xa0, 0, 22, 42)
        checkBounds(2, 62, 1, 0x10, 0, 0, 17, 32)
        checkBounds(2, 63, 1, 0, 0x10, 0, 16, 33)
        checkBounds(2, 64, 1, 0x60, 0x60, 0, 22, 38)
        checkBounds(2, 65, 1, 0xa0, 0x60, 0, 26, 38)
        -- Starts one line apart with the same delayed Note-Off must share an edge.
        checkBounds(1, 62, 2, 0, 0xa0, 0, 0, 42)
        checkBounds(2, 64, 1, 0, 0xa0, 0, 16, 42)
        checkBounds(2, 68, 1, 0xff, 0, 0, 32 - lineScale, 32)
        checkBounds(0, 66, 1, 0, 0xa0, 1, 0, 10)
        checkBounds(edge, 67, 1, 0x60, 0xa0, 0, (edge - 1) * 16 + 6, edge * 16)
        checkBounds(edge, 68, 1, 0xff, 0, 0, edge * 16 - lineScale, edge * 16)
    end
    autoSizeLabels = false

    -- Cut notes get a minimum visible width only when it fits inside their tracker line.
    geometry.stepOffset = 0
    for _, case in ipairs({
        {zoom = 1, step = 1, volume = 0xC1, x = 0, width = 8},
        {zoom = 1, step = 1, volume = 0xC6, pan = 0x1A6, x = 8, width = 8},
        {zoom = 1.05, step = 68, pan = 0xC1, x = 1009, width = 8},
        {zoom = 2, step = 128, volume = 0xC1, x = 1016, width = 8},
        {zoom = 4, step = 1, volume = 0xC1, x = 0, width = 1},
        {zoom = 1, step = 64, volume = 0xC8, delay = 0xA0, x = 1018, width = 1},
    }) do
        prefs.gridXZoom.value = case.zoom
        grid.clearNoteButtons()
        local row = 13
        grid.drawNotesToGrid({{
            column = 1, line = case.step, step = case.step, rowIndex = row, note = 60,
            len = 1, noteString = "Note", ins = 0, vel = case.volume, pan = case.pan, dly = case.delay,
        }})
        local key = grid.noteKey(case.step, row, 1)
        local button = assert(grid.getNoteButtons(key))
        assert(button.origin.x == case.x and button.size.width == case.width)
        grid.redrawNotes({assert(grid.findNoteAt(case.step, row, 1))})
        assert(grid.getNoteButtons(key) == button and button.origin.x == case.x and button.size.width == case.width)
    end

    prefs.gridXZoom.value = 4
    grid.clearNoteButtons()
    geometry.stepOffset = 0
    modules.host.song.selected_pattern.number_of_lines = 256
    views.canvas.width = 1024
    views.canvas.update = function() end
    views.gridresolution, views.gridresolutiontooltip = {}, {}
    states.updateGridCanvas = true
    grid.fillPianoRoll(true)
    assert(prefs.gridXZoom.value == 4 and geometry.stepOffset == 0)
    assert(views.gridresolution.text == "1/4" and views.gridresolutiontooltip.tooltip == "Grid resolution: 1/4\nZoom: 0.25x")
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
        fill_rect = function(view, x, y, width, height)
            assert(y == 0 and width == 1 and height == 100)
            assert(not recorded.lines[x])
            recorded.lines[x] = view.fill_color
        end,
    }
    prefs.gridVLines = {value = 1}
    geometry.stepOffset = 0
    local primary, embossColor = {}, {}
    for _, sample in ipairs({{80, 1}, {81, 2}, {256, 4}}) do
        local visibleLines, skip = sample[1], sample[2]
        prefs.gridXZoom.value = (visibleLines - 0.25) / geometry.gridWidth
        local pixelsPerLine = views.canvas.width / visibleLines
        local raster = {scale = pixelsPerLine, offset = 0, phase = 0, lpb = 4}
        for _, emboss in ipairs({false, true}) do
            local color, shift = primary, 0
            if emboss then color, shift = embossColor, 1 end
            recorded = {lines = {}}
            modules.dialog.drawVerticalGrid(canvas, visibleLines, 100, color, raster, emboss)
            local draws = 0
            for _ in pairs(recorded.lines) do draws = draws + 1 end
            assert(draws == math.floor(visibleLines / skip) + 1)
            for line = 0, visibleLines do
                local x = math.floor(line * pixelsPerLine + 0.5) + shift
                assert(recorded.lines[x] == (line % skip == 0 and color or nil))
            end
        end
    end

    -- Base and beat passes paint each aligned column once, even with a scrolled raster and odd LPB.
    prefs.oddBarsShadingAmount = {value = 0}
    prefs.outOfNoteScaleShadingAmount = {value = 0}
    modules.colors.shadeColor = function() return primary end
    for _, sample in ipairs({{64, 1}, {256, 5}}) do
        local visibleLines, skip = sample[1], sample[2]
        prefs.gridXZoom.value = visibleLines / geometry.gridWidth
        local pixelsPerLine = geometry.pixelsPerLine(1024)
        local raster = {scale = pixelsPerLine, offset = -1, phase = 0.25, lpb = 5}
        for _, mode in ipairs({2, 3}) do
            prefs.gridVLines.value = mode
            recorded = {lines = {}}
            modules.dialog.drawVerticalGrid(canvas, visibleLines, 100, primary, raster)
            modules.dialog.drawBarBeatGrid(canvas, visibleLines, pixelsPerLine, 100, 5, raster.offset, raster.phase)
            for line = 0, visibleLines do
                local x = math.floor((line - raster.phase) * pixelsPerLine + 0.5)
                assert(recorded.lines[x] == ((line - 1) % skip == 0 and primary or nil))
            end
        end
    end
    prefs.gridVLines.value = 1

    -- Lines near both viewport edges use the same scroll phase and snap to whole pixels.
    geometry.continuousHorizontalZoom = true
    prefs.gridXZoom.value = 63.5 / 64
    geometry.setHorizontalStart(14.25, 256)
    assert(geometry.stepOffset == 14 and geometry.horizontalColumns() == 64)
    local pixelsPerLine = geometry.pixelsPerLine(1024)
    recorded = {lines = {}}
    modules.dialog.drawVerticalGrid(canvas, 64, 100, primary,
        {scale = pixelsPerLine, offset = geometry.stepOffset, phase = geometry.horizontalPhase, lpb = 4})
    assert(recorded.lines[math.floor(0.75 * pixelsPerLine + 0.5)]
        and recorded.lines[math.floor(62.75 * pixelsPerLine + 0.5)])
    grid.drawNotesToGrid({
        {column = 1, line = 15, step = 1, rowIndex = 13, note = 60, len = 1, noteString = "C-4"},
        {column = 1, line = 78, step = 64, rowIndex = 13, note = 60, len = 1, noteString = "C-4"},
    })
    local firstButton = assert(grid.getNoteButtons("1_13_1"))
    local lastButton = assert(grid.getNoteButtons("64_13_1"))
    assert(firstButton.origin.x == 0 and firstButton.size.width == 12)
    assert(lastButton.origin.x == 1012 and lastButton.origin.x + lastButton.size.width == 1024)
    grid.clearNoteButtons()
    geometry.resetHorizontalViewport()
    geometry.stepOffset = 0

    prefs.gridXZoom.value = 4
    local short = {column = 1, line = 2, step = 2, rowIndex = 13, note = 60, len = 1,
        noteString = "C-4", ins = 0}
    local delayed = {column = 1, line = 5, step = 5, rowIndex = 13, note = 60, len = 1,
        noteString = "C-4", ins = 0, dly = 32}
    grid.drawNotesToGrid({short, delayed})
    local shortButton = assert(grid.getNoteButtons("2_13_1"))
    local delayedButton = assert(grid.getNoteButtons("5_13_1"))
    assert(shortButton.origin.x == 4 and shortButton.size.width == 4)
    assert(delayedButton.origin.x == 17 and delayedButton.size.width == 3)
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
    modules.host.isDevelopmentBuild = true
    print = function(report) reports[#reports + 1] = report end
    grid.recordCanvasRender("ghost")
    grid.recordCanvasRender("ghost")
    grid.recordCanvasRender("position")
    grid.recordCanvasRender("ruler")
    grid.recordCanvasRender("ruler")
    grid.flushCanvasMeasurement(os.clock())
    assert(#reports == 2)
    grid.flushCanvasMeasurement(os.clock() + 1)
    assert(#reports == 3 and reports[3]:find("0 background renders, 2 ghost renders, 0 selection renders", 1, true))
    assert(reports[3]:find("1 position bar renders, 2 timeline ruler renders", 1, true))
    print = originalPrint
    modules.host.isDevelopmentBuild = false

    -- Fold from the entire target, including notes beyond the horizontal viewport.
    geometry.noteValue2GridRowOffset = normalRowForNote
    geometry.gridWidth, geometry.stepOffset, geometry.noteOffset = 12, 0, 24
    prefs.gridXZoom.value = 1
    local scaleMethods = modules.music.scaleMethods
    prefs.enableKeyInfo = {value = false}
    prefs.scaleHighlightingMethod, prefs.manualScale = {value = scaleMethods.automatic}, {value = 2}
    prefs.foldOctaveShadingAmount = {value = 0.20}
    prefs.keyboardStyle, prefs.keyLabels = {value = 2}, {value = 1}
    views.key_state_panel, views.foldnotes, views.canvas_ghosttrack = {}, {}, {}
    for row = 1, geometry.gridHeight do views["k" .. row] = {} end
    local song = modules.host.song
    song.selected_pattern.number_of_lines = 48
    song.selected_pattern_index, song.selected_track_index, song.selected_instrument_index = 1, 1, 1
    song.selected_track.visible_note_columns = 0
    modules.colors.colorStepOn, modules.colors.colorDefault = {}, {}
    modules.dialog.noteSlider = {min = 0, max = 120, pagestep = 24, value = 0}
    modules.scale.setScaleHighlighting = function() end
    modules.scale.hasActiveScale = function() return false end
    modules.scale.isRootPitch = function() return false end
    modules.scale.pentatonicAdjustment = function() end
    modules.selection.updateNoteSelection = function() end
    modules.selection.noteSelection = {}
    modules.timeline.notesPlaying = {}
    modules.timeline.refreshPlaybackPosIndicator = function() end
    local gestureActive = false
    modules.mouse.noteGestureActive = function() return gestureActive end
    local patternNotes = {
        {note = 24, len = 2, line = 2, step = 2, column = 1, ins = 0},
        {note = 40, len = 2, line = 48, step = 48, column = 1, ins = 0},
    }
    modules.pattern.readPatternNotes = function() return patternNotes, #patternNotes, {}, 0 end
    grid.toggleFold()
    grid.fillPianoRoll()
    assert(views.foldnotes.color == modules.colors.colorStepOn)
    assert(geometry.noteRowCount() == 20 and not views.k21.visible)
    assert(modules.dialog.noteSlider.max == 20 and modules.dialog.noteSlider.pagestep == 20)
    for octave = 0, 9 do
        local row = octave * 2 + 1
        assert(geometry.gridOffset2NoteValue(row) == octave * 12)
        assert(geometry.gridOffset2NoteValue(row + 1) == octave * 12 + 4)
        assert(geometry.noteValue2GridRowOffset(octave * 12 + 4) == row + 1)
        assert(geometry.noteValue2GridRowOffset(octave * 12 + 1, true) == nil)
    end
    assert(views.k6.text == "E-2" and views.k20.text == "E-9" and views.k20.origin.y == -2)
    assert(grid.getNoteButtons("2_5_1").origin.y == (20 - 5) * geometry.gridStepSizeH - 1)
    assert(math.floor(geometry.noteRowAtY(5)) == 20)
    assert(geometry.noteRowAtY(21 * geometry.gridStepSizeH) == 0)
    assert(geometry.gridOffset2NoteValue(21) == nil)

    local eNote = table.remove(patternNotes)
    grid.fillPianoRoll()
    assert(geometry.noteRowCount() == 20 and views.k6.text == "E-2")
    local cNote = table.remove(patternNotes)
    grid.fillPianoRoll()
    assert(geometry.noteRowCount() == 20 and views.k20.text == "E-9")
    assert(next(grid.noteData) == nil and views.foldnotes.color == modules.colors.colorStepOn)

    -- A new pitch remains in the note model during a gesture and becomes visible on release.
    gestureActive = true
    eNote.note = 43
    patternNotes[1], patternNotes[2] = cNote, eNote
    grid.fillPianoRoll()
    assert(geometry.noteValue2GridRowOffset(43, true) == nil)
    assert(grid.findNoteAt(48, grid.noteRowForIndex(43), 1).note == 43)
    gestureActive = false
    grid.finishFoldGesture()
    assert(states.refreshPianoRollNeeded)
    grid.fillPianoRoll()
    assert(geometry.noteRowCount() == 30)
    assert(geometry.noteValue2GridRowOffset(43, true) and geometry.noteValue2GridRowOffset(40, true))
    local firstPatternNotes = patternNotes

    -- Pattern changes in the same track retain the collected pitch classes.
    song.selected_pattern_index = 2
    patternNotes = {}
    grid.fillPianoRoll()
    assert(geometry.noteRowCount() == 30 and geometry.noteValue2GridRowOffset(40, true))
    patternNotes[1] = {note = 48, len = 1, line = 3, step = 3, column = 1, ins = 0}
    grid.fillPianoRoll()
    assert(geometry.noteRowCount() == 30)
    grid.toggleFold()
    grid.fillPianoRoll()
    assert(views.k6.text == "" and views.k24.origin.y == -2)
    grid.toggleFold()
    grid.fillPianoRoll()
    assert(geometry.noteRowCount() == 10)

    -- After re-enabling, patterns can expand the collected classes again.
    local secondPatternNotes = patternNotes
    song.selected_pattern_index, patternNotes = 1, firstPatternNotes
    grid.fillPianoRoll()
    assert(geometry.noteRowCount() == 20 and geometry.noteValue2GridRowOffset(40, true) == nil)
    song.selected_pattern_index, patternNotes = 2, secondPatternNotes
    grid.fillPianoRoll()
    assert(geometry.noteRowCount() == 20)

    local phraseTarget = {isPhrase = true, columns = {visible_note_columns = 0}, numberOfLines = 48, tpl = 12, lpb = 4}
    modules.host.phraseContext = {}
    modules.host.noteTarget = function() return phraseTarget end
    patternNotes[2] = {note = 61, len = 1, line = 4, step = 4, column = 1, ins = 0}
    patternNotes[3] = {note = 74, len = 1, line = 5, step = 5, column = 1, ins = 0}
    grid.fillPianoRoll()
    assert(geometry.noteRowCount() == 30 and modules.dialog.noteSlider.max - modules.dialog.noteSlider.pagestep == 6)
    geometry.noteOffset = 6
    modules.dialog.syncNoteScrollbar()
    assert(geometry.gridOffset2NoteValue(24) == 110 and modules.dialog.noteSlider.value == 0)
    grid.revealNotePitch(49)
    grid.fillPianoRoll()
    assert(geometry.noteOffset == 6)
    grid.revealNotePitch(0)
    grid.fillPianoRoll()
    assert(geometry.noteOffset == 0 and modules.dialog.noteSlider.value == 6)
    grid.revealNotePitch(110)
    grid.fillPianoRoll()
    assert(geometry.noteOffset == 6 and modules.dialog.noteSlider.value == 0)
    patternNotes = {}
    grid.fillPianoRoll()
    assert(geometry.noteRowCount() == 30 and geometry.noteOffset == 6)
    grid.toggleFold()
    grid.fillPianoRoll()
    grid.toggleFold()
    grid.fillPianoRoll()
    assert(geometry.noteRowCount() == 120 and views.foldnotes.color == modules.colors.colorDefault)

    -- Exercise the scale mode using the same scale detection as Renoise.
    require("pianoroll.scale")(modules)
    views.currentscale = {text = ""}
    prefs.keyForSelectedScale = {value = 1}
    prefs.rootKeyShadingAmount = {value = 0}
    prefs.outOfPentatonicScaleHighlightingAmount = {value = 0}
    modules.colors.shadeColor = function(color) return color end
    modules.colors.alphablendColors = function(color) return color end
    modules.pattern.readPatternNotes = function(_, _, usedNoteIndices)
        for i, note in ipairs(patternNotes) do usedNoteIndices[i] = note.note % 12 end
        return patternNotes, #patternNotes, {}, 0
    end
    local function note(pitch, line)
        return {note = pitch, len = 1, line = line, step = line, column = 1, ins = 0}
    end
    prefs.scaleHighlightingMethod.value = scaleMethods.manual
    grid.fillPianoRoll()
    grid.toggleFold()
    grid.fillPianoRoll()
    assert(geometry.noteRowCount() == 70 and views.foldnotes.bitmap == "Icons/Transport_ChordModeOn.bmp")
    patternNotes = {note(42, 3)}
    gestureActive = true
    grid.fillPianoRoll()
    assert(geometry.noteRowCount() == 70)
    gestureActive = false
    grid.finishFoldGesture()
    grid.fillPianoRoll()
    assert(geometry.noteRowCount() == 71 and geometry.noteValue2GridRowOffset(42, true))
    assert(not geometry.noteValue2GridRowOffset(30, true))
    prefs.keyForSelectedScale.value = 8 -- G major includes F sharp in every octave.
    grid.fillPianoRoll()
    assert(geometry.noteRowCount() == 70 and geometry.noteValue2GridRowOffset(30, true))
    grid.toggleFold()
    grid.fillPianoRoll()
    assert(geometry.noteRowCount() == 120 and views.foldnotes.tooltip == "Fold: Off")

    patternNotes = {}
    prefs.manualScale.value = modules.music.instrumentScales["Blues Major"]
    prefs.keyForSelectedScale.value = 1
    grid.fillPianoRoll()
    assert(views.currentscale.text == "C Blues Maj")
    grid.toggleFold()
    grid.fillPianoRoll()
    assert(geometry.noteRowCount() == 60 and views.foldnotes.tooltip == "Fold: Scale")
    for pitch = 24, 35 do
        assert((geometry.noteValue2GridRowOffset(pitch, true) ~= nil) == modules.scale.noteInScale(pitch))
    end
    grid.toggleFold()
    grid.fillPianoRoll()

    modules.host.phraseContext = nil
    modules.host.noteTarget = function() return require("pianoroll.note_target").forSong(song) end
    local originalCount = table.count
    table.count = function(items)
        local count = 0
        for _ in pairs(items) do count = count + 1 end
        return count
    end
    prefs.scaleHighlightingMethod.value = scaleMethods.automatic
    patternNotes = {note(24, 2), note(28, 3), note(31, 4)}
    grid.fillPianoRoll()
    grid.toggleFold()
    grid.fillPianoRoll()
    assert(views.foldnotes.tooltip == "Fold: Used Notes" and geometry.noteRowCount() == 30)
    grid.toggleFold()
    grid.fillPianoRoll()
    assert(views.currentscale.text == "C Major" and geometry.noteRowCount() == 70)
    song.selected_pattern_index = 3
    patternNotes = {note(25, 2), note(29, 3), note(32, 4)}
    views.currentscale.text = ""
    grid.fillPianoRoll()
    assert(views.currentscale.text == "C Major" and geometry.noteRowCount() == 72)
    song.selected_track_index = 2
    grid.fillPianoRoll()
    assert(views.currentscale.text == "C# Major" and geometry.noteRowCount() == 70)
    song.selected_track_index, patternNotes = 3, {}
    grid.fillPianoRoll()
    assert(views.currentscale.text == "None" and geometry.noteRowCount() == 120)
    patternNotes = {note(24, 2), note(28, 3), note(31, 4)}
    grid.fillPianoRoll()
    assert(views.currentscale.text == "C Major" and geometry.noteRowCount() == 70)
    song.selected_track_index, patternNotes = 4, {note(24, 2), note(25, 3), note(26, 4), note(27, 5)}
    grid.fillPianoRoll()
    assert(views.currentscale.text == "C# Major" and geometry.noteRowCount() == 71)

    -- Renoise forum #478: a panning R1 must survive decoding and the full grid build.
    require("pianoroll.pattern")(modules)
    for _ = 1, 3 do
        if not geometry.foldedRows() then break end
        grid.toggleFold()
        grid.fillPianoRoll(true)
    end
    geometry.noteOffset = 48
    song.selected_track.visible_note_columns = 1
    song.selected_track.column_is_muted = function() return false end
    for line = 1, song.selected_pattern.number_of_lines do
        local column = {note_value = line == 2 and 60 or (line == 4 and 120 or 121),
            instrument_value = line == 2 and 0 or 255, note_string = "C-4",
            volume_string = "..", panning_string = line == 2 and "R1" or "..", delay_string = ".."}
        lines[line] = {note_column = function() return column end}
    end
    grid.fillPianoRoll(true)
    local rawR1
    for _, data in pairs(grid.noteData) do
        if data.line == 2 then rawR1 = data end
    end
    assert(rawR1 and rawR1.pan == modules.pattern.fromRenoiseHex("R1"))
    local marker
    for _, view in ipairs(grid.noteButtons) do
        local owner, isRetrigger = grid.findNoteByButtonId(view.id)
        if isRetrigger and owner == rawR1 then marker = view break end
    end
    assert(marker and marker.visible)
    local oldX = marker.origin.x
    rawR1.line, rawR1.step = 3, 3
    grid.redrawNotes({rawR1})
    assert(marker.visible and marker.origin.x > oldX)
    assert(grid.findNoteByButtonId(marker.id).line == 3)

    local oldInstrumentApi = renoise.Instrument
    renoise.Instrument = {LAYER_NOTE_ON = 1, PHRASES_OFF = 1, PHRASES_PLAY_SELECTIVE = 2, PHRASES_PLAY_KEYMAP = 3}
    local triggerOptions = {scale_mode = "Blues Minor", scale_key = 3}
    song.instruments = {{trigger_options = triggerOptions, phrase_playback_mode = renoise.Instrument.PHRASES_OFF}}
    prefs.scaleHighlightingMethod.value = scaleMethods.instrument
    prefs.keyLabels.value = 2
    assert(modules.scale.instrumentScaleChanged())
    grid.fillPianoRoll()
    assert(views.currentscale.text == "D Blues Min")
    local dRow = assert(geometry.noteValue2GridRowOffset(50))
    assert(views["k" .. dRow].text == "D-4")
    triggerOptions.scale_mode, triggerOptions.scale_key = "Blues Major", 1
    assert(modules.scale.instrumentScaleChanged())
    grid.fillPianoRoll()
    assert(views.currentscale.text == "C Blues Maj" and views["k" .. dRow].text == "")
    prefs.keyLabels.value = 1

    -- Drumkit Fold retains all pads, labels current notes, and falls back on mixed patterns.
    local function observable()
        return {
            add_notifier = function(self, callback) assert(not self.callback) self.callback = callback end,
            remove_notifier = function(self, callback) assert(self.callback == callback) self.callback = nil end,
        }
    end
    local kick = {name = "Kick", name_observable = observable()}
    local snare, unnamed = {name = "Snare"}, {name = ""}
    local kickMapping = {sample = kick, base_note = 53, note_range = {60, 60}}
    local snareMapping = {sample = snare, base_note = 61, note_range = {61, 61}}
    local lastMapping = {sample = unnamed, base_note = 62, note_range = {62, 62}}
    local mappings = {snareMapping, lastMapping, kickMapping}
    local mappingChanges = observable()
    local mappingReads = 0
    local phraseModeChanges, phraseListChanges = observable(), observable()
    local kitInstrument = setmetatable({samples = {kick, snare, unnamed}, sample_mappings_observable = mappingChanges,
        phrases = {}, phrases_observable = phraseListChanges,
        phrase_playback_mode = renoise.Instrument.PHRASES_OFF, phrase_playback_mode_observable = phraseModeChanges}, {
        __index = function(_, key)
            if key == "sample_mappings" then
                mappingReads = mappingReads + 1
                return {mappings}
            end
        end,
    })
    song.instruments = {kitInstrument, {}}
    prefs.scaleHighlightingMethod.value, prefs.manualScale.value = scaleMethods.manual, 2
    prefs.keyboardStyle.value = 1
    modules.colors.colorList, modules.colors.colorKeyWhite, modules.colors.colorKeyBlack = {}, {}, {}
    local shadedOctaveColor = {}
    modules.colors.shadeColor = function(color, shade)
        return color == modules.colors.colorKeyWhite and shade == 0.20 and shadedOctaveColor or color
    end
    local function assertFlatFoldColors()
        assert(grid.neutralFold)
        local seen = {}
        for row = 1, geometry.visibleNoteRows() do
            local pitch = geometry.gridOffset2NoteValue(row)
            local octave = math.floor(pitch / 12)
            local color = octave % 2 == 0 and modules.colors.colorKeyWhite or shadedOctaveColor
            assert(modules.colors.defaultColor["k" .. row] == color and views["k" .. row].align == "right")
            seen[color] = true
        end
        assert(seen[modules.colors.colorKeyWhite] and seen[shadedOctaveColor])
    end
    local function assertKit()
        assert(geometry.noteRowCount() == 3 and not views.k4.visible)
        assert(views.k1.text == kick.name and views.k2.text == "Snare" and views.k3.text == "Sample 3")
        for row = 1, 3 do assert(modules.colors.defaultColor["k" .. row] == modules.colors.colorList) end
        assert(views.foldnotes.bitmap == "Icons/Library.bmp" and views.foldnotes.tooltip == "")
    end
    local function noteButtonText(line)
        for key, data in pairs(grid.noteData) do
            if data.line == line then return assert(grid.getNoteButtons(key)).text end
        end
    end
    grid.fillPianoRoll(nil, true)
    assertKit()
    assert(noteButtonText(2) == "Kick")
    local cachedNotifier = kick.name_observable.callback
    local cachedReads = mappingReads
    geometry.stepOffset = 1
    grid.fillPianoRoll(true)
    assert(mappingReads == cachedReads)
    geometry.stepOffset = 0
    kick.name = "Deep Kick"
    cachedNotifier()
    assert(modules.session.refreshStates.refreshPianoRollNeeded)
    grid.fillPianoRoll(true)
    assertKit()
    assert(noteButtonText(2) == "Deep Kick")

    grid.toggleFold(true)
    grid.fillPianoRoll()
    assert(geometry.noteRowCount() == 120 and views.foldnotes.tooltip == "Fold: Off")
    assert(noteButtonText(2) == "C-4")
    song.selected_pattern_index = song.selected_pattern_index + 1
    grid.fillPianoRoll()
    assert(views.foldnotes.tooltip == "Fold: Off")
    grid.toggleFold()
    grid.fillPianoRoll()
    assertKit()
    grid.toggleFold()
    grid.fillPianoRoll()
    assert(views.foldnotes.tooltip == "Fold: Used Notes")
    assertFlatFoldColors()
    prefs.keyboardStyle.value = 2
    grid.fillPianoRoll()
    assert(modules.colors.defaultColor.k1 == modules.colors.colorList and views.k1.align == "left")
    prefs.keyboardStyle.value = 1
    grid.toggleFold()
    grid.fillPianoRoll()
    assert(views.foldnotes.tooltip == "Fold: Scale")
    assertFlatFoldColors()
    grid.toggleFold(true)
    grid.resetDrumKit()
    assert(not kick.name_observable.callback and not mappingChanges.callback and not phraseListChanges.callback)
    grid.fillPianoRoll(nil, true)
    assertKit()

    local emptyLine = lines[5]
    local mixedNote = {note_value = 61, instrument_value = 1, note_string = "C#4",
        volume_string = "..", panning_string = "..", delay_string = ".."}
    lines[5] = {note_column = function() return mixedNote end}
    grid.fillPianoRoll(true)
    assert(geometry.noteRowCount() == 120 and views.foldnotes.tooltip == "Fold: Off")
    assert(noteButtonText(2) == "C-4" and noteButtonText(5) == "C#4")
    grid.toggleFold()
    grid.fillPianoRoll()
    assert(views.foldnotes.tooltip == "Fold: Used Notes")
    grid.toggleFold(true)
    lines[5] = emptyLine
    kickMapping.note_range = {59, 60}
    mappingChanges.callback()
    grid.fillPianoRoll(nil, true)
    assert(views.foldnotes.tooltip == "Fold: Off")
    kickMapping.note_range = {60, 60}
    mappingChanges.callback()
    grid.fillPianoRoll(nil, true)
    assertKit()

    lastMapping.sample = snare
    mappingChanges.callback()
    grid.fillPianoRoll(nil, true)
    assert(views.foldnotes.tooltip == "Fold: Off")
    lastMapping.sample, lastMapping.base_note, lastMapping.note_range = unnamed, 64, {64, 64}
    mappingChanges.callback()
    grid.fillPianoRoll(nil, true)
    assertKit()
    assert(geometry.gridOffset2NoteValue(3) == 64)
    kitInstrument.phrase_playback_mode = renoise.Instrument.PHRASES_PLAY_SELECTIVE
    phraseModeChanges.callback()
    grid.fillPianoRoll()
    assertKit()
    kitInstrument.phrase_playback_mode = renoise.Instrument.PHRASES_PLAY_KEYMAP
    phraseModeChanges.callback()
    grid.fillPianoRoll()
    assertKit()
    kitInstrument.phrases[1] = {}
    phraseListChanges.callback()
    grid.fillPianoRoll()
    assert(views.foldnotes.tooltip == "Fold: Off" and noteButtonText(2) == "C-4")
    kitInstrument.phrase_playback_mode = renoise.Instrument.PHRASES_PLAY_SELECTIVE
    phraseModeChanges.callback()
    grid.fillPianoRoll(nil, true)
    assert(views.foldnotes.tooltip == "Fold: Off")
    kitInstrument.phrases[1] = nil
    phraseListChanges.callback()
    grid.fillPianoRoll()
    grid.toggleFold()
    grid.fillPianoRoll()
    assertKit()
    kitInstrument.phrases[1] = {}
    phraseListChanges.callback()
    lastMapping.base_note, lastMapping.note_range = 62, {62, 62}
    kitInstrument.phrase_playback_mode = renoise.Instrument.PHRASES_OFF
    phraseModeChanges.callback()
    lines[2] = emptyLine
    grid.fillPianoRoll(nil, true)
    assertKit()
    assert(next(grid.noteData) == nil)
    grid.resetDrumKit()
    local noteOffMappingChanges = observable()
    kitInstrument.sample_mappings_observable = {mappingChanges, noteOffMappingChanges}
    grid.fillPianoRoll(nil, true)
    assertKit()
    assert(mappingChanges.callback and noteOffMappingChanges.callback)
    noteOffMappingChanges.callback()
    assert(modules.session.refreshStates.refreshPianoRollNeeded)
    local kickLayer = {name = "Sub Kick"}
    kitInstrument.samples[4] = kickLayer
    mappings[4] = {sample = kickLayer, note_range = {60, 60}}
    mappings[5] = {sample = {name = "Kick"}, note_range = {60, 60}}
    kick.name = "Kick"
    mappingChanges.callback()
    grid.fillPianoRoll(nil, true)
    assert(geometry.noteRowCount() == 3 and views.k1.text == "Kick / Sub Kick")

    local patternTarget = modules.host.noteTarget
    local phraseLines = {}
    for line = 1, 24 do phraseLines[line] = emptyLine end
    local phraseColumns = {visible_note_columns = 1, instrument_column_visible = true,
        column_is_muted = function() return false end}
    local phraseTarget = {isPhrase = true, columns = phraseColumns, sequence = {lines = phraseLines},
        instrument = kitInstrument, numberOfLines = 24, tpl = 12, lpb = 4}
    modules.host.phraseContext = {valid = true, instrument = kitInstrument}
    modules.host.noteTarget = function() return phraseTarget end
    local tambourine = {name = "Tambourine", name_observable = observable()}
    kitInstrument.samples[5] = tambourine
    local function phraseLine(pitch, instrument, label)
        local cell = {note_value = pitch, instrument_value = instrument, note_string = label,
            volume_string = "..", panning_string = "..", delay_string = ".."}
        return {note_column = function() return cell end}
    end
    for _, mode in ipairs({renoise.Instrument.PHRASES_OFF, renoise.Instrument.PHRASES_PLAY_SELECTIVE,
            renoise.Instrument.PHRASES_PLAY_KEYMAP}) do
        kitInstrument.phrase_playback_mode = mode
        phraseLines[2], phraseLines[5], phraseLines[8] = emptyLine, emptyLine, emptyLine
        grid.fillPianoRoll(nil, true)
        assert(geometry.noteRowCount() == 3 and views.foldnotes.bitmap == "Icons/Library.bmp")
        assert(next(grid.noteData) == nil and not phraseModeChanges.callback)

        phraseLines[2] = phraseLine(60, 1, "C-5")
        phraseLines[5] = phraseLine(66, 4, "F#5")
        phraseLines[8] = phraseLine(68, 255, "G#5")
        grid.fillPianoRoll()
        assert(geometry.noteRowCount() == 5 and views.k1.text == "Kick / Sub Kick")
        assert(geometry.gridOffset2NoteValue(4) == 66 and views.k4.text == "")
        assert(geometry.gridOffset2NoteValue(5) == 68 and views.k5.text == "")
        assert(noteButtonText(2) == "Snare" and noteButtonText(5) == "Tambourine" and noteButtonText(8) == "G#5")
        assert(phraseLines[2]:note_column(1).instrument_value == 1)
        assert(phraseLines[5]:note_column(1).instrument_value == 4)
    end
    tambourine.name = "Shaker"
    tambourine.name_observable.callback()
    grid.fillPianoRoll(true)
    assert(noteButtonText(5) == "Shaker")
    phraseColumns.instrument_column_visible = false
    grid.fillPianoRoll(true)
    assert(noteButtonText(2) == "Kick / Sub Kick" and noteButtonText(5) == "F#5")
    modules.host.phraseContext = nil
    modules.host.noteTarget = patternTarget
    grid.fillPianoRoll(nil, true)
    assert(geometry.noteRowCount() == 120 and views.foldnotes.tooltip == "Fold: Off")
    assert(phraseModeChanges.callback and not tambourine.name_observable.callback)
    grid.resetDrumKit()
    renoise.Instrument = oldInstrumentApi
    table.count = originalCount
end

testRedraw()

local function testGridBackgroundBuffer()
    local redraws = 0
    local counts = {}
    local canvas = {origin = {x = 0, y = 0}, update = function() redraws = redraws + 1 end}
    local target = {numberOfLines = 256, lpb = 4}
    local modules = {
        host = {noteTarget = function() return target end, song = {selected_sequence_index = 2}},
        grid = {},
        geometry = {gridWidth = 16, gridStepSizeW = 10, gridStepSizeH = 10, noteOffset = 0},
        dialog = {vbw = {canvas = canvas}, stepSlider = {min = 0, value = 0}},
        settings = {preferences = {gridXZoom = {value = 1}}},
        session = {refreshStates = {}},
        profiler = {active = true, count = function(name) counts[name] = (counts[name] or 0) + 1 end},
    }
    require("pianoroll.geometry")(modules)
    require("pianoroll.ui.dialog")(modules)
    local geometry, dialog = modules.geometry, modules.dialog
    geometry.continuousHorizontalZoom = true
    dialog.refreshGridBackground()
    assert(redraws == 1 and canvas.width == 260 and canvas.origin.x == -40)

    dialog.setHorizontalScrollStart(0.23)
    assert(modules.session.refreshStates.refreshPianoRollNeeded and not modules.session.refreshStates.updateGridCanvas)
    dialog.refreshGridBackground()
    assert(redraws == 1 and canvas.origin.x == -42)
    assert(counts["canvas.update.grid"] == 1 and counts["canvas.move.grid"] == 2)
    geometry.noteOffset = 1
    dialog.refreshGridBackground()
    assert(redraws == 1 and canvas.origin.y == -110)
    dialog.setHorizontalScrollStart(7)
    dialog.refreshGridBackground()
    assert(redraws == 2 and canvas.origin.x == -10 and canvas.width == 260)
    assert(counts["grid.rebuild.new_canvas"] == 1 and counts["grid.rebuild.buffer_miss"] == 1)
    dialog.setHorizontalScrollStart(14)
    dialog.refreshGridBackground()
    assert(redraws == 2 and canvas.origin.x == -80 and counts["grid.scroll.steps"] == 3)
    local leftWindow = geometry.gridRasterWindow(160, 10, 140, -1)
    assert(leftWindow.canvasWidth == 260 and leftWindow.pixel == 50 and leftWindow.lastPixel == 310)
    modules.settings.preferences.gridXZoom.value = 2
    dialog.refreshGridBackground()
    assert(redraws == 3)
    dialog.refreshGridBackground(true)
    assert(redraws == 4)
    assert(counts["grid.rebuild.scale"] == 1 and counts["grid.rebuild.forced"] == 1)

    geometry.setHorizontalStart(0, target.numberOfLines)
    local requests = 0
    local active = {index = 2, start = 32}
    local slots = {{index = 1, start = 0}, active}
    geometry.songView = {
        enabled = function() return true end,
        activeSlot = function() return active end,
        total = 256,
        visibleSlots = function(first, last)
            assert(first < active.start and last > active.start + geometry.horizontalSpan())
            return slots
        end,
        refreshPreviews = function(_, _, bufferedSlots)
            assert(bufferedSlots == slots)
            requests = requests + 1
        end,
    }
    dialog.refreshGridBackground()
    assert(redraws == 5 and requests == 1)
    geometry.setHorizontalStart(1.3, target.numberOfLines)
    geometry.noteOffset = 2
    dialog.refreshGridBackground()
    assert(redraws == 5 and requests == 1)
    geometry.noteOffset = 13
    dialog.refreshGridBackground()
    assert(redraws == 6 and requests == 2)

    -- Repeated page-sized moves extend the buffer in that direction only.
    geometry.songView = nil
    modules.settings.preferences.gridXZoom.value = 1
    geometry.setHorizontalStart(0, target.numberOfLines)
    dialog.refreshGridBackground()
    geometry.setHorizontalStart(16, target.numberOfLines)
    dialog.refreshGridBackground()
    assert(redraws == 8 and canvas.width == 260)
    geometry.setHorizontalStart(32, target.numberOfLines)
    dialog.refreshGridBackground()
    assert(redraws == 9 and canvas.width == 340 and counts["grid.rebuild.extended_reserve"] == 1)
    geometry.setHorizontalStart(48, target.numberOfLines)
    dialog.refreshGridBackground()
    assert(redraws == 9 and counts["grid.scroll.jump_at_least_viewport"] == 3)

    modules.grid.neutralFold = true
    dialog.refreshGridBackground()
    assert(redraws == 10)
    dialog.refreshGridBackground()
    assert(redraws == 10)
    modules.grid.neutralFold = false
    dialog.refreshGridBackground()
    assert(redraws == 11)
end

testGridBackgroundBuffer()
