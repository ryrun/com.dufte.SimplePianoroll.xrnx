return function(modules)
    local toolbar = modules.toolbar
    local toolPanel = modules.toolPanel
    local editor = modules.editor
    local geometry = modules.geometry
    local histogram = modules.histogram
    local host = modules.host
    local input = modules.input
    local mouse = modules.mouse
    local preferences = modules.settings.preferences
    local defaultPreferences = modules.settings.defaultPreferences
    local preview = modules.preview
    local scale = modules.scale
    local selection = modules.selection
    local session = modules.session
    local colors = modules.colors
    local module = modules.dialog
    local grid = modules.grid
    local preferencesDialog = modules.preferencesDialog
    local scaleDialog = modules.scaleDialog
    local timelineModule = modules.timeline
    local noteLane = modules.noteLane
    local gridRaster
    local profiler = modules.profiler
    local function profileRender(layer, callback)
        if profiler and host.isDevelopmentBuild then return profiler.wrap("canvas.render." .. layer, callback) end
        return callback
    end

    -- Canvas has no text API; use simple uppercase strokes for the three track labels.
    local labelGlyphs = {
        A = {{0,6, 0,2, 2,0, 4,2, 4,6}, {0,4, 4,4}},
        C = {{4,0, 1,0, 0,1, 0,5, 1,6, 4,6}},
        D = {{0,6, 0,0, 2.5,0, 4,1.5, 4,4.5, 2.5,6, 0,6}},
        E = {{4,0, 0,0, 0,6, 4,6}, {0,3, 3.5,3}},
        H = {{0,0, 0,6}, {4,0, 4,6}, {0,3, 4,3}},
        G = {{4,0, 1,0, 0,1, 0,5, 1,6, 4,6, 4,3.5, 2.5,3.5}},
        I = {{1,0, 3,0}, {2,0, 2,6}, {1,6, 3,6}},
        K = {{0,0, 0,6}, {4,0, 0,3.5, 4,6}},
        M = {{0,6, 0,0, 2,3, 4,0, 4,6}},
        N = {{0,6, 0,0, 4,6, 4,0}},
        O = {{1,0, 3,0, 4,1, 4,5, 3,6, 1,6, 0,5, 0,1, 1,0}},
        P = {{0,6, 0,0, 3,0, 4,1, 4,2.5, 3,3.5, 0,3.5}},
        R = {{0,6, 0,0, 3,0, 4,1, 4,2, 3,3, 0,3}, {2,3, 4,6}},
        S = {{4,0, 1,0, 0,1, 0,2, 1,3, 3,3, 4,4, 4,5, 3,6, 0,6}},
        T = {{0,0, 4,0}, {2,0, 2,6}},
        U = {{0,0, 0,5, 1,6, 3,6, 4,5, 4,0}},
    }

    local function drawTrackLabel(context)
        local text = grid.lockedTrackText
        if not text then return end
        local units = #text * 5.5 - 1.5
        local unit = math.min(32 / 6, (context.size.width - 24) / units)
        local x = (context.size.width - units * unit) / 2
        local y = (context.size.height - 6 * unit) / 2
        context.stroke_color = {255, 255, 255, 190}
        context.line_width = unit * 0.48
        context.line_cap = "circle"
        context.line_join = "rounded"
        context:begin_path()
        for index = 1, #text do
            local glyph = labelGlyphs[text:sub(index, index)]
            if glyph then
                for _, points in ipairs(glyph) do
                    context:move_to(x + points[1] * unit, y + points[2] * unit)
                    for point = 3, #points, 2 do
                        context:line_to(x + points[point] * unit, y + points[point + 1] * unit)
                    end
                end
            end
            x = x + 5.5 * unit
        end
        context:stroke()
    end

    function module.drawVerticalGrid(context, visibleLines, pixelsPerLine, height, primaryColor, secondaryColor,
            offset, phase, lpb)
        offset = offset or geometry.stepOffset
        local skip = geometry.computeAlignedGridSkipX(nil, lpb)
        local mode = preferences.gridVLines.value
        local beatLines = mode == 2 or mode == 3
        local beats = lpb or host.noteTarget().lpb
        local color
        for line = 0, visibleLines do
            local absoluteLine = line + offset
            -- The beat pass paints these columns opaquely after the base grid.
            if not beatLines or absoluteLine % beats ~= 0 then
                local lineColor = absoluteLine % skip == 0 and primaryColor or secondaryColor
                local x = math.floor(geometry.lineToX(line, pixelsPerLine, phase) + 0.5)
                if lineColor ~= color then
                    color = lineColor
                    context.fill_color = color
                end
                context:fill_rect(x, 0, 1, height)
            end
        end
    end

    function module.drawVerticalEmboss(context, visibleLines, pixelsPerLine, height, phase)
        for line = 0, visibleLines do
            local x = math.floor(geometry.lineToX(line, pixelsPerLine, phase) + 0.5) + 1
            context:fill_rect(x, 0, 1, height)
        end
    end

    function module.drawBarBeatGrid(context, visibleLines, pixelsPerLine, height, lpb, offset, phase)
        local mode = preferences.gridVLines.value
        if mode ~= 2 and mode ~= 3 then return end
        local group = mode == 2 and lpb * 4 or lpb
        -- In bar mode the beat lines already cover the bar-line pixels.
        local shade = mode == 2 and 0.25 or 0.5
        context.fill_color = colors.shadeColor(colors.colorBaseGridColor,
            preferences.outOfNoteScaleShadingAmount.value + shade)
        for line = -offset % lpb, visibleLines, lpb do
            local x = math.floor(geometry.lineToX(line, pixelsPerLine, phase) + 0.5)
            context:fill_rect(x, 0, 1, height)
        end

        local opacity = 100 * preferences.oddBarsShadingAmount.value
        if opacity <= 0 then return end
        context.fill_color = {0, 0, 0, opacity}
        local first = (-offset + group) % (2 * group) - 2 * group
        for line = first, visibleLines, 2 * group do
            local x = geometry.lineToX(line, pixelsPerLine, phase)
            context:fill_rect(x, 0, group * pixelsPerLine, height)
        end
    end

    local function drawSongPreview(context, raster, rowHeight, activeRows)
        local width, phase = raster.scale, raster.phase
        local visibleEnd = phase + context.size.width / width
        local originRows = geometry.foldedRows() and 0 or 12 - geometry.noteOffset % 12
        for _, slot in ipairs(raster.slots) do
            local start = slot.start - raster.songOffset - raster.offset
            local first, last = math.max(phase, start), math.min(visibleEnd, start + slot.length)
            if slot.index ~= raster.active then
                context.fill_color = {0, 0, 0, 78}
                context:fill_rect(geometry.lineToX(first, width, phase), 0, (last - first) * width, context.size.height)
                context.fill_color = {166, 174, 178, 160}
                for _, note in ipairs(raster.songView.previewNotes(slot)) do
                    local row = geometry.noteValue2GridRowOffset(note.note, true)
                    local y = row and (originRows + activeRows - row) * rowHeight
                    if y and y >= 0 and y < context.size.height then
                        local left = math.max(first, start + note.line - 1 + (note.dly or 0) / 256)
                        local right = math.min(last, start + note.line - 1 + note.len + (note.end_dly or 0) / 256)
                        if left < right then
                            context:fill_rect(geometry.lineToX(left, width, phase),
                                y + 1,
                                (right - left) * width, rowHeight - 2)
                        end
                    end
                end
            end
        end
    end

    function module.drawPatternBoundary(context, x, height)
        local base = colors.colorBaseGridColor
        local brightness = 0.2126 * base[1] + 0.7152 * base[2] + 0.0722 * base[3]
        x = math.floor(x + 0.5) - 1
        context.fill_color = colors.shadeColor(base, 0.82)
        context:fill_rect(x, 0, 2, height)
        if brightness < 44 then
            context.fill_color = {76, 84, 89, 255}
            context:fill_rect(x + 1, 0, 1, height)
        end
    end

    function module.drawPatternBoundaries(context, raster, height)
        local visibleEnd = raster.phase + context.size.width / raster.scale
        for _, slot in ipairs(raster.slots) do
            local column = slot.start - raster.songOffset - raster.offset
            if column > raster.phase and column < visibleEnd then
                module.drawPatternBoundary(context, geometry.lineToX(column, raster.scale, raster.phase), height)
            end
        end
    end

    function module.refreshGridBackground(force)
        local canvas = module.vbw.canvas
        local width = geometry.gridStepSizeW * geometry.gridWidth
        local pixelsPerLine = geometry.pixelsPerLine(width)
        local viewport = geometry.gridViewportPixel(pixelsPerLine)
        local target = host.noteTarget()
        local songView = geometry.songView
        if not (songView and songView.enabled() and songView.activeSlot()) then songView = nil end
        local songOffset = songView and songView.activeSlot().start or 0
        local active = songView and host.song.selected_sequence_index
        local total = songView and songView.total or target and target.numberOfLines
        local lpb = target and target.lpb
        local folded = geometry.foldedRows()
        local neutralFold = grid and grid.neutralFold == true or false
        local pitchOffset = folded and geometry.noteOffset or songView and math.floor(geometry.noteOffset / 12)
        local newCanvas = not gridRaster or not rawequal(gridRaster.canvas, canvas)
        local scaleChanged = not newCanvas and (gridRaster.width ~= width or gridRaster.scale ~= pixelsPerLine)
        local targetChanged = not newCanvas and (gridRaster.songView ~= songView or gridRaster.active ~= active
            or gridRaster.songOffset ~= songOffset or gridRaster.total ~= total or gridRaster.lpb ~= lpb)
        local pitchChanged = not newCanvas and (gridRaster.folded ~= folded or gridRaster.pitchOffset ~= pitchOffset
            or gridRaster.neutralFold ~= neutralFold)
        local bufferMiss = not newCanvas and not scaleChanged
            and (viewport < gridRaster.pixel or viewport + width > gridRaster.lastPixel)
        local redraw = force or newCanvas or scaleChanged or targetChanged or pitchChanged or bufferMiss
        local jumpDirection, jumpCount
        if not newCanvas and not scaleChanged and not targetChanged then
            jumpDirection, jumpCount = gridRaster.jumpDirection, gridRaster.jumpCount
            local delta = viewport - gridRaster.viewport
            if delta ~= 0 then
                local distance = math.abs(delta)
                if distance > gridRaster.normalReserve and distance <= width then
                    local direction = delta > 0 and 1 or -1
                    jumpCount = direction == jumpDirection and (jumpCount or 0) + 1 or 1
                    jumpDirection = direction
                else
                    jumpDirection, jumpCount = nil, nil
                end
                if profiler and profiler.active then
                    profiler.count("grid.scroll.steps")
                    if distance > gridRaster.canvasWidth - width then
                        profiler.count("grid.scroll.jump_over_total_reserve")
                    end
                    if distance >= width then profiler.count("grid.scroll.jump_at_least_viewport") end
                end
            end
        end
        if redraw then
            if profiler and profiler.active then
                -- Reasons can overlap, such as a target change that also invalidates the buffer.
                if force then profiler.count("grid.rebuild.forced") end
                if newCanvas then profiler.count("grid.rebuild.new_canvas") end
                if scaleChanged then profiler.count("grid.rebuild.scale") end
                if targetChanged then profiler.count("grid.rebuild.target") end
                if pitchChanged then profiler.count("grid.rebuild.pitch") end
                if bufferMiss then profiler.count("grid.rebuild.buffer_miss") end
            end
            local direction
            if bufferMiss and not targetChanged then direction = viewport < gridRaster.pixel and -1 or 1 end
            local forwardReserve = direction and direction == jumpDirection and jumpCount >= 2 and width or nil
            gridRaster = geometry.gridRasterWindow(width, pixelsPerLine, viewport, direction, forwardReserve)
            if forwardReserve and profiler and profiler.active then profiler.count("grid.rebuild.extended_reserve") end
            gridRaster.canvas, gridRaster.width, gridRaster.scale = canvas, width, pixelsPerLine
            gridRaster.songView, gridRaster.songOffset, gridRaster.active = songView, songOffset, active
            gridRaster.total, gridRaster.lpb = total, lpb
            gridRaster.folded, gridRaster.pitchOffset = folded, pitchOffset
            gridRaster.neutralFold = neutralFold
            if songView then
                local first = songOffset + gridRaster.pixel / pixelsPerLine
                local last = songOffset + gridRaster.lastPixel / pixelsPerLine
                gridRaster.slots = songView.visibleSlots(first, last)
                songView.refreshPreviews(first, last, gridRaster.slots)
            end
            if canvas.width ~= gridRaster.canvasWidth then canvas.width = gridRaster.canvasWidth end
        end
        gridRaster.viewport = viewport
        gridRaster.jumpDirection, gridRaster.jumpCount = jumpDirection, jumpCount
        local x = gridRaster.pixel - viewport
        local y = geometry.foldedRows() and 0 or ((geometry.noteOffset % 12) - 12) * geometry.gridStepSizeH
        if not canvas.origin or canvas.origin.x ~= x or canvas.origin.y ~= y then
            canvas.origin = {x = x, y = y}
            if profiler and profiler.active then profiler.count("canvas.move.grid") end
        end
        if redraw then
            if profiler and profiler.active then profiler.count("canvas.update.grid") end
            canvas:update()
        end
    end

    --scrollbar helpers
    function module.setScrollbarValue(val, scrollbar)
        scrollbar.value = geometry.clamp(val, scrollbar.min, scrollbar.max - scrollbar.pagestep)
    end

    function module.setScrollbarMax(max, pagestep, scrollbar)
        if max < pagestep then
            scrollbar.pagestep = 1
            scrollbar.max = 1
        else
            scrollbar.pagestep = 1
            scrollbar.max = max
            scrollbar.pagestep = pagestep
        end
    end

    local syncingNoteScrollbar = false
    local syncingStepScrollbar = false

    function module.syncStepScrollbar(count, page, value)
        syncingStepScrollbar = true
        local slider = module.stepSlider
        local atEnd = value >= count - page
        page = math.max(1, math.floor(page))
        if slider.max ~= count or slider.pagestep ~= page then module.setScrollbarMax(count, page, slider) end
        module.setScrollbarValue(atEnd and slider.max - slider.pagestep or math.floor(value + 0.5), slider)
        syncingStepScrollbar = false
    end

    function module.setHorizontalScrollStart(start)
        local target = host.noteTarget()
        if not target then return end
        local songView = geometry.songView
        local songMode = songView and songView.enabled()
        local length = songMode and songView.total or target.numberOfLines
        local before = (songMode and songView.start or geometry.stepOffset) + geometry.horizontalPhase
        if songMode then songView.setStart(start) else geometry.setHorizontalStart(start, length) end
        local after = (songMode and songView.start or geometry.stepOffset) + geometry.horizontalPhase
        module.syncStepScrollbar(length, geometry.horizontalSpan(), after)
        if before ~= after then
            session.refreshStates.refreshPianoRollNeeded = true
            session.refreshStates.refreshTimeline = true
        end
    end

    function module.scrollHorizontalLines(lines)
        if not geometry.continuousHorizontalZoom then
            module.setScrollbarValue(module.stepSlider.value + lines, module.stepSlider)
            return
        end
        local songView = geometry.songView
        local base = songView and songView.enabled() and songView.start or geometry.stepOffset
        module.setHorizontalScrollStart(base + geometry.horizontalPhase + lines)
    end

    function module.syncNoteScrollbar()
        local scrollbar = module.noteSlider
        local count, page = geometry.noteRowCount(), geometry.visibleNoteRows()
        syncingNoteScrollbar = true
        if scrollbar.max ~= count or scrollbar.pagestep ~= page then
            module.setScrollbarMax(count, page, scrollbar)
        end
        module.setScrollbarValue(count - page - geometry.noteOffset, scrollbar)
        syncingNoteScrollbar = false
    end

    --bring focus back to main dialog, when out of focus
    function module.restoreFocus()
        --dont set focus on note control refresh
        if module.windowObj and module.windowObj.visible
            and (not histogram.histogramObj or not histogram.histogramObj.visible)
        then
            module.windowObj:show()
        end
    end

    --create main piano roll dialog
    local noteControls = {}

    local function isControlEnabled(mode, canEditNotes, phraseMode)
        if mode == "song" then return not phraseMode end
        if mode == "transport" then return not phraseMode or host.phraseContext.valid end
        return canEditNotes and (not phraseMode or mode == "notes")
    end

    local function registerControl(kind, properties, mode)
        for _, name in ipairs({"notifier", "pressed", "released"}) do
            local callback = properties[name]
            if callback then
                properties[name] = function(...)
                    if isControlEnabled(mode, host.canEditNotes(), host.isPhraseMode()) then
                        return callback(...)
                    end
                end
            end
        end
        local view = module.vb[kind](module.vb, properties)
        noteControls[#noteControls + 1] = {view = view, mode = mode}
        return view
    end

    function module.noteControl(kind, properties, supportsPhrase)
        return registerControl(kind, properties, supportsPhrase and "notes" or "pattern")
    end

    function module.songControl(kind, properties, supportsPhrase)
        return registerControl(kind, properties, supportsPhrase and "transport" or "song")
    end

    function module.setNoteControlsEnabled(enabled)
        local timeline = module.vbw and module.vbw.timelinemousecontrol
        if timeline then timeline.cursor = enabled and "zoom" or "default" end
        local phraseMode = host.isPhraseMode()
        for _, entry in ipairs(noteControls) do
            local disabled = not isControlEnabled(entry.mode, enabled, phraseMode)
            if disabled and not entry.disabled then
                entry.wasActive = entry.view.active
                entry.view.active = false
            elseif not disabled and entry.disabled then
                entry.view.active = entry.wasActive
            end
            entry.disabled = disabled
        end
    end

    function module.setTimelineSliderPosition(x)
        local width = module.vbw.timelinemousecontrol.width
        local nScaled
        if geometry.continuousHorizontalZoom then
            nScaled = math.max(1, math.ceil(geometry.xToLine(x, geometry.pixelsPerLine(width))))
        else
            local resolution = defaultPreferences.sliderResolution
            local n = geometry.clamp(math.floor(x / width * resolution + 0.5), 1, resolution)
            nScaled = math.ceil(n / resolution * preferences.gridWidth.value * preferences.gridXZoom.value)
        end
        if host.isPhraseMode() then
            if host.canEditNotes() then editor.jumpToNoteInPattern(nScaled + geometry.stepOffset, true) end
            return
        end
        local transport = host.song.transport
        local looppos = math.floor(nScaled + 0.4) + geometry.stepOffset
        local editSequence = transport.edit_pos.sequence
        local songView = geometry.songView
        if songView and songView.enabled() then
            if not (input.modifier.keyControl or input.modifier.keyShift)
                or looppos < 1 or looppos > host.noteTarget().numberOfLines then return end
            editSequence = host.song.selected_sequence_index
        end
        local newloopset = false
        if input.modifier.keyControl and not input.modifier.keyShift then
            --first start, set new loop range
            if mouse.xypadpos.loopslider == nil then
                mouse.xypadpos.loopslider = looppos
            elseif looppos >= mouse.xypadpos.loopslider and looppos <= host.song.selected_pattern.number_of_lines then
                --set loop range
                host.song.transport.loop_range = {
                    renoise.SongPos(editSequence, mouse.xypadpos.loopslider),
                    renoise.SongPos(editSequence, looppos + 1)
                }
                newloopset = true
            elseif looppos < mouse.xypadpos.loopslider then
                --set loop range
                host.song.transport.loop_range = {
                    renoise.SongPos(editSequence, looppos),
                    renoise.SongPos(editSequence, mouse.xypadpos.loopslider + 1)
                }
                newloopset = true
            end
        elseif input.modifier.keyShift and not input.modifier.keyControl then
            --only when a looprange is set
            if timelineModule.loopingrange then
                local x = transport.loop_start.line
                local len = transport.loop_end.line - transport.loop_start.line
                if transport.loop_start.sequence ~= transport.loop_end.sequence then
                    len = host.song.selected_pattern.number_of_lines + 1 - transport.loop_start.line
                end

                --move loop selection
                if (mouse.xypadpos.loopslider == nil and looppos >= x and looppos < x + len) or mouse.xypadpos.loopslider then
                    if mouse.xypadpos.loopslider == nil then
                        mouse.xypadpos.loopslider = looppos - x
                    end
                    local newlooppos = math.min(host.song.selected_pattern.number_of_lines - len + 1,
                        math.max(looppos - mouse.xypadpos.loopslider, 1))
                    host.song.transport.loop_range = {
                        renoise.SongPos(editSequence, newlooppos),
                        renoise.SongPos(editSequence, newlooppos + len)
                    }
                    newloopset = true
                end
            end
        else
            --no control key is holded, so reset loop slider state
            mouse.xypadpos.loopslider = nil
            editor.jumpToNoteInPattern(geometry.computeAlignedGridSkipX(math.floor(nScaled + 0.5) + geometry.stepOffset), true)
        end
        if newloopset then
            --when new end loop is before current playback pos, restart from loop start
            if host.song.transport.playing
                and host.song.transport.playback_pos.sequence == host.song.transport.loop_start.sequence
                and host.song.transport.playback_pos.sequence == host.song.transport.loop_end.sequence
                and host.song.transport.playback_pos.line >= host.song.transport.loop_end.line
            then
                preview.playPatternFromLine(host.song)
            end
        end
    end

    function module.createPianoRollDialog(gridWidth, gridHeight, gridStepSizeW, gridStepSizeH)
        local laneHeight = 5 * gridStepSizeH
        noteControls = {}
        local stepY, stepHeight = timelineModule.positionStepGeometry(gridStepSizeH)
        local playCursor = module.vb:stack {
            width = gridStepSizeW * gridWidth,
            height = gridStepSizeH,
            autosize = false,
            mouse_events = {"down", "up", "double"},
            mouse_handler = timelineModule.handlePositionBarMouse,
            module.vb:canvas {
                id = "position_steps",
                width = gridStepSizeW * gridWidth,
                height = gridStepSizeH,
                mode = "transparent",
                render = profileRender("position_steps", function(context)
                    grid.recordCanvasRender("position")
                    timelineModule.renderPositionSteps(context)
                end),
            },
            module.vb:canvas {
                id = "se",
                width = 1,
                height = stepHeight + 2,
                mode = "transparent",
                visible = false,
                origin = {x = 0, y = stepY - 1},
                render = profileRender("position_edit", timelineModule.renderPositionEdit),
            },
            module.vb:canvas {
                id = "sp",
                width = 1,
                height = stepHeight,
                mode = "plain",
                visible = false,
                origin = {x = 0, y = stepY},
                render = profileRender("position_play", function(context)
                    context.fill_color = colors.colorStepOn
                    context:fill_rect(0, 0, context.size.width, context.size.height)
                end),
            },
        }
        gridRaster = nil
        local function renderGridRaster(context)
            local folded = geometry.foldedRows()
            local gH = folded and gridHeight or gridHeight + 12
            local activeRows = folded and geometry.visibleNoteRows() or gH
            local canvasWidth = context.size.width
            local h = gridStepSizeH
            local raster = gridRaster
            if not raster or not raster.lpb then
                context.fill_color = colors.colorBaseGridColor
                context:fill_rect(0, 0, context.size.width, context.size.height)
                return
            end
            local w, rasterPhase = raster.scale, raster.phase
            local gW = math.ceil(rasterPhase + canvasWidth / w)
            local steps = raster.total - raster.songOffset - raster.offset
            local mark = profiler and profiler.active and profiler.mark
            local before = mark and profiler.now()

            --fill color
            context.fill_color = colors.colorBaseGridColor
            context:fill_rect(0, 0, context.size.width, context.size.height)

            --row coloring
            if not raster.neutralFold then
                context.fill_color = colors.shadeColor(colors.colorBaseGridColor, preferences.outOfNoteScaleShadingAmount.value)
                for y = 0, gH - 1 do
                    local pitch = gH - y - 1
                    if folded then pitch = geometry.gridOffset2NoteValue(activeRows - y) end
                    if pitch and not scale.noteInScale(pitch % 12) then
                        context:fill_rect(0, y * h, canvasWidth, h)
                    end
                end
            end

            if mark then before = mark("canvas.grid.rows_fill", before) end
            --base grid
            local primaryLineColor = colors.shadeColor(colors.colorBaseGridColor,
                preferences.outOfNoteScaleShadingAmount.value + 0.2)
            context.fill_color = primaryLineColor
            for y = 0, gH do
                context:fill_rect(0, y * h, canvasWidth, 1)
            end

            local secondaryLineColor = colors.shadeColor(colors.colorBaseGridColor,
                preferences.outOfNoteScaleShadingAmount.value + 0.1)
            module.drawVerticalGrid(context, gW, w, h * gH, primaryLineColor, secondaryLineColor,
                raster.offset, rasterPhase, raster.lpb)

            if mark then before = mark("canvas.grid.base_lines", before) end
            --simple 3d emboss effect
            if preferences.gridEmbossEffectAmount.value > 0 then
                context.fill_color = { 255, 255, 255, 30 * preferences.gridEmbossEffectAmount.value }
                module.drawVerticalEmboss(context, gW, w, h * gH, rasterPhase)
                for y = 0, gH do
                    context:fill_rect(0, (y + 1) * h + 1, canvasWidth, 1)
                end
            end

            --octave lines
            context.fill_color = colors.shadeColor(colors.colorBaseGridColor,
                preferences.outOfNoteScaleShadingAmount.value + 0.5)
            local octaveRoot = preferences.gridHLines.value == 2 and 0
                or preferences.gridHLines.value == 3 and scale.currentScaleOffset and scale.currentScaleOffset - 1
            for y = 0, gH - 1 do
                local octaveLine
                if folded then
                    local pitch = geometry.gridOffset2NoteValue(activeRows - y)
                    local below = geometry.gridOffset2NoteValue(activeRows - y - 1)
                    octaveLine = octaveRoot and pitch and below
                        and math.floor((pitch - octaveRoot) / 12) ~= math.floor((below - octaveRoot) / 12)
                else
                    octaveLine = scale.currentScaleOffset and (
                        (preferences.gridHLines.value == 2 and (gH - y) % 12 == 1) or
                        (preferences.gridHLines.value == 3 and (gH - y - scale.currentScaleOffset) % 12 == 0))
                end
                if octaveLine then
                    context:fill_rect(0, (y + 1) * h, canvasWidth, 1)
                end
            end

            if mark then before = mark("canvas.grid.emboss_octaves", before) end
            module.drawBarBeatGrid(context, gW, w, h * gH, raster.lpb, raster.offset, rasterPhase)
            if mark then before = mark("canvas.grid.beats_and_bars", before) end

            if raster.songView then
                drawSongPreview(context, raster, h, geometry.visibleNoteRows())
                if mark then before = mark("canvas.grid.song_preview", before) end
            end
            --Darken sections in the grid that cannot be used
            context.fill_color = { 0, 0, 0, 125 }
            local activeEnd = math.max(0, geometry.lineToX(steps, w, rasterPhase))
            if activeEnd < canvasWidth then
                context:fill_rect(activeEnd, 0, canvasWidth - activeEnd, activeRows * h)
            end
            if activeRows < gH then
                context:fill_rect(0, activeRows * h, context.size.width, (gH - activeRows) * h)
            end
            if raster.songView then
                module.drawPatternBoundaries(context, raster, activeRows * h)
            end
            if mark then mark("canvas.grid.bounds", before) end
        end

        local gridBackground = module.vb:canvas {
            id = "canvas",
            width = gridStepSizeW * gridWidth,
            height = gridStepSizeH * (gridHeight + 12),
            mode = "plain",
            render = profileRender("grid", function(context)
                grid.recordCanvasRender("background")
                renderGridRaster(context)
            end),
        }
        local pianorollColumns = module.vb:stack {
            width = gridStepSizeW * gridWidth,
            height = gridStepSizeH * gridHeight,
            autosize = false,
            module.vb:stack {
                id = "pianorollColumns",
                mouse_events = {
                    "enter", "exit", "move", "drag", "down", "up", "double", "wheel"
                },
                mouse_handler = mouse.handleMouse,
                cursor = "default",
                autosize = false,
                width = gridStepSizeW * gridWidth,
                height = gridStepSizeH * gridHeight,
                gridBackground,
                module.vb:canvas {
                    id = "canvas_ghosttrack",
                    width = gridStepSizeW * gridWidth,
                    height = gridStepSizeH,
                    mode = "transparent",
                    visible = false,
                    render = profileRender("ghost", function(context)
                        grid.recordCanvasRender("ghost")
                        grid.renderGhostLayer(context)
                    end)
                },
            },
            module.vb:canvas {
                id = "canvas_selection",
                width = gridStepSizeW * gridWidth,
                height = gridStepSizeH * gridHeight,
                mode = "transparent", -- we do fill the entire canvas
                visible = false,
                render = profileRender("selection", function(context)
                    grid.recordCanvasRender("selection")
                    context.stroke_color = colors.colorStepOn
                    local preview = mouse.xypadpos.previewmode or mouse.songScrubActive()
                    context.line_width = preview and 4 or geometry.selectionOutlineWidth
                    context:begin_path()
                    if preview then
                        -- Draws a vertical line in preview mode
                        context:move_to(0, 0)
                        context:line_to(0, context.size.height)
                    else
                        -- Calculate grid dimensions
                        local w = geometry.pixelsPerLine(context.size.width)
                        local rx, rx2 = math.min(mouse.xypadpos.nx, mouse.xypadpos.x) - 1, math.max(mouse.xypadpos.nx, mouse.xypadpos.x)
                        local ry = geometry.noteRowTop(math.max(mouse.xypadpos.ny, mouse.xypadpos.y))
                        local ry2 = geometry.noteRowTop(math.min(mouse.xypadpos.ny, mouse.xypadpos.y) - 1)
                        if geometry.foldedRows() then
                            ry = geometry.clamp(ry, 0, context.size.height)
                            ry2 = geometry.clamp(ry2, 0, context.size.height)
                        end
                        -- Draws a rectangle based on the current xypadpos coordinates
                        local left, right = geometry.lineToX(rx, w), geometry.lineToX(rx2, w)
                        context:move_to(left, ry)
                        context:line_to(right, ry)
                        context:line_to(right, ry2)
                        context:line_to(left, ry2)
                        context:line_to(left, ry)
                    end
                    context:stroke()
                end)
            },
            module.vb:canvas {
                id = "locked_track_label",
                width = gridStepSizeW * gridWidth,
                height = gridStepSizeH * gridHeight,
                mode = "transparent",
                render = profileRender("locked_track", drawTrackLabel),
                visible = false,
            },
        }

        --horizontal scrollbar
        module.stepSlider = module.noteControl("scrollbar", {
            width = gridStepSizeW * gridWidth,
            height = math.max(16, gridStepSizeW / 2),
            min = 0,
            max = 1,
            background = "plain",
            pagestep = 1,
            notifier = function(number)
                if syncingStepScrollbar then return end
                number = math.floor(number)
                local songView = geometry.songView
                local songMode = songView and songView.enabled()
                local target = host.noteTarget()
                if not target then return end
                local length = songMode and songView.total or target.numberOfLines
                local span = geometry.horizontalSpan()
                local start = number >= length - math.floor(span) and math.max(0, length - span) or number
                module.setHorizontalScrollStart(start)
            end,
        }, true)

        --vertical scrollbar
        module.noteSlider = module.noteControl("scrollbar", {
            width = math.max(16, gridStepSizeW / 2),
            height = "100%",
            min = 0,
            max = defaultPreferences.noteValueMax,
            background = "plain",
            pagestep = gridHeight,
            notifier = function(number)
                if syncingNoteScrollbar then return end
                local noteOffset = geometry.noteRowCount() - math.floor(number) - geometry.visibleNoteRows()
                if noteOffset ~= geometry.noteOffset then
                    geometry.noteOffset = noteOffset
                    session.refreshStates.refreshPianoRollNeeded = true
                end
            end,
            value = 0
        }, true)

        local whiteKeys = module.vb:stack {
            id = "pianoKeys",
            height = gridStepSizeH * gridHeight,
            width = geometry.pianoKeyWidth,
            mouse_events = {
                "down", "double", "drag", "up", "enter", "exit", "wheel"
            },
            mouse_handler = mouse.handlePianoKeys,
            autosize = false
        }
        for y = gridHeight, 1, -1 do
            whiteKeys:add_child(
                module.noteControl("button", {
                    id = "k" .. tostring(y),
                    height = gridStepSizeH,
                    width = geometry.pianoKeyWidth,
                    color = { 255, 255, 255 },
                    visible = true,
                    origin = {
                        x = -1,
                        y = geometry.pianoKeyRowTop(y)
                    }
                }, true)
            )
        end

        local timelineHeight = gridStepSizeH + 2
        local timeline = module.vb:stack {
            id = "timelinemousecontrol",
            cursor = host.canEditNotes() and "zoom" or "default",
            width = gridStepSizeW * gridWidth,
            height = timelineHeight,
            autosize = false,
            background = "body",
            mouse_events = {
                "wheel", "move", "enter", "double", "down", "drag", "up"
            },
            mouse_handler = mouse.handleTimelineMouse,
            module.vb:canvas {
                id = "timeline_background",
                width = gridStepSizeW * gridWidth,
                height = timelineHeight,
                mode = "transparent",
                render = profileRender("ruler", function(context)
                    grid.recordCanvasRender("ruler")
                    timelineModule.renderTimelineBackground(context)
                end),
            },
            module.vb:canvas {
                id = "blockloop",
                width = 1,
                height = 2,
                mode = "plain",
                visible = false,
                origin = {x = 0, y = timelineHeight - 2},
                render = profileRender("loop", function(context)
                    context.fill_color = colors.colorLoopSelection
                    context:fill_rect(0, 0, context.size.width, context.size.height)
                end),
            },
        }

        module.windowContent = module.vb:column {
            toolbar.createToolbar(),
            module.vb:row {
                module.vb:column {
                    module.vb:row {
                        module.vb:column {
                            module.vb:column {
                                spacing = -1,
                                module.vb:row {
                                    margin = -1,
                                    module.vb:button {
                                        id = "trackcolor",
                                        height = (gridStepSizeH * 2) + 3,
                                        color = { 44, 77, 66 },
                                        active = true,
                                        width = geometry.pianoKeyWidth + module.noteSlider.width,
                                        notifier = function()
                                            if not host.isPhraseMode() and host.canEditNotes() then
                                                grid.switchGhostTrack()
                                            end
                                        end
                                    }
                                },
                                module.vb:row {
                                    spacing = -1,
                                    module.noteControl("button", {
                                        id = "mute",
                                        text = "M",
                                        tooltip = "Mute/Unmute current track",
                                        height = gridStepSizeH,
                                        width = (geometry.pianoKeyWidth + module.noteSlider.width) / 3 + 1,
                                        notifier = function()
                                            if host.song.selected_track.mute_state == 3 or host.song.selected_track.mute_state == 2 then
                                                host.song.selected_track:unmute()
                                            else
                                                host.song.selected_track:mute()
                                            end
                                            session.refreshStates.refreshControls = true
                                        end
                                    }),
                                    module.noteControl("button", {
                                        id = "solo",
                                        text = "S",
                                        height = gridStepSizeH,
                                        tooltip = "Solo/Unsolo current track",
                                        width = (geometry.pianoKeyWidth + module.noteSlider.width) / 3 + 1,
                                        notifier = function()
                                            host.song.selected_track:solo()
                                            session.refreshStates.refreshControls = true
                                        end
                                    }),
                                    module.noteControl("button", {
                                        id = "notepreview",
                                        bitmap = "Icons/Browser_AudioFile.bmp",
                                        height = gridStepSizeH + 3,
                                        tooltip = "Enable/Disable note preview",
                                        width = (geometry.pianoKeyWidth + module.noteSlider.width) / 3 + 1,
                                        notifier = function()
                                            preferences.notePreview.value = not preferences.notePreview.value
                                            session.refreshStates.refreshControls = true
                                        end
                                    }, true),
                                },
                            },
                            module.vb:column {
                                spacing = -1,
                                module.vb:row {
                                    module.noteSlider,
                                    whiteKeys,
                                },
                                noteLane.createDivider("note_lane_left_divider",
                                    geometry.pianoKeyWidth + module.noteSlider.width),
                                noteLane.createModePanel(geometry.pianoKeyWidth + module.noteSlider.width, laneHeight),
                                module.vb:space {
                                    height = 2
                                },
                                module.vb:row {
                                    margin = -1,
                                    spacing = 0,
                                    module.noteControl("button", {
                                        id = "foldnotes",
                                        bitmap = "Icons/Transport_PatternJumpOn.bmp",
                                        width = module.noteSlider.width,
                                        height = gridStepSizeH + 5,
                                        tooltip = "Fold: Off",
                                        notifier = function()
                                            input.updatePointerModifiers()
                                            grid.toggleFold(input.modifier.keyControl)
                                        end,
                                    }, true),
                                    module.noteControl("button", {
                                        id = "currentscale",
                                        text = "",
                                        width = geometry.pianoKeyWidth,
                                        height = gridStepSizeH + 5,
                                        tooltip = "Scale highlighting\nIf you hold down the Ctrl key while clicking, you switch to relative minor or major.",
                                        notifier = function()
                                            if input.modifier.keyControl then
                                                scale.switchToRelativeScale()
                                            else
                                                scaleDialog.showSetScaleDialog()
                                            end
                                        end
                                    }, true),
                                }
                            }
                        },
                    },
                },
                module.vb:column {
                    playCursor,
                    module.stepSlider,
                    module.vb:column {
                        timeline,
                        module.vb:row {
                            spacing = -(gridStepSizeW * gridWidth - (geometry.gridSpacing * (gridWidth))),
                            module.vb:row {
                                spacing = -(gridStepSizeW * (gridWidth) - (geometry.gridSpacing * (gridWidth))) - 4,
                                module.vb:space {
                                    width = gridStepSizeW * gridWidth - (geometry.gridSpacing * (gridWidth)),
                                },
                            },
                            module.vb:column {
                                spacing = -1,
                                pianorollColumns,
                                noteLane.createDivider("note_lane_grid_divider", gridStepSizeW * gridWidth),
                                noteLane.createView(gridStepSizeW * gridWidth, laneHeight),
                                module.vb:space {
                                    height = 2
                                },
                                module.vb:row {
                                    style = "panel",
                                    width = gridStepSizeW * gridWidth,
                                    module.vb:stack {
                                        width = gridStepSizeW * gridWidth,
                                        height = gridStepSizeH + 4,
                                        autosize = false,
                                        module.vb:column {
                                            width = gridStepSizeW * gridWidth,
                                            id = "key_state_panel",
                                            visible = false,
                                            origin = {
                                                x = 2,
                                                y = 0
                                            },
                                            module.vb:text {
                                                id = "key_state",
                                                text = "",
                                                font = "bold",
                                                style = "strong",
                                            },
                                        },
                                        module.vb:horizontal_aligner {
                                            width = gridStepSizeW * gridWidth,
                                            mode = "right",
                                            spacing = -2,
                                            module.vb:row {
                                                id = "chorddetection",
                                                spacing = -2,
                                                module.vb:row {
                                                    style = "panel",
                                                    margin = 1,
                                                    module.vb:space {
                                                        width = 2,
                                                    },
                                                    module.vb:vertical_aligner {
                                                        mode = "center",
                                                        module.vb:bitmap {
                                                            bitmap = "Icons/Browser_RenoiseSongFile.bmp",
                                                            mode = "transparent",
                                                            tooltip = "Notes",
                                                        },
                                                    },
                                                    module.vb:space {
                                                        width = 2,
                                                    },
                                                    module.vb:text {
                                                        id = "currentnotes",
                                                        width = 122,
                                                        text = "-",
                                                        font = "bold",
                                                        style = "strong",
                                                        align = "center",
                                                    },
                                                    module.vb:space {
                                                        width = 4,
                                                    },
                                                },
                                                module.vb:row {
                                                    style = "panel",
                                                    margin = 1,
                                                    module.vb:space {
                                                        width = 2,
                                                    },
                                                    module.vb:vertical_aligner {
                                                        mode = "center",
                                                        module.vb:bitmap {
                                                            bitmap = "Icons/Transport_ChordModeOff.bmp",
                                                            mode = "transparent",
                                                            tooltip = "Chord",
                                                        },
                                                    },
                                                    module.vb:space {
                                                        width = 2,
                                                    },
                                                    module.vb:text {
                                                        id = "currentchord",
                                                        width = 114,
                                                        text = "-",
                                                        font = "bold",
                                                        style = "strong",
                                                        align = "center",
                                                    },
                                                    module.vb:space {
                                                        width = 4,
                                                    },
                                                },
                                                module.vb:row {
                                                    style = "panel",
                                                    margin = 1,
                                                    module.vb:space {
                                                        width = 2,
                                                    },
                                                    module.vb:vertical_aligner {
                                                        mode = "center",
                                                        module.vb:bitmap {
                                                            bitmap = "Icons/Mixer_ShowDelay.bmp",
                                                            mode = "transparent",
                                                            tooltip = "Scale degree and roman numeral\n\n" ..
                                                                "Can help in creating chord progressions. Some common chord progressions used are:\n\n" ..
                                                                "I V IV vi - Axis of Awesome\nvi IV I V - Axis of Awesome\n" ..
                                                                "i bVII bVI V - Andalusian cadence\nI vi IV V - doo-wop progression\n" ..
                                                                "I bVII IV I - Mixolydian Vamp\nIV V7 iii vi - Common japanese chords\n" ..
                                                                "IV V7 vi - Common japanese chords\nii V I - Jazz chord progression / Changing key progression\n\n" ..
                                                                "And there are more ... :)",
                                                        },
                                                    },
                                                    module.vb:space {
                                                        width = 2,
                                                    },
                                                    module.vb:text {
                                                        id = "chordprog",
                                                        width = 110,
                                                        text = "-",
                                                        font = "bold",
                                                        style = "strong",
                                                        align = "center",
                                                    },
                                                    module.vb:space {
                                                        width = 4,
                                                    },
                                                },
                                                module.vb:row {
                                                    style = "panel",
                                                    margin = 1,
                                                    module.vb:space {
                                                        width = 2,
                                                    },
                                                    module.vb:vertical_aligner {
                                                        mode = "center",
                                                        module.vb:bitmap {
                                                            id = "gridresolutiontooltip",
                                                            bitmap = "Icons/MiddleFrame_Phrases.bmp",
                                                            mode = "transparent",
                                                            tooltip = "Grid resolution",
                                                        },
                                                    },
                                                    module.vb:space {
                                                        width = 2,
                                                    },
                                                    module.vb:text {
                                                        id = "gridresolution",
                                                        width = 56,
                                                        text = "-",
                                                        font = "bold",
                                                        style = "strong",
                                                        align = "center",
                                                    },
                                                    module.vb:space {
                                                        width = 4,
                                                    },
                                                },
                                            },
                                            module.vb:row {
                                                style = "panel",
                                                margin = 1,
                                                module.vb:vertical_aligner {
                                                    mode = "center",
                                                    module.vb:row {
                                                        module.vb:button {
                                                            bitmap = "Icons/Options.bmp",
                                                            width = 24,
                                                            tooltip = "Preferences ...",
                                                            notifier = function()
                                                                preferencesDialog.showPreferences()
                                                            end,
                                                        },
                                                        module.vb:button {
                                                            id = "note_lane_toggle",
                                                            bitmap = "Icons/Automation_Envelope.bmp",
                                                            width = 24,
                                                            color = {0, 0, 0},
                                                            tooltip = "Show/Hide note velocity and pan",
                                                            notifier = function()
                                                                noteLane.setVisible(not preferences.showNoteLane.value)
                                                            end,
                                                        },
                                                        module.vb:button {
                                                            id = "toolpanelbtn",
                                                            bitmap = "Icons/Folder_tool.bmp",
                                                            width = 24,
                                                            tooltip = "Show/Hide tool panel ...",
                                                            notifier = function()
                                                                preferences.showToolPanel.value =
                                                                    not preferences.showToolPanel.value
                                                                module.vbw.toolpanel.visible = preferences.showToolPanel.value
                                                                session.refreshStates.refreshControls = true
                                                            end,
                                                        },
                                                    },
                                                },
                                            },
                                        },
                                    },
                                }
                            },
                        },
                    },
                },
                toolPanel.createToolPanel(),
            }
        }
    end
end
