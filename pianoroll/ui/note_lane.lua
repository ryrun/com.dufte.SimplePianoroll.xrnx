return function(modules)
    local module = modules.noteLane
    local profiler = modules.profiler
    local host = modules.host
    local dialog = modules.dialog
    local geometry = modules.geometry
    local grid = modules.grid
    local colors = modules.colors
    local selection = modules.selection
    local preferences = modules.settings.preferences
    local preference = preferences.showNoteLane

    local properties = {
        {key = "vel", column = "volume_string", visible = "volume_column_visible", maximum = 127, empty = 127},
        {key = "pan", column = "panning_string", visible = "panning_column_visible", maximum = 128, empty = 64},
    }
    local mode, width, height = 1
    local graph, modePanel, background, overlay, markers
    local entries, byCell, pool = {}, {}, {}
    local targetSequence, sequenceIndex, gesture, anchor, raster, layout
    local margin, hitRadius = 4, 4
    local penHitPadding = 10
    local handleHitPadding = 7
    local barWidth, handleWidth, handleHeight = 6, 10, 7
    local cellStride = 16 -- Both targets support at most 12 note columns.

    local function round(value)
        return math.floor(value + 0.5)
    end

    local function positionY(value)
        local fraction = value / properties[mode].maximum
        return round(margin + (mode == 1 and 1 - fraction or fraction) * (height - 2 * margin))
    end

    local function valueAt(y)
        local fraction = geometry.clamp((y - margin) / (height - 2 * margin), 0, 1)
        local value = round((mode == 1 and 1 - fraction or fraction) * properties[mode].maximum)
        return mode == 1 and math.max(1, value) or value
    end

    local function cellKey(note)
        return note.line * cellStride + note.column
    end

    local function selectedCells()
        local cells = {}
        for index, note in ipairs(selection.noteSelection) do cells[cellKey(note)] = index end
        return cells
    end

    local function sameTarget(target)
        return target and rawequal(target.sequence, targetSequence)
            and (target.isPhrase or sequenceIndex == host.song.selected_sequence_index)
    end

    local function positionView(view, x, y, w, h)
        if view.origin.x ~= x or view.origin.y ~= y then view.origin = {x = x, y = y} end
        if view.size.width ~= w or view.size.height ~= h then view.size = {width = w, height = h} end
    end

    local function colorEntry(entry, color)
        local previous = entry.color
        if previous and previous[1] == color[1] and previous[2] == color[2] and previous[3] == color[3] then return end
        entry.color = color
        entry.bar.color = color
        entry.handle.color = color
    end

    function module.setNoteColor(note, color)
        local entry = byCell[cellKey(note)]
        if entry then colorEntry(entry, color) end
    end

    local function layoutEntry(entry)
        local value = gesture and gesture.values and gesture.values[entry.key] or entry.value
        local y = positionY(value)
        local baseline = mode == 1 and height or positionY(64)
        local capWidth = math.min(handleWidth, width - entry.x)
        local top, bottom = math.min(y, baseline), math.max(y, baseline)
        if mode == 2 then
            -- Let the native button's inset paint meet the center line and grip.
            top, bottom = top - 2, bottom + 2
        end
        entry.y = y
        positionView(entry.bar, entry.x, top, math.min(barWidth, capWidth), math.max(1, bottom - top))
        positionView(entry.handle, entry.x, y - 3, capWidth, entry.locked and 4 or handleHeight)
    end

    local function renderBackground(context)
        if not raster then return end
        grid.recordCanvasRender("noteLane")
        local embossColor = raster.emboss > 0 and {255, 255, 255, 30 * raster.emboss}
        context.fill_color = colors.colorBaseGridColor
        context:fill_rect(0, 0, context.size.width, height)
        if raster.lpb then
            local lines = math.ceil(raster.phase + context.size.width / raster.scale - 1e-9)
            local primary = colors.shadeColor(colors.colorBaseGridColor, raster.shading + 0.2)
            local secondary = colors.shadeColor(colors.colorBaseGridColor, raster.shading + 0.1)
            dialog.drawVerticalGrid(context, lines, raster.scale, height, primary, secondary,
                raster.offset, raster.phase, raster.lpb)
            if embossColor then
                context.fill_color = embossColor
                dialog.drawVerticalEmboss(context, lines, raster.scale, height, raster.phase)
            end
            dialog.drawBarBeatGrid(context, lines, raster.scale, height, raster.lpb, raster.offset, raster.phase)
        end
        local quarter, threeQuarters = round(height / 4), round(3 * height / 4)
        local centerTop = mode == 2 and positionY(64) - 1 or round(height / 2)
        local centerHeight = mode == 2 and 2 or 1
        local canvasWidth = context.size.width
        context.fill_color = colors.shadeColor(colors.colorBaseGridColor, raster.shading + 0.25)
        context:fill_rect(0, quarter, canvasWidth, 1)
        context:fill_rect(0, centerTop, canvasWidth, centerHeight)
        context:fill_rect(0, threeQuarters, canvasWidth, 1)
        if embossColor then
            context.fill_color = embossColor
            context:fill_rect(0, quarter + 1, canvasWidth, 1)
            context:fill_rect(0, centerTop + centerHeight, canvasWidth, 1)
            context:fill_rect(0, threeQuarters + 1, canvasWidth, 1)
        end
        if raster.activeLength then
            local first = geometry.clamp(geometry.lineToX(-raster.offset, raster.scale, raster.phase), 0, context.size.width)
            local last = geometry.clamp(
                geometry.lineToX(raster.activeLength - raster.offset, raster.scale, raster.phase), 0, context.size.width)
            context.fill_color = {0, 0, 0, raster.slots and 78 or 125}
            if raster.slots and first > 0 then context:fill_rect(0, 0, first, height) end
            if last < context.size.width then context:fill_rect(last, 0, context.size.width - last, height) end
        end
        if raster.slots then dialog.drawPatternBoundaries(context, raster, height) end
    end

    local function refreshBackground(target)
        local lpb = target and target.lpb
        local activeLength = target and target.numberOfLines
        local songView = geometry.songView
        local activeSlot = target and not target.isPhrase and songView and songView.enabled() and songView.activeSlot()
        local songOffset = activeSlot and activeSlot.start or nil
        local songLayout = activeSlot and songView.slots or nil
        local shading = preferences.outOfNoteScaleShadingAmount.value
        local emboss = preferences.gridEmbossEffectAmount.value
        local lineMode = preferences.gridVLines.value
        local barShading = preferences.oddBarsShadingAmount.value
        local scale = geometry.pixelsPerLine(width)
        local viewport = geometry.gridViewportPixel(scale)
        if not raster or raster.scale ~= scale or raster.width ~= width
            or raster.mode ~= mode or raster.color ~= colors.colorBaseGridColor
            or raster.lpb ~= lpb or raster.shading ~= shading or raster.emboss ~= emboss
            or raster.lineMode ~= lineMode or raster.barShading ~= barShading or raster.activeLength ~= activeLength
            or raster.songLayout ~= songLayout or raster.songOffset ~= songOffset
            or viewport < raster.pixel or viewport + width > raster.lastPixel then
            local buffer = math.max(1, math.ceil(96 / scale))
            local offset = math.floor(viewport / scale) - buffer
            local pixel = round(offset * scale)
            local canvasWidth = width + math.ceil((2 * buffer + 2) * scale)
            raster = {
                offset = offset, phase = pixel / scale - offset,
                pixel = pixel, lastPixel = pixel + canvasWidth,
                scale = scale, width = width, mode = mode, color = colors.colorBaseGridColor,
                lpb = lpb, shading = shading, emboss = emboss, lineMode = lineMode, barShading = barShading,
                activeLength = activeLength, songLayout = songLayout, songOffset = songOffset,
            }
            if songLayout then
                raster.slots = songView.visibleSlots(songOffset + pixel / scale, songOffset + raster.lastPixel / scale)
            end
            background.width = canvasWidth
            local x = pixel - viewport
            if background.origin.x ~= x then
                background.origin = {x = x, y = 0}
                if profiler and profiler.active then profiler.count("canvas.move.note_lane") end
            end
            if profiler and profiler.active then profiler.count("canvas.update.note_lane") end
            background:update()
        else
            local x = raster.pixel - viewport
            if background.origin.x ~= x then
                background.origin = {x = x, y = 0}
                if profiler and profiler.active then profiler.count("canvas.move.note_lane") end
            end
        end
    end

    local function updateOverlay()
        if profiler and profiler.active then profiler.count("canvas.update.note_lane_overlay") end
        overlay:update()
    end

    local function renderOverlay(context)
        if not gesture then return end
        local first, last = gesture.first, gesture.last
        if gesture.kind == "select" then
            local left, right = math.min(first.x, last.x), math.max(first.x, last.x)
            local top, bottom = math.min(first.y, last.y), math.max(first.y, last.y)
            context.stroke_color = colors.colorStepOn
            context.line_width = geometry.selectionOutlineWidth
            context:begin_path()
            context:move_to(left, top)
            context:line_to(right, top)
            context:line_to(right, bottom)
            context:line_to(left, bottom)
            context:line_to(left, top)
            context:stroke()
        elseif gesture.kind == "ramp" then
            context.stroke_color = {220, 230, 245, 220}
            context:begin_path()
            context:move_to(first.x, first.y)
            context:line_to(last.x, last.y)
            context:stroke()
        end
    end

    local function newEntry()
        local bar = dialog.vb:button {width = barWidth, height = 1}
        local handle = dialog.vb:button {width = handleWidth, height = handleHeight}
        markers:add_child(bar)
        markers:add_child(handle)
        return {bar = bar, handle = handle}
    end

    function module.refresh(allowVerticalReuse)
        if not preference.value or not background then return end
        local target = host.canEditNotes() and host.noteTarget() or nil
        local same = sameTarget(target)
        if not same then
            gesture, anchor = nil, nil
            overlay.visible = false
            targetSequence = target and target.sequence
            sequenceIndex = host.song and host.song.selected_sequence_index
        end
        local scale = geometry.pixelsPerLine(width)
        local viewport = geometry.stepOffset + geometry.horizontalPhase
        local columns = target and target.columns
        refreshBackground(target)
        if allowVerticalReuse and same and layout and layout.noteOffset ~= geometry.noteOffset
            and layout.viewport == viewport and layout.scale == scale and layout.mode == mode
            and layout.length == target.numberOfLines and layout.tpl == target.tpl
            and layout.count == columns.visible_note_columns and layout.delay == columns.delay_column_visible
            and layout.volume == columns.volume_column_visible and layout.pan == columns.panning_column_visible
            and layout.color == colors.colorBaseGridColor then
            layout.noteOffset = geometry.noteOffset
            return
        end
        layout = target and {
            noteOffset = geometry.noteOffset, viewport = viewport, scale = scale, mode = mode,
            length = target.numberOfLines, tpl = target.tpl, count = columns.visible_note_columns,
            delay = columns.delay_column_visible, volume = columns.volume_column_visible,
            pan = columns.panning_column_visible, color = colors.colorBaseGridColor,
        }
        local property = properties[mode]
        local selected = selectedCells()
        local playing = grid.noteOnStep[modules.timeline.lastStepOn]
        entries, byCell = {}, {}
        if target then
            for _, note in pairs(grid.noteData or {}) do
                local delay = geometry.noteStartDelay(note.vel, note.pan, note.dly, target)
                local x = geometry.lineToX(note.step - 1 + delay / 256, scale)
                if x >= 0 and x < width then
                    entries[#entries + 1] = {note = note, x = x, key = cellKey(note)}
                end
            end
        end
        table.sort(entries, function(a, b)
            if a.x == b.x then return a.key < b.key end
            return a.x < b.x
        end)
        for index, item in ipairs(entries) do
            local note = item.note
            local value = note[property.key]
            local locked = value ~= nil and value ~= 255 and (value < 0 or value > 128)
            local entry = pool[index] or newEntry()
            pool[index], entries[index], byCell[item.key] = entry, entry, entry
            entry.note, entry.key, entry.locked = note, item.key, locked
            entry.startX, entry.x = item.x, math.min(width - 1, round(item.x))
            entry.value = (locked or value == nil or value == 255) and property.empty
                or math.min(value, property.maximum)
            local tooltip = locked and string.format("%s effect (locked)", modules.pattern.toRenoiseHex(value)) or ""
            if entry.handle.tooltip ~= tooltip then entry.handle.tooltip = tooltip end
            layoutEntry(entry)
            local button = grid.getNoteButtons(note.idx)
            colorEntry(entry, button and button.color
                or colors.colorNoteVelocity(note.vel, playing and playing[note.idx] ~= nil, selected[entry.key], note.ins))
            if not entry.bar.visible then entry.bar.visible = true end
            if not entry.handle.visible then entry.handle.visible = true end
        end
        for index = #entries + 1, #pool do
            pool[index].bar.visible = false
            pool[index].handle.visible = false
        end
    end

    -- Pitch scrolling can rebuild the grid's note objects without changing the lane.
    local function currentNote(note)
        return grid.findNoteAt(note.line - geometry.stepOffset, grid.noteRowForIndex(note.note), note.column)
    end

    local function eligible(entry, selected)
        return not entry.locked and (not selected or selected[entry.key] ~= nil)
    end

    local function setValue(entry, value)
        if not gesture.original[entry.key] then
            local note = currentNote(entry.note)
            if not note then return end
            gesture.original[entry.key] = {pitch = note.note, raw = note[properties[mode].key]}
        end
        if gesture.values[entry.key] == value then return end
        gesture.values[entry.key] = value
        layoutEntry(entry)
    end

    local function firstEntryAt(x, exact)
        local first, last = 1, #entries + 1
        while first < last do
            local middle = math.floor((first + last) / 2)
            local entry = entries[middle]
            local position = exact and entry.startX or entry.x
            if position < x then first = middle + 1 else last = middle end
        end
        return first
    end

    local function nearestEntryAt(x, selected)
        local nearest, distance
        for index = firstEntryAt(x - penHitPadding - barWidth, true), #entries do
            local entry = entries[index]
            if entry.startX > x + penHitPadding then break end
            if eligible(entry, selected) then
                local offset = math.abs(x - (entry.startX + barWidth / 2))
                if not distance or offset < distance then nearest, distance = entry, offset end
            end
        end
        return nearest
    end

    local function paint(first, last)
        local firstX, lastX = first.x, last.x
        local point = firstX == lastX
        if gesture.kind == "paint" then
            local nearest = nearestEntryAt(lastX, gesture.selected)
            if point and not nearest then return end
            local firstEntry = point and nearest or nearestEntryAt(firstX, gesture.selected)
            firstX, lastX = firstEntry and firstEntry.startX or firstX, nearest and nearest.startX or lastX
        end
        local left, right = math.min(firstX, lastX), math.max(firstX, lastX)
        for index = firstEntryAt(left, true), #entries do
            local entry = entries[index]
            if entry.startX > right then break end
            if eligible(entry, gesture.selected) then
                local fraction = firstX == lastX and 1 or geometry.clamp((entry.startX - firstX) / (lastX - firstX), 0, 1)
                if first.value then
                    setValue(entry, round(first.value + fraction * (valueAt(last.y) - first.value)))
                else
                    setValue(entry, valueAt(first.y + fraction * (last.y - first.y)))
                end
            end
        end
    end

    local function updateRamp(pos)
        if pos.x == gesture.last.x and pos.y == gesture.last.y then return end
        local previous = gesture.values
        gesture.last, gesture.values = pos, {}
        for key in pairs(previous) do
            if byCell[key] then layoutEntry(byCell[key]) end
        end
        paint(gesture.first, pos)
        updateOverlay()
    end

    local function commitValues(edit, target)
        local property = properties[mode]
        local changes = {}
        local lines = target.sequence.lines
        for key, value in pairs(edit.values) do
            local line, column = math.floor(key / cellStride), key % cellStride
            local row = lines[line]
            local cell = row and row:note_column(column)
            local original = edit.original[key]
            if cell and cell.note_value == original.pitch then
                local old = modules.pattern.fromRenoiseHex(cell[property.column])
                local effective = old == nil and property.empty or (old and math.min(old, property.maximum))
                if (old or 255) == (original.raw or 255)
                    and (old == nil or (old >= 0 and old <= 128)) and value ~= effective then
                    changes[#changes + 1] = {cell = cell, value = value, key = key}
                end
            end
        end
        if #changes == 0 then return end
        local selected = selectedCells()
        modules.editor.setUndoDescription(mode == 1 and "Edit note velocity" or "Edit note pan")
        for _, change in ipairs(changes) do
            change.cell[property.column] = string.format("%02X", change.value)
            local entry = byCell[change.key]
            local index = selected[change.key]
            local selectedNote = index and selection.noteSelection[index]
            if selectedNote then selectedNote[property.key] = change.value end
            if entry then
                entry.value = change.value
            end
            local source = entry and entry.note or selectedNote
            local note = source and currentNote(source)
            if note then
                note[property.key] = change.value
                colors.setNoteColor(note, nil, index ~= nil)
            end
        end
        if mode == 2 or target.isPhrase then target.columns[property.visible] = true end
        modules.session.refreshStates.refreshPianoRollNeeded = true
    end

    local function finishGesture()
        if not gesture then return end
        local edit = gesture
        gesture = nil
        overlay.visible = false
        local target = host.canEditNotes() and host.noteTarget() or nil
        if sameTarget(target) then
            if edit.kind == "select" then
                local first, last = edit.first, edit.last
                local left, right = math.min(first.x, last.x), math.max(first.x, last.x)
                local top, bottom = math.min(first.y, last.y), math.max(first.y, last.y)
                local notes = {}
                for index = firstEntryAt(left), #entries do
                    local entry = entries[index]
                    if entry.x > right then break end
                    if entry.y >= top and entry.y <= bottom then
                        notes[#notes + 1] = currentNote(entry.note)
                    end
                end
                selection.updateNoteSelection(notes, not edit.additive, true)
            else
                commitValues(edit, target)
                if edit.kind == "paint" or edit.kind == "ramp" then
                    local last = edit.last
                    local entry = nearestEntryAt(last.x, edit.selected)
                    anchor = {
                        line = geometry.stepOffset + geometry.xToLine(last.x, geometry.pixelsPerLine(width)),
                        value = entry and entry.value or valueAt(last.y),
                    }
                end
            end
        end
        for key in pairs(edit.values or {}) do
            if byCell[key] then layoutEntry(byCell[key]) end
        end
    end

    local function handleAt(pos, selectedOnly)
        local hit, distance
        for index = firstEntryAt(pos.x - handleWidth - handleHitPadding), #entries do
            local entry = entries[index]
            if entry.x > pos.x + handleHitPadding then break end
            if not entry.locked
                and pos.x <= entry.x + handleWidth + handleHitPadding
                and math.abs(entry.y - pos.y) <= hitRadius
                and (not selectedOnly or ((mode ~= 1 or entry.value ~= 0) and selection.noteInSelection(entry.note))) then
                local dx, dy = pos.x - (entry.startX + handleWidth / 2), pos.y - entry.y
                local offset = dx * dx + dy * dy
                if not distance or offset < distance or (offset == distance and selection.noteInSelection(entry.note)) then
                    hit, distance = entry, offset
                end
            end
        end
        return hit
    end

    local function startRelativeGesture(y, target)
        local property = properties[mode]
        local original, lines = {}, target.sequence.lines
        for _, note in ipairs(selection.noteSelection) do
            local row = lines[note.line]
            local cell = row and row:note_column(note.column)
            if cell and cell.note_value == note.note then
                local raw = modules.pattern.fromRenoiseHex(cell[property.column])
                if raw == nil or (raw >= 0 and raw <= 128 and (mode ~= 1 or raw > 0)) then
                    original[cellKey(note)] = {pitch = note.note, raw = raw,
                        value = raw and math.min(raw, property.maximum) or property.empty}
                end
            end
        end
        gesture = {kind = "relative", firstY = y, original = original, values = {}}
    end

    local function updateRelativeGesture(y)
        local maximum = properties[mode].maximum
        local minimum = mode == 1 and 1 or 0
        local distance = mode == 1 and gesture.firstY - y or y - gesture.firstY
        local delta = round(distance * maximum / (height - 2 * margin))
        if delta == gesture.delta then return end
        gesture.delta = delta
        for key, original in pairs(gesture.original) do
            gesture.values[key] = geometry.clamp(original.value + delta, minimum, maximum)
            if byCell[key] then layoutEntry(byCell[key]) end
        end
    end

    local function handleMouse(event)
        if not preference.value or not host.canEditNotes() then return event end
        local target = host.noteTarget()
        if not sameTarget(target) then return event end
        local pos = {x = event.position.x, y = event.position.y}
        local flags = event.modifier_flags or {}
        modules.input.updatePointerModifiers(flags)
        local alt = flags.alt or flags.option
        -- macOS can report physical Control-click as a right-button event.
        local selectModifier = flags.control or flags.meta or flags.super
            or (not alt and modules.input.modifier.keyControl)
        local buttons = event.button_flags or {}
        local button = event.button or (buttons.left and "left") or (buttons.right and "right")
        local pen = modules.controls.checkMode("pen")
        local relative = alt and not flags.shift and not selectModifier and #selection.noteSelection > 0
        if event.type == "wheel" then
            finishGesture()
            local sign = (event.direction == "left" or event.direction == "up") and -1 or 1
            dialog.scrollHorizontalLines(sign * modules.settings.preferences.scrollWheelSpeed.value)
        elseif event.type == "down" and button == "right" and not selectModifier then
            finishGesture()
            if #selection.noteSelection > 0 then selection.updateNoteSelection(nil, true, true) end
        elseif event.type == "down" and (button == "left" or (selectModifier and button == "right")) then
            finishGesture()
            local scale = geometry.pixelsPerLine(width)
            local hit = not pen and not selectModifier and handleAt(pos) or nil
            local selected = pen and #selection.noteSelection > 0 and selectedCells() or nil
            if selectModifier then
                gesture = {kind = "select", first = pos, last = pos, additive = flags.shift, button = button}
                overlay.visible = true
                updateOverlay()
            elseif relative then
                if handleAt(pos, true) then startRelativeGesture(pos.y, target) end
            elseif pen and flags.shift and anchor then
                local first = {
                    x = geometry.lineToX(anchor.line - geometry.stepOffset, scale),
                    y = positionY(anchor.value),
                    value = anchor.value,
                }
                gesture = {kind = "ramp", first = first, last = pos, values = {}, original = {},
                    selected = selected}
                paint(first, pos)
                overlay.visible = true
                updateOverlay()
            elseif pen then
                gesture = {kind = "paint", last = pos, values = {}, original = {}, selected = selected}
                paint(pos, pos)
            elseif hit then
                gesture = {kind = "handle", key = hit.key, values = {}, original = {}}
            else
                gesture = {kind = "select", first = pos, last = pos, additive = flags.shift}
                overlay.visible = true
                updateOverlay()
            end
        elseif gesture and event.type == "drag" then
            if gesture.kind == "select" then
                gesture.last = pos
                updateOverlay()
            elseif gesture.kind == "handle" then
                local entry = byCell[gesture.key]
                if entry then setValue(entry, valueAt(pos.y)) end
            elseif gesture.kind == "paint" then
                paint(gesture.last, pos)
                gesture.last = pos
            elseif gesture.kind == "ramp" then
                updateRamp(pos)
            elseif gesture.kind == "relative" then
                updateRelativeGesture(pos.y)
            end
        elseif gesture and ((event.type == "up" and
            (not event.button or event.button == "left" or event.button == gesture.button))
            or ((event.type == "move" or event.type == "enter") and event.button_flags
                and not (buttons[gesture.button or "left"] or buttons.left))) then
            if event.type == "up" and gesture.kind == "select" then
                gesture.last = pos
            elseif event.type == "up" and gesture.kind == "paint" then
                paint(gesture.last, pos)
                gesture.last = pos
            elseif event.type == "up" and gesture.kind == "ramp" then
                updateRamp(pos)
            elseif event.type == "up" and gesture.kind == "relative" then
                updateRelativeGesture(pos.y)
            end
            finishGesture()
        end
        if event.type == "exit" then
            graph.cursor = "default"
        elseif selectModifier or (gesture and gesture.kind == "select") then
            graph.cursor = "default"
        elseif gesture and gesture.kind == "relative" then
            graph.cursor = "resize_vertical"
        elseif relative then
            graph.cursor = handleAt(pos, true) and "resize_vertical" or "default"
        elseif pen or (gesture and (gesture.kind == "paint" or gesture.kind == "ramp")) then
            graph.cursor = flags.shift and "crosshair" or "pencil"
        else
            graph.cursor = (gesture and gesture.kind == "handle" or handleAt(pos)) and "resize_vertical" or "default"
        end
    end

    function module.reset()
        gesture, anchor, raster, layout = nil, nil, nil, nil
        targetSequence, sequenceIndex = nil, nil
        entries, byCell = {}, {}
        if overlay then overlay.visible = false end
    end

    local function profile(name, callback)
        if profiler and host.isDevelopmentBuild then return profiler.wrap(name, callback) end
        return callback
    end

    local function mountContent()
        local vb = dialog.vb
        background = vb:canvas {width = width, height = height, mode = "plain", render = profile("canvas.render.note_lane", renderBackground)}
        markers = vb:stack {width = width, height = height, autosize = false}
        overlay = vb:canvas {width = width, height = height, mode = "transparent", visible = false, render = profile("canvas.render.note_lane_overlay", renderOverlay)}
        graph:add_child(background)
        graph:add_child(markers)
        graph:add_child(overlay)
    end

    function module.setVisible(visible)
        if preference.value == visible and (not graph or visible == (background ~= nil)) then return end
        finishGesture()
        preference.value = visible
        module.reset()
        if not graph then return end
        local toggle = dialog.vbw.note_lane_toggle
        if toggle then toggle.color = visible and colors.colorStepOn or {0, 0, 0} end
        modePanel.visible, graph.visible = visible, visible
        dialog.vbw.note_lane_left_divider.visible = visible
        dialog.vbw.note_lane_grid_divider.visible = visible
        if visible then
            mountContent()
            if host.canEditNotes() then
                modules.session.refreshStates.refreshPianoRollNeeded = true
            else
                module.refresh()
            end
        elseif background then
            graph:remove_child(overlay)
            graph:remove_child(markers)
            graph:remove_child(background)
            background, overlay, markers = nil, nil, nil
            pool = {}
        end
        local views = modules.auxiliaryUi.vbwp
        if views and views.show_note_lane then views.show_note_lane.value = visible end
    end

    function module.createDivider(id, dividerWidth)
        return dialog.vb:row {
            id = id, width = dividerWidth, height = 6, style = "panel", visible = preference.value,
        }
    end

    function module.createModePanel(panelWidth, panelHeight)
        local popupHeight = 18
        modePanel = dialog.vb:column {
            width = panelWidth, spacing = 0, style = "panel", visible = preference.value,
            dialog.vb:popup {
                width = panelWidth, height = popupHeight, items = {"Note Velocity", "Note Pan"}, value = mode,
                notifier = function(value)
                    finishGesture()
                    mode, anchor = value, nil
                    module.refresh()
                end,
            },
            dialog.vb:space {height = panelHeight - popupHeight},
        }
        return modePanel
    end

    function module.createView(paneWidth, paneHeight)
        module.reset()
        background, markers, overlay, pool = nil, nil, nil, {}
        width, height = paneWidth, paneHeight
        graph = dialog.vb:stack {
            width = width, height = height, autosize = false, visible = preference.value,
            mouse_events = {"enter", "exit", "move", "drag", "down", "up", "wheel"},
            mouse_handler = profile("lua.input.note_lane", handleMouse),
        }
        if preference.value then mountContent() end
        return graph
    end
end
