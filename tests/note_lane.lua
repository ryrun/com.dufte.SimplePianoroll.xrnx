local function view(properties)
    properties.origin = {x = 0, y = 0}
    properties.size = {width = properties.width, height = properties.height}
    if properties.visible == nil then properties.visible = true end
    properties.children = {properties[1]}
    properties.views = properties.children
    function properties:add_child(child) self.children[#self.children + 1] = child end
    function properties:remove_child(child)
        for index, value in ipairs(self.children) do
            if child == value then table.remove(self.children, index) return end
        end
        error("Unknown lane child")
    end
    return properties
end

local canvasUpdates, overlayUpdates, undoCount, delayReads = 0, 0, 0, 0
local buttonCount = 0
local vb = {stack = function(_, props) return view(props) end}
vb.column, vb.popup, vb.space, vb.row = vb.stack, vb.stack, vb.stack, vb.stack
function vb:button(props)
    buttonCount = buttonCount + 1
    props.creationOrder = buttonCount
    return view(props)
end
function vb:canvas(props)
    function props:update()
        if self.mode == "plain" then canvasUpdates = canvasUpdates + 1 else overlayUpdates = overlayUpdates + 1 end
    end
    return view(props)
end

local sequence, columns = {lines = {}}, {
    visible_note_columns = 2,
    volume_column_visible = true, panning_column_visible = true, delay_column_visible = true,
}
local target = {sequence = sequence, columns = columns, tpl = 12, numberOfLines = 64}
local pen = true
local colors = {{20, 40, 60}, {80, 90, 100}}
local input = {modifier = {}}
function input.updatePointerModifiers(flags) input.modifier.keyControl = flags.control end
local modules = {
    host = {song = {selected_sequence_index = 1}, noteTarget = function() return target end,
        canEditNotes = function() return true end},
    dialog = {vb = vb, vbw = {note_lane_toggle = {}}},
    geometry = {gridWidth = 10, gridStepSizeW = 10, noteOffset = 48},
    grid = {noteData = {}, noteOnStep = {}, recordCanvasRender = function() end},
    colors = {colorBaseGridColor = {12, 12, 12}, colorStepOn = {40, 50, 60}},
    settings = {preferences = {showNoteLane = {value = false}, gridXZoom = {value = 1},
        gridVLines = {value = 2}, gridEmbossEffectAmount = {value = 0},
        outOfNoteScaleShadingAmount = {value = 0.1}, oddBarsShadingAmount = {value = 0.2}}},
    controls = {checkMode = function() return pen end},
    input = input,
    selection = {noteSelection = {}},
    timeline = {},
    editor = {setUndoDescription = function() undoCount = undoCount + 1 end},
    session = {refreshStates = {}},
    auxiliaryUi = {vbwp = {show_note_lane = {}}},
    noteLane = {},
    pattern = {},
}
local grid, geometry, selection = modules.grid, modules.geometry, modules.selection
local lane = modules.noteLane
require("pianoroll.geometry")(modules)
require("pianoroll.pattern")(modules)
require("pianoroll.ui.note_lane")(modules)
local delay = geometry.noteStartDelay
function geometry.noteStartDelay(...)
    delayReads = delayReads + 1
    return delay(...)
end
function grid.noteRowForIndex(note) return note end
function grid.findNoteAt(step, pitch, column)
    for _, note in pairs(grid.noteData) do
        if note.step == step and note.note == pitch and note.column == column then return note end
    end
end
function grid.getNoteButtons(key)
    local note = grid.noteData[key]
    return note and {color = colors[note.ins]}
end
function selection.noteInSelection(note)
    for index, selected in ipairs(selection.noteSelection) do
        if selected.line == note.line and selected.column == note.column then return index end
    end
end
function selection.updateNoteSelection(notes, clear)
    assert(clear)
    local old = selection.noteSelection
    selection.noteSelection = notes or {}
    for _, note in ipairs(old) do
        if not selection.noteInSelection(note) then modules.colors.setNoteColor(note, nil, false) end
    end
    for _, note in ipairs(selection.noteSelection) do modules.colors.setNoteColor(note, nil, true) end
end
function modules.colors.setNoteColor(note, _, selected) lane.setNoteColor(note, colors[note.ins], selected) end
modules.colors.colorNoteVelocity = function(_, _, _, instrument) return colors[instrument] end

local function addNote(line, column, volume, pan, instrument, delay)
    local row = sequence.lines[line] or {cells = {}, note_column = function(self, index) return self.cells[index] end}
    sequence.lines[line] = row
    local cell = {note_value = 57 + column, volume_string = volume, panning_string = pan}
    row.cells[column] = cell
    local key = line .. "_" .. column
    grid.noteData[key] = {
        idx = key, step = line, line = line, column = column, note = cell.note_value, ins = instrument,
        vel = modules.pattern.fromRenoiseHex(volume) or 255, pan = modules.pattern.fromRenoiseHex(pan) or 255,
        dly = delay or 0,
    }
    return cell
end

local first = addNote(1, 1, "..", "..", 1)
local effect = addNote(3, 1, "C6", "Q6", 2)
local low = addNote(5, 1, "20", "00", 1)
local high = addNote(5, 2, "60", "80", 2)
local last = addNote(9, 1, "30", "40", 1, 128)
local leftDivider = lane.createDivider("note_lane_left_divider", 80)
local gridDivider = lane.createDivider("note_lane_grid_divider", 160)
modules.dialog.vbw.note_lane_left_divider, modules.dialog.vbw.note_lane_grid_divider = leftDivider, gridDivider
local modes = lane.createModePanel(80, 80)
local graph = lane.createView(160, 80)
local function event(kind, x, y, shift, control, button, meta, alt)
    button = button or "left"
    graph.mouse_handler({
        type = kind, position = {x = x, y = y}, button = button,
        modifier_flags = {shift = shift, control = control, meta = meta, alt = alt},
        button_flags = {[button] = kind ~= "up"},
    })
end
local function click(x, y, shift)
    event("down", x, y, shift)
    event("up", x, y, shift)
end
local function marker(index)
    local views = {}
    for _, layer in ipairs(graph.children[2].children) do
        for _, child in ipairs(layer.children) do views[#views + 1] = child end
    end
    table.sort(views, function(a, b) return a.creationOrder < b.creationOrder end)
    return views[index]
end
local function handle(index) return marker(index * 2) end

lane.refresh()
assert(delayReads == 0 and canvasUpdates == 0 and #graph.children == 0)
lane.setVisible(true)
lane.refresh()
assert(graph.visible and modes.visible and modules.auxiliaryUi.vbwp.show_note_lane.value)
assert(leftDivider.visible and gridDivider.visible and gridDivider.height == 6)
local firstBar = marker(1)
assert(handle(1).size.width == 10 and firstBar.size.width == 6)
assert(firstBar.origin.y + firstBar.size.height == graph.height)
assert(canvasUpdates == 1 and delayReads == 5)
assert(handle(1).origin.x == 0 and handle(1).origin.y == 1) -- Empty velocity is 127.
assert(handle(2).origin.x == 40 and handle(2).tooltip:find("C6", 1, true))
assert(handle(3).color == colors[1] and handle(4).color == colors[2])
assert(handle(5).origin.x == 136) -- The delay column shifts the start by half a line.

-- A rectangle around the high handle misses the low handle at the same X.
event("move", 66, 22)
assert(graph.cursor == "pencil")
event("down", 60, 16, false, true)
event("drag", 70, 26, false, true)
local overlay = graph.children[3]
assert(overlay.visible and overlay.mode == "transparent" and overlayUpdates == 2 and canvasUpdates == 1)
local path = {}
local function recordPoint(_, x, y) path[#path + 1] = x .. "," .. y end
local context = {
    begin_path = function() end,
    move_to = recordPoint,
    line_to = recordPoint,
    stroke = function(view)
        assert(view.line_width == 2 and view.stroke_color == modules.colors.colorStepOn)
    end,
}
overlay.render(context)
assert(table.concat(path, " ") == "60,16 70,16 70,26 60,26 60,16")
event("up", 70, 26, false, true)
assert(#selection.noteSelection == 1 and selection.noteSelection[1].column == 2)
assert(not overlay.visible and high.volume_string == "60")
event("down", 54, 38)
assert(handle(4).origin.y == 35) -- 10 pixels left of the bar.
event("drag", 80, 38)
assert(high.volume_string == "60") -- Preview before the single committed undo action.
event("up", 80, 38)
assert(high.volume_string == "43" and low.volume_string == "20" and effect.volume_string == "C6")
assert(undoCount == 1 and canvasUpdates == 1)
event("down", 22, 38, false, false, "right")
assert(#selection.noteSelection == 0)
-- macOS Control-click can arrive as a right-button gesture with the meta flag.
event("down", 60, 34, false, false, "right", true)
event("drag", 70, 43, false, false, "right", true)
event("up", 70, 43, false, false, "right", true)
assert(#selection.noteSelection == 1 and selection.noteSelection[1].column == 2)
event("down", 22, 38, false, false, "right")

-- A ramp commits all changed notes together and preserves the effect field.
click(0, 76)
assert(first.volume_string == "01" and undoCount == 2)
click(136, 4, true)
assert(low.volume_string == "3C" and high.volume_string == "3C" and last.volume_string == "7F")
assert(undoCount == 3 and effect.volume_string == "C6" and canvasUpdates == 1)
click(136, 76)
click(0, 4, true)
assert(first.volume_string == "7F" and last.volume_string == "01" and low.volume_string == "44")
assert(undoCount == 5)

modes.children[1].notifier(2)
assert(canvasUpdates == 2 and handle(1).origin.y == 37) -- Empty pan is centered.
assert(handle(2).tooltip:find("Q6", 1, true))
assert(handle(3).origin.y == 1 and handle(4).origin.y == 73)
local leftPanBar, rightPanBar = marker(5), marker(7)
assert(leftPanBar.origin.y + leftPanBar.size.height == 42 and rightPanBar.origin.y == 38)
pen = false
event("move", 58, 4)
assert(graph.cursor == "resize_vertical")
event("move", 79, 4)
assert(graph.cursor == "resize_vertical")
event("down", 66, 4)
event("drag", 66, 76)
event("up", 66, 76)
assert(low.panning_string == "80" and effect.panning_string == "Q6" and undoCount == 6)

-- The lane moves its raster at the same snapped pixel as the Piano Grid.
local previousOrigin = graph.children[1].origin.x
geometry.horizontalPhase = 0.23
lane.refresh()
assert(canvasUpdates == 2 and graph.children[1].origin.x == previousOrigin - 4)
lane.refresh()
assert(canvasUpdates == 2)
local previousReads = delayReads
geometry.noteOffset = 49
lane.refresh(true)
assert(delayReads == previousReads and canvasUpdates == 2)
geometry.stepOffset = 12
lane.refresh()
assert(canvasUpdates == 3)

-- Switching to another target clears the old gesture and removes old markers.
pen = true
sequence = {lines = {}}
target = {isPhrase = true, sequence = sequence, columns = columns, tpl = 12, numberOfLines = 64}
grid.noteData = {}
geometry.stepOffset, geometry.horizontalPhase = 0, 0
local phrase = addNote(1, 1, "..", "00", 2)
lane.refresh()
assert(handle(1).visible and not handle(2).visible)
click(16, 76, true) -- 10 pixels right of the 6-pixel bar.
assert(phrase.panning_string == "80" and undoCount == 7)
local rendersBeforeDisable = canvasUpdates
lane.setVisible(false)
lane.setNoteColor(grid.noteData["1_1"], colors[1])
previousReads = delayReads
lane.refresh()
event("down", 0, 0)
assert(not graph.visible and not modes.visible and #graph.children == 0)
assert(not leftDivider.visible and not gridDivider.visible)
assert(delayReads == previousReads and canvasUpdates == rendersBeforeDisable and undoCount == 7)

-- Nearby delayed notes are separate targets even inside the same brush hit zone.
sequence = {lines = {}}
target = {sequence = sequence, columns = columns, tpl = 12, numberOfLines = 6}
grid.noteData = {}
local sharedStart = addNote(5, 1, "..", "00", 1)
local delayedStart = addNote(5, 2, "..", "00", 2, 16)
click(67, 40) -- Disabled lane leaves both notes untouched.
assert(sharedStart.panning_string == "00" and delayedStart.panning_string == "00")
lane.setVisible(true)
lane.refresh()
click(67, 40)
assert(sharedStart.panning_string == "40" and delayedStart.panning_string == "00")

-- A follow-up ramp starts at the release point of the previous gesture.
event("down", 10, 25)
event("drag", 25, 45)
event("up", 35, 50)
event("down", 67, 15, true)
path = {}
graph.children[3].render({
    begin_path = function() end, move_to = recordPoint, line_to = recordPoint, stroke = function() end,
})
assert(table.concat(path, " ") == "35,50 67,15")
event("up", 67, 15, true)
local storedPan = tonumber(sharedStart.panning_string, 16)
local storedY = math.floor(4 + storedPan / 128 * 72 + 0.5)
assert(storedY ~= 15)
event("down", 100, 25, true)
path = {}
graph.children[3].render({
    begin_path = function() end, move_to = recordPoint, line_to = recordPoint, stroke = function() end,
})
assert(table.concat(path, " ") == "67," .. storedY .. " 100,25")
event("up", 100, 25, true)

-- Song Sequence separators extend through inactive patterns on both sides.
require("pianoroll.ui.dialog")(modules)
local dialog, songView = modules.dialog, geometry.songView
local preferences = modules.settings.preferences
local function layoutObservable()
    local notifier
    return {
        add_notifier = function(_, callback) notifier = callback end,
        remove_notifier = function() notifier = nil end,
        notify = function() notifier() end,
    }
end
local song = modules.host.song
song.selected_sequence_index = 3
song.patterns = {}
for index, length in ipairs({3, 2, 6, 2, 2, 6}) do
    song.patterns[index] = {number_of_lines = length, number_of_lines_observable = layoutObservable()}
end
song.patterns_observable = layoutObservable()
song.sequencer = {pattern_sequence = {1, 2, 3, 4, 5, 6}, pattern_sequence_observable = layoutObservable()}
preferences.songSequenceView = {value = true}
preferences.gridXZoom.value, geometry.continuousHorizontalZoom = 1.27, true
target.lpb = 4
songView.sync()
songView.setStart(2.23)
lane.refresh()
local background = graph.children[1]
local horizontalLineColor = {8, 8, 8}
modules.colors.shadeColor = function(color, shade) return shade == 0.35 and horizontalLineColor or color end
local drawVerticalGrid = dialog.drawVerticalGrid
dialog.drawVerticalGrid = function(context, lines, height, color, raster, emboss)
    local laneX = background.origin.x + geometry.lineToX(-raster.offset, raster.scale, raster.phase)
    assert(math.abs(laneX + geometry.gridViewportPixel(raster.scale)) < 1e-9)
    drawVerticalGrid(context, lines, height, color, raster, emboss)
end
dialog.drawBarBeatGrid = function(_, _, scale, _, lpb, offset, phase)
    local laneX = background.origin.x + geometry.lineToX(-offset, scale, phase)
    assert(lpb == 4 and math.abs(laneX + geometry.gridViewportPixel(scale)) < 1e-9)
end
local function assertSongBackground(starts, centerTop, centerHeight)
    local scale = geometry.pixelsPerLine(graph.width)
    local viewport = geometry.gridViewportPixel(scale)
    local songOffset = songView.activeSlot().start
    local shadeRects, boundaries, horizontalLines = {}, {}, {}
    local highlights, verticalHighlights = {}, 0
    background.render({
        size = {width = background.width},
        fill_rect = function(context, x, y, w, h)
            if context.fill_color == horizontalLineColor then
                assert(x == 0 and w == background.width)
                horizontalLines[#horizontalLines + 1] = {y, h}
            end
            if context.fill_color[1] == 255 then
                assert(context.fill_color[4] == 30 * preferences.gridEmbossEffectAmount.value)
                if h == 1 then
                    assert(x == 0 and w == background.width)
                    highlights[#highlights + 1] = y
                else
                    assert(w == 1 and h == graph.height)
                    verticalHighlights = verticalHighlights + 1
                end
            end
            if context.fill_color[4] == 78 then shadeRects[#shadeRects + 1] = {x, w} end
            if context.fill_color[1] == 76 then
                assert(w == 1 and h == graph.height)
                boundaries[#boundaries + 1] = x + background.origin.x
            end
        end,
    })
    local activeStart = -viewport - background.origin.x
    local activeEnd = activeStart + target.numberOfLines * scale
    assert(#shadeRects == 2 and shadeRects[1][1] == 0 and math.abs(shadeRects[1][2] - activeStart) < 1e-9)
    assert(math.abs(shadeRects[2][1] - activeEnd) < 1e-9)
    assert(math.abs(shadeRects[2][2] - (background.width - activeEnd)) < 1e-9)
    assert(#boundaries == #starts)
    for index, start in ipairs(starts) do
        assert(boundaries[index] == math.floor((start - songOffset) * scale + 0.5) - viewport)
    end
    assert(#horizontalLines == 3)
    assert(horizontalLines[1][1] == 20 and horizontalLines[1][2] == 1)
    assert(horizontalLines[2][1] == centerTop and horizontalLines[2][2] == centerHeight)
    assert(horizontalLines[3][1] == 60 and horizontalLines[3][2] == 1)
    if preferences.gridEmbossEffectAmount.value > 0 then
        assert(verticalHighlights > 0 and #highlights == 3)
        for index, line in ipairs(horizontalLines) do assert(highlights[index] == line[1] + line[2]) end
    else
        assert(verticalHighlights == 0 and #highlights == 0)
    end
end
assertSongBackground({0, 3, 5, 11, 13, 15}, 39, 2)
local previousSongUpdates, previousOrigin = canvasUpdates, background.origin.x
songView.setStart(2.57)
lane.refresh()
assert(canvasUpdates == previousSongUpdates and background.origin.x ~= previousOrigin)
assertSongBackground({0, 3, 5, 11, 13, 15}, 39, 2)

-- Moving a boundary without changing the song length or active pattern invalidates the buffer.
song.patterns[4].number_of_lines, song.patterns[5].number_of_lines = 3, 1
song.patterns[4].number_of_lines_observable.notify()
song.patterns[5].number_of_lines_observable.notify()
songView.sync()
assert(songView.total == 21 and songView.activeSlot().start == 5)
lane.refresh()
assert(canvasUpdates == previousSongUpdates + 1)
assertSongBackground({0, 3, 5, 11, 14, 15}, 39, 2)
modes.children[1].notifier(1)
assertSongBackground({0, 3, 5, 11, 14, 15}, 40, 1)
modes.children[1].notifier(2)

local beforeEmboss = canvasUpdates
preferences.gridEmbossEffectAmount.value = 0.5
lane.refresh()
assert(canvasUpdates == beforeEmboss + 1)
assertSongBackground({0, 3, 5, 11, 14, 15}, 39, 2)
songView.setStart(2.83)
lane.refresh()
assert(canvasUpdates == beforeEmboss + 1)
modes.children[1].notifier(1)
assertSongBackground({0, 3, 5, 11, 14, 15}, 40, 1)
modes.children[1].notifier(2)
preferences.gridEmbossEffectAmount.value = 0

-- Both single patterns and phrases shade only the portion beyond their length.
local function assertStandaloneShade(length)
    local fillCount = 0
    local expectedX = (length * 16) - geometry.gridViewportPixel(16) - background.origin.x
    background.render({
        size = {width = background.width},
        begin_path = function() end, move_to = function() end, line_to = function() end, stroke = function() end,
        fill_rect = function(context, x, _, w)
            assert(context.fill_color[4] ~= 78 and context.fill_color[1] ~= 76)
            if context.fill_color[4] == 125 then
                fillCount = fillCount + 1
                assert(x == expectedX and w == background.width - expectedX)
            end
        end,
    })
    assert(fillCount == 1)
end
geometry.stepOffset, geometry.horizontalPhase = 0, 0
preferences.gridXZoom.value, geometry.continuousHorizontalZoom = 1, false
preferences.songSequenceView.value = false
lane.refresh()
assertStandaloneShade(6)
modules.settings.preferences.songSequenceView.value = true
target.isPhrase, target.numberOfLines = true, 4
lane.refresh()
assertStandaloneShade(4)
local shortPhraseUpdates = canvasUpdates
lane.refresh()
assert(canvasUpdates == shortPhraseUpdates)

-- Alt-drag edits selected visible and offscreen notes in a single transaction.
sequence = {lines = {}}
target = {sequence = sequence, columns = columns, tpl = 12, numberOfLines = 64}
modules.settings.preferences.songSequenceView.value = false
grid.noteData = {}
local groupVisible = addNote(3, 1, "20", "20", 1)
local groupOffscreen = addNote(32, 1, "78", "10", 2)
local groupMuted = addNote(5, 1, "00", "40", 1)
local groupEffect = addNote(6, 1, "C6", "Q6", 1)
local untouched = addNote(8, 1, "50", "50", 2)
selection.noteSelection = {grid.noteData["3_1"], grid.noteData["32_1"], grid.noteData["5_1"], grid.noteData["6_1"]}
modes.children[1].notifier(1)
local previousUndo, previousCanvasUpdates = undoCount, canvasUpdates
local function alt(kind, x, y) event(kind, x, y, false, false, "left", false, true) end
pen = true
alt("down", 34, 58)
alt("drag", 34, 47)
assert(handle(1).origin.y == 44 and groupVisible.volume_string == "20")
alt("up", 34, 47)
assert(groupVisible.volume_string == "33" and groupOffscreen.volume_string == "7F")
assert(groupMuted.volume_string == "00" and groupEffect.volume_string == "C6" and untouched.volume_string == "50")
assert(selection.noteSelection[2].vel == 127 and undoCount == previousUndo + 1)
assert(canvasUpdates == previousCanvasUpdates)

modes.children[1].notifier(2)
pen = false
alt("down", 34, 22)
alt("drag", 34, 4)
alt("up", 34, 4)
assert(groupVisible.panning_string == "00" and groupOffscreen.panning_string == "00")
assert(groupMuted.panning_string == "20" and groupEffect.panning_string == "Q6" and untouched.panning_string == "50")
assert(undoCount == previousUndo + 2)

grid.noteData["6_1"] = nil -- The availability checks below use a track with no FX.
local popup = modes.children[1]
local toggle = modules.dialog.vbw.note_lane_toggle
local savedVisibility = modules.settings.preferences.showNoteLane
for _, isPhrase in ipairs({false, true}) do
    target.isPhrase = isPhrase
    lane.refresh()
    assert(toggle.active and graph.visible and popup.active and popup.items[1] == "Velocity" and popup.items[2] == "Pan")

    columns.panning_column_visible = false
    lane.refresh()
    assert(graph.visible and not popup.active and popup.value == 1 and table.concat(popup.items) == "Velocity")
    columns.panning_column_visible, columns.volume_column_visible = true, false
    lane.refresh()
    assert(graph.visible and not popup.active and popup.value == 1 and table.concat(popup.items) == "Pan")

    columns.panning_column_visible = false
    lane.refresh()
    local previousCanvasUpdates, previousDelayReads = canvasUpdates, delayReads
    lane.refresh()
    assert(toggle.active and graph.visible and #graph.children == 0 and not lane.visible)
    assert(not popup.active and #popup.items == 0)
    assert(leftDivider.visible and gridDivider.visible and savedVisibility.value)
    assert(canvasUpdates == previousCanvasUpdates and delayReads == previousDelayReads)

    columns.panning_column_visible = true
    lane.refresh()
    assert(lane.visible and not popup.active and table.concat(popup.items) == "Pan")
    columns.volume_column_visible = true
    lane.refresh()
    assert(toggle.active and graph.visible and popup.active and popup.value == 2)
end

-- Losing the current column during a gesture discards the preview even before the next refresh.
selection.noteSelection = {}
pen = true
local beforeHiddenPan, beforeHiddenVolume, beforeHiddenUndo = groupVisible.panning_string, groupVisible.volume_string, undoCount
local beforeHiddenY = handle(1).origin.y
event("down", 34, 60)
event("drag", 34, 70)
assert(handle(1).origin.y ~= beforeHiddenY)
columns.panning_column_visible = false
event("up", 34, 70)
lane.refresh()
assert(groupVisible.panning_string == beforeHiddenPan and groupVisible.volume_string == beforeHiddenVolume)
assert(undoCount == beforeHiddenUndo and not columns.panning_column_visible)
assert(graph.visible and table.concat(popup.items) == "Velocity" and not graph.children[3].visible)

-- An unavailable track preserves the user's choice across target changes.
local songTrack = target
target = {sequence = {lines = {}}, columns = {visible_note_columns = 1}, tpl = 12, numberOfLines = 64}
lane.refresh()
assert(toggle.active and graph.visible and not lane.visible and savedVisibility.value)
lane.setVisible(false)
assert(toggle.active and not graph.visible and not savedVisibility.value)
lane.setVisible(true)
assert(graph.visible and #graph.children == 0 and not popup.active and #popup.items == 0)
target = songTrack
lane.refresh()
assert(toggle.active and graph.visible)
lane.setVisible(false)
columns.volume_column_visible = false
lane.refresh()
assert(toggle.active and not graph.visible and not savedVisibility.value)
columns.volume_column_visible = true
lane.refresh()
assert(toggle.active and not graph.visible and #graph.children == 0)

lane.setVisible(true)
modules.host.canEditNotes = function() return false end
lane.refresh()
assert(toggle.active and graph.visible and not lane.visible and #graph.children == 0 and savedVisibility.value)

-- FX modes are discovered from the entire active target, including offscreen notes.
modules.host.canEditNotes = function() return true end
columns.volume_column_visible, columns.panning_column_visible = true, true
sequence = {lines = {}}
target = {sequence = sequence, columns = columns, tpl = 12, numberOfLines = 64}
grid.noteData = {}
local duplicateCut = addNote(1, 1, "C6", "CB", 1)
local middleCut = addNote(2, 1, "60", "C2", 1)
local panCut = addNote(3, 1, "40", "CC", 2)
local delayChance = addNote(5, 1, "Q3", "Y8", 1)
local retrigger = addNote(7, 1, "R3", "40", 1)
local plain = addNote(9, 1, "50", "40", 2)
local offscreenCut = addNote(32, 1, "50", "C2", 1)
geometry.stepOffset, geometry.horizontalPhase = 0, 0
lane.refresh()
assert(table.concat(popup.items, ",") == "Velocity,Pan,FX Cut,FX Delay,FX Retrigger,FX Chance")
popup.notifier(3)
assert(handle(1).tooltip == "C6" and handle(2).tooltip == "C2" and handle(3).tooltip == "CC")
assert(not handle(4).visible)
click(3, 4)
assert(duplicateCut.volume_string == "CF" and duplicateCut.panning_string == "CB")
click(35, 76)
assert(panCut.volume_string == "40" and panCut.panning_string == "C0")
click(131, 30)
assert(plain.volume_string == "50" and plain.panning_string == "40")

click(0, 76)
event("down", 32, 4, true)
event("up", 32, 4, true)
assert(duplicateCut.volume_string == "C0" and duplicateCut.panning_string == "CB")
assert(middleCut.volume_string == "60" and middleCut.panning_string == "C8" and panCut.panning_string == "CF")

selection.noteSelection = {grid.noteData["1_1"], grid.noteData["32_1"], grid.noteData["9_1"]}
alt("down", 3, 76)
alt("drag", 3, 66)
alt("up", 3, 66)
assert(duplicateCut.volume_string == "C2" and offscreenCut.panning_string == "C4")
assert(plain.volume_string == "50" and plain.panning_string == "40")
selection.noteSelection = {}

event("down", 3, 4)
columns.volume_column_visible = false
event("up", 3, 4)
lane.refresh()
assert(duplicateCut.volume_string == "C2" and duplicateCut.panning_string == "CB")
assert(handle(1).tooltip == "CB")
assert(table.concat(popup.items, ",") == "Pan,FX Cut,FX Chance")
columns.volume_column_visible = true
lane.refresh()
assert(popup.items[popup.value] == "FX Cut" and handle(1).tooltip == "C2")

local fxTarget, fxNotes = target, grid.noteData
event("down", 3, 4)
target = {sequence = {lines = {}}, columns = columns, tpl = 12, numberOfLines = 64}
grid.noteData = {}
modules.host.song.selected_sequence_index = 2
local beforeEmptyFX = canvasUpdates
lane.refresh()
event("up", 3, 4)
assert(popup.items[popup.value] == "FX Cut" and #graph.children == 0 and canvasUpdates == beforeEmptyFX)
assert(duplicateCut.volume_string == "C2")
local emptyTarget = target
target, grid.noteData = fxTarget, fxNotes
modules.host.song.selected_sequence_index = 1
lane.refresh()
assert(popup.items[popup.value] == "FX Cut" and handle(1).tooltip == "C2" and lane.visible)
pen = false
event("down", 3, 66)
event("drag", 3, 4)
event("up", 3, 4)
assert(duplicateCut.volume_string == "CF" and duplicateCut.panning_string == "CB")
pen = true
target, grid.noteData = emptyTarget, {}
modules.host.song.selected_sequence_index = 2
lane.refresh()
popup.notifier(1)
assert(popup.items[popup.value] == "Velocity" and #graph.children == 3)

target, grid.noteData = fxTarget, fxNotes
target.isPhrase = true
lane.refresh()
popup.notifier(4)
assert(handle(1).tooltip == "Q3" and handle(1).origin.x > 64)
click(handle(1).origin.x + 3, 4)
assert(delayChance.volume_string == "QF" and delayChance.panning_string == "Y8")
lane.refresh()
assert(handle(1).origin.x == 64)
popup.notifier(5)
click(handle(1).origin.x + 3, 76)
assert(retrigger.volume_string == "R0" and retrigger.panning_string == "40")
popup.notifier(6)
click(handle(1).origin.x + 3, 4)
assert(delayChance.panning_string == "YF" and delayChance.volume_string == "QF")

-- A pinned FX with no matches keeps the lane empty, so these reads only come from the dropdown scan.
local fxReads = 0
local function cachedNote(volume)
    return setmetatable({pan = 255, dly = 0, step = 32, line = 32, column = 1}, {
        __index = function(_, key)
            if key == "vel" then
                fxReads = fxReads + 1
                return volume
            end
        end,
    })
end
target = {sequence = {lines = {}}, columns = columns, tpl = 12, numberOfLines = 64}
grid.noteData = {cachedNote(0xC4)}
modules.session.noteContentRevision = 1
lane.refresh(false, target, 1)
assert(fxReads == 1 and not lane.visible and popup.items[popup.value] == "FX Chance")
assert(table.concat(popup.items, ",") == "Velocity,Pan,FX Cut,FX Chance")

-- A viewport refresh can recreate every note table, without changing its FX.
grid.noteData = {cachedNote(0xC4)}
geometry.stepOffset = 1
lane.refresh(false, target, 1)
modules.settings.preferences.gridXZoom.value = 1.5
lane.refresh(false, target, 1)
assert(fxReads == 1)

-- An intervening UI refresh with the old model must not publish the new revision.
modules.session.noteContentRevision = 2
lane.refresh()
assert(fxReads == 2)
grid.noteData = {cachedNote(0x1A5)}
lane.refresh(false, target, 2)
assert(fxReads == 3 and table.concat(popup.items, ",") == "Velocity,Pan,FX Delay,FX Chance")

columns.volume_column_visible = false
lane.refresh(false, target, 2)
assert(table.concat(popup.items, ",") == "Pan,FX Chance" and fxReads == 3)
columns.volume_column_visible = true
target = {sequence = {lines = {}}, columns = columns, tpl = 12, numberOfLines = 64, isPhrase = true}
grid.noteData = {cachedNote(0x1B3)}
lane.refresh(false, target, 2)
assert(fxReads == 4 and table.concat(popup.items, ",") == "Velocity,Pan,FX Retrigger,FX Chance")
lane.setVisible(false)
modules.session.noteContentRevision = 3
lane.refresh(false, target, 3)
assert(fxReads == 4)

-- Selection raises both views of a note without touching the background or the pool.
sequence = {lines = {}}
columns.volume_column_visible, columns.panning_column_visible = true, true
target = {sequence = sequence, columns = columns, tpl = 12, numberOfLines = 64}
grid.noteData = {}
geometry.stepOffset, geometry.horizontalPhase = 0, 0
modules.settings.preferences.gridXZoom.value = 1
selection.noteSelection = {}
local raised = addNote(3, 1, "40", "40", 1)
local other = addNote(3, 2, "40", "40", 2)
lane.setVisible(true)
lane.refresh(false, target, 4)
modes.children[1].notifier(1)
assert(popup.items[popup.value] == "Velocity")
local normalLayer, selectedLayer = unpack(graph.children[2].children)
local bar, grip, otherBar, otherGrip = unpack(normalLayer.children)
assert(grip.origin.x == otherGrip.origin.x and grip.origin.y == otherGrip.origin.y)
local beforeSelectionRenders, beforeSelectionButtons = canvasUpdates, buttonCount

selection.updateNoteSelection({grid.noteData["3_1"]}, true)
assert(#normalLayer.children == 2 and #selectedLayer.children == 2)
assert(normalLayer.children[1] == otherBar and normalLayer.children[2] == otherGrip)
assert(selectedLayer.children[1] == bar and selectedLayer.children[2] == grip)
pen = false
event("down", grip.origin.x + 3, grip.origin.y + 3)
event("drag", grip.origin.x + 3, 4)
event("up", grip.origin.x + 3, 4)
assert(raised.volume_string == "7F" and other.volume_string == "40")

selection.updateNoteSelection({grid.noteData["3_2"]}, true)
assert(normalLayer.children[1] == bar and normalLayer.children[2] == grip)
assert(selectedLayer.children[1] == otherBar and selectedLayer.children[2] == otherGrip)
selection.updateNoteSelection(nil, true)
assert(#selectedLayer.children == 0 and #normalLayer.children == 4)
assert(canvasUpdates == beforeSelectionRenders and buttonCount == beforeSelectionButtons)
