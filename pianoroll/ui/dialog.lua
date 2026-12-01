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

    function module.drawVerticalGrid(context, visibleLines, pixelsPerLine, height, primaryColor, secondaryColor)
        local skip = geometry.computeAlignedGridSkipX()
        for line = 0, visibleLines do
            context.stroke_color = (line + geometry.stepOffset) % skip == 0 and primaryColor or secondaryColor
            local x = line * pixelsPerLine
            context:begin_path()
            context:move_to(x, 0)
            context:line_to(x, height)
            context:stroke()
        end
        context.stroke_color = primaryColor
    end

    local function drawSongPreview(context, width, rowHeight, activeRows)
        local songView = geometry.songView
        local visible = songView.visibleLines()
        local active = host.song.selected_sequence_index
        local originRows = geometry.foldedRows() and 0 or 12 - geometry.noteOffset % 12
        for _, slot in ipairs(songView.visibleSlots()) do
            local start = slot.start - songView.start
            local first, last = math.max(0, start), math.min(visible, start + slot.length)
            if slot.index ~= active then
                context.fill_color = {0, 0, 0, 78}
                context:fill_rect(first * width, 0, (last - first) * width, context.size.height)
                context.fill_color = {166, 174, 178, 160}
                for _, note in ipairs(songView.previewNotes(slot)) do
                    local row = geometry.noteValue2GridRowOffset(note.note)
                    if row and row <= activeRows then
                        local left = math.max(first, start + note.line - 1 + (note.dly or 0) / 256)
                        local right = math.min(last, start + note.line - 1 + note.len + (note.end_dly or 0) / 256)
                        if left < right then
                            context:fill_rect(left * width, (originRows + activeRows - row) * rowHeight + 1,
                                (right - left) * width, rowHeight - 2)
                        end
                    end
                end
            end
        end
    end

    local function drawPatternBoundaries(context, width, height)
        local songView = geometry.songView
        local columns = songView.visibleLines()
        local base = colors.colorBaseGridColor
        local separator = colors.shadeColor(base, 0.82)
        local brightness = 0.2126 * base[1] + 0.7152 * base[2] + 0.0722 * base[3]
        local darkGrid = brightness < 44
        local function addBoundary(column)
            if column > 0 and column < columns then
                local x = math.floor(column * width + 0.5) - 1
                context.fill_color = separator
                context:fill_rect(x, 0, 2, height)
                if darkGrid then
                    context.fill_color = {76, 84, 89, 255}
                    context:fill_rect(x + 1, 0, 1, height)
                end
            end
        end
        for _, slot in ipairs(songView.visibleSlots()) do
            addBoundary(slot.start - songView.start)
        end
        addBoundary(songView.appendOffset())
    end

    function module.updateSongAppendMarker()
        local marker = module.vbw.song_append_marker
        if not marker then return end
        local songView = geometry.songView
        if not songView or not songView.enabled() or not host.canEditNotes() then
            marker.visible = false
            return
        end
        local gridView = module.vbw.pianorollColumns
        local left, right = songView.appendBounds(gridView.width)
        local available = right - left
        if available < songView.minAppendHitWidth then
            marker.visible = false
            return
        end
        local width = math.min(marker.height, available)
        marker.origin = {x = left + math.floor((available - width) / 2),
            y = math.floor((gridView.height - marker.height) / 2)}
        if marker.width ~= width then
            marker.width = width
            marker:update()
        end
        marker.visible = true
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
        if slider.max ~= count or slider.pagestep ~= page then module.setScrollbarMax(count, page, slider) end
        module.setScrollbarValue(value, slider)
        syncingStepScrollbar = false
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

    function module.createPianoRollDialog(gridWidth, gridHeight, gridStepSizeW, gridStepSizeH)
        noteControls = {}
        local playCursor = module.vb:stack {
            width = gridStepSizeW * gridWidth,
            height = gridStepSizeH,
            autosize = false,
        }
        playCursor:add_child(module.vb:button {
            id = "se",
            height = gridStepSizeH - 3,
            color = colors.colorStepOn,
            active = false,
            visible = true,
            origin = {
                x = -999,
                y = 2
            }
        })
        for x = 1, gridWidth * math.ceil(defaultPreferences.gridXZoomMax) do
            playCursor:add_child(module.noteControl("button", {
                id = "s" .. tostring(x),
                height = gridStepSizeH - 7,
                color = colors.colorStepOff,
                active = false,
                notifier = function() timelineModule.setPlaybackPos(x) end,
            }, true))
        end
        playCursor:add_child(module.vb:canvas {
            id = "sp",
            height = gridStepSizeH - 11,
            mode = "plain",
            visible = not host.isPhraseMode(),
            origin = {
                x = -999,
                y = 6
            },
            render = function(context)
                context.fill_color = colors.colorStepOn
                context:fill_rect(0, 0, context.size.width, context.size.height)
            end
        })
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
                module.vb:canvas {
                    id = "canvas",
                    width = gridStepSizeW * gridWidth,
                    height = gridStepSizeH * (gridHeight + 12),
                    mode = "plain", -- we do fill the entire canvas
                    render = function(context)
                        grid.recordCanvasRender("background")
                        local folded = geometry.foldedRows()
                        local gH = folded and gridHeight or gridHeight + 12
                        local activeRows = folded and geometry.visibleNoteRows() or gH
                        local gW = math.ceil(gridWidth * preferences.gridXZoom.value)
                        local w = context.size.width / gW
                        local h = gridStepSizeH
                        local target = host.noteTarget()
                        if not target then
                            context.fill_color = colors.colorBaseGridColor
                            context:fill_rect(0, 0, context.size.width, context.size.height)
                            return
                        end
                        local lpb, steps = target.lpb, target.numberOfLines

                        --fill color
                        context.fill_color = colors.colorBaseGridColor
                        context:fill_rect(0, 0, context.size.width, context.size.height)

                        --row coloring
                        context.fill_color = colors.shadeColor(colors.colorBaseGridColor, preferences.outOfNoteScaleShadingAmount.value)
                        for y = 0, gH - 1 do
                            local pitch = gH - y - 1
                            if folded then pitch = geometry.gridOffset2NoteValue(activeRows - y) end
                            if pitch and not scale.noteInScale(pitch % 12) then
                                context:begin_path()
                                context:move_to(0, y * h)
                                context:line_to(w * gW, y * h)
                                context:line_to(w * gW, (y + 1) * h)
                                context:line_to(0, (y + 1) * h)
                                context:fill()
                            end
                        end

                        --base grid
                        local primaryLineColor = colors.shadeColor(colors.colorBaseGridColor,
                            preferences.outOfNoteScaleShadingAmount.value + 0.2)
                        context.stroke_color = primaryLineColor
                        for y = 0, gH do
                            context:begin_path()
                            context:move_to(0, y * h)
                            context:line_to(w * gW, y * h)
                            context:stroke()
                        end

                        local secondaryLineColor = colors.shadeColor(colors.colorBaseGridColor,
                            preferences.outOfNoteScaleShadingAmount.value + 0.1)
                        module.drawVerticalGrid(context, gW, w, h * gH, primaryLineColor, secondaryLineColor)

                        --simple 3d emboss effect
                        if preferences.gridEmbossEffectAmount.value > 0 then
                            context.stroke_color = { 255, 255, 255, 30 * preferences.gridEmbossEffectAmount.value }
                            for x = 0, gW do
                                context:begin_path()
                                context:move_to((x * w) + 1, 0)
                                context:line_to((x * w) + 1, h * gH)
                                context:stroke()
                            end
                            for y = 0, gH do
                                context:begin_path()
                                context:move_to(0, ((y + 1) * h) + 1)
                                context:line_to(w * gW, ((y + 1) * h) + 1)
                                context:stroke()
                            end
                        end

                        --octave lines
                        context.stroke_color = colors.shadeColor(colors.colorBaseGridColor,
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
                                context:begin_path()
                                context:move_to(0, (y + 1) * h)
                                context:line_to(w * gW, (y + 1) * h)
                                context:stroke()
                            end
                        end

                        --bar lines
                        for x = 0, gW do
                            if (preferences.gridVLines.value == 2 and (x + geometry.stepOffset) % (lpb * 4) == 0) or
                                (preferences.gridVLines.value == 3 and (x + geometry.stepOffset) % lpb == 0)
                            then
                                context:begin_path()
                                context:move_to(x * w, 0)
                                context:line_to(x * w, h * gH)
                                context:stroke()
                            end
                        end

                        --beat lines
                        context.stroke_color = colors.shadeColor(colors.colorBaseGridColor,
                            preferences.outOfNoteScaleShadingAmount.value + 0.25)
                        for x = 0, gW do
                            if (preferences.gridVLines.value == 2 and (x + geometry.stepOffset) % lpb == 0)
                            then
                                context:begin_path()
                                context:move_to(x * w, 0)
                                context:line_to(x * w, h * gH)
                                context:stroke()
                            end
                        end

                        --bar/beat coloring
                        context.fill_color = { 0, 0, 0, 100 * preferences.oddBarsShadingAmount.value }
                        for x = lpb * -8, gW do
                            if (preferences.gridVLines.value == 2 and (x + geometry.stepOffset + (lpb * 4)) % (lpb * 8) == 0) or
                                (preferences.gridVLines.value == 3 and (x + geometry.stepOffset + lpb) % (lpb * 2) == 0)
                            then
                                context:begin_path()
                                context:move_to(x * w, 0)
                                if preferences.gridVLines.value == 3 then
                                    context:line_to((x + lpb) * w, 0)
                                    context:line_to((x + lpb) * w, h * gH)
                                else
                                    context:line_to((x + (lpb * 4)) * w, 0)
                                    context:line_to((x + (lpb * 4)) * w, h * gH)
                                end
                                context:line_to(x * w, h * gH)
                                context:fill()
                            end
                        end

                        local songMode = geometry.songView and geometry.songView.enabled()
                        if songMode then
                            drawSongPreview(context, w, h, geometry.visibleNoteRows())
                            steps = math.max(0, geometry.songView.total - geometry.songView.start)
                        end
                        --Darken sections in the grid that cannot be used
                        context.fill_color = { 0, 0, 0, 125 }
                        if steps < gW then
                            context:fill_rect(w * steps, 0, w * (gW - steps), activeRows * h)
                        end
                        if activeRows < gH then
                            context:fill_rect(0, activeRows * h, context.size.width, (gH - activeRows) * h)
                        end
                        if songMode then
                            local left, right = geometry.songView.appendBounds(context.size.width)
                            if left < right then
                                context.fill_color = colors.shadeColor(colors.colorBaseGridColor, 0.44)
                                context:fill_rect(left, 0, right - left, context.size.height)
                                if right < context.size.width then
                                    context.fill_color = colors.shadeColor(colors.colorBaseGridColor, 0.64)
                                    context:fill_rect(right, 0, context.size.width - right, context.size.height)
                                end
                            end
                            drawPatternBoundaries(context, w, activeRows * h)
                        end
                    end
                },
                module.vb:canvas {
                    id = "canvas_ghosttrack",
                    width = gridStepSizeW * gridWidth,
                    height = gridStepSizeH,
                    mode = "transparent",
                    visible = false,
                    render = function(context)
                        grid.recordCanvasRender("ghost")
                        grid.renderGhostLayer(context)
                    end
                },
                module.vb:canvas {
                    id = "song_append_marker",
                    width = 44,
                    height = 44,
                    mode = "transparent",
                    visible = false,
                    tooltip = "Double-click to append a pattern",
                    render = function(context)
                        local width, height = context.size.width, context.size.height
                        local arm = math.min(32, width - 4)
                        local thickness = math.min(4, math.floor(arm / 4))
                        context.fill_color = {202, 207, 211, 255}
                        context:fill_rect(math.floor((width - arm) / 2), math.floor((height - thickness) / 2),
                            arm, thickness)
                        context:fill_rect(math.floor((width - thickness) / 2), math.floor((height - arm) / 2),
                            thickness, arm)
                    end,
                },
            },
            module.vb:canvas {
                id = "canvas_selection",
                width = gridStepSizeW * gridWidth,
                height = gridStepSizeH * gridHeight,
                mode = "transparent", -- we do fill the entire canvas
                visible = false,
                render = function(context)
                    grid.recordCanvasRender("selection")
                    context.stroke_color = colors.colorStepOn
                    context.line_width = mouse.xypadpos.previewmode and 4 or 2
                    context:begin_path()
                    if mouse.xypadpos.previewmode then
                        -- Draws a vertical line in preview mode
                        context:move_to(0, 0)
                        context:line_to(0, geometry.noteRowTop(0))
                    else
                        -- Calculate grid dimensions
                        local gW = math.ceil(gridWidth * preferences.gridXZoom.value)
                        local w = context.size.width / gW
                        local rx, rx2 = math.min(mouse.xypadpos.nx, mouse.xypadpos.x) - 1, math.max(mouse.xypadpos.nx, mouse.xypadpos.x)
                        local ry = geometry.noteRowTop(math.max(mouse.xypadpos.ny, mouse.xypadpos.y))
                        local ry2 = geometry.noteRowTop(math.min(mouse.xypadpos.ny, mouse.xypadpos.y) - 1)
                        -- Draws a rectangle based on the current xypadpos coordinates
                        context:move_to(rx * w, ry)
                        context:line_to(rx2 * w, ry)
                        context:line_to(rx2 * w, ry2)
                        context:line_to(rx * w, ry2)
                        context:line_to(rx * w, ry)
                    end
                    context:stroke()
                end
            },
            module.vb:canvas {
                id = "locked_track_label",
                width = gridStepSizeW * gridWidth,
                height = gridStepSizeH * gridHeight,
                mode = "transparent",
                render = drawTrackLabel,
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
                if number ~= (songMode and songView.start or geometry.stepOffset) then
                    if songMode then songView.setStart(number) else geometry.stepOffset = number end
                    session.refreshStates.updateGridCanvas = true
                    session.refreshStates.refreshPianoRollNeeded = true
                    session.refreshStates.refreshTimeline = true
                end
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
                    local songView = geometry.songView
                    if geometry.foldedRows() or (songView and songView.enabled() and songView.hasVisibleNeighbors()) then
                        session.refreshStates.updateGridCanvas = true
                    end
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

        local timeline = module.vb:stack {
            id = "timelinemousecontrol",
            width = gridStepSizeW * gridWidth,
            height = gridStepSizeH + 2,
            autosize = false,
            mouse_events = {
                "wheel", "move", "double", "down"
            },
            mouse_handler = mouse.handleTimelineMouse,
            module.vb:minislider {
                width = gridStepSizeW * gridWidth,
                height = gridStepSizeH + 2,
                min = 1,
                max = defaultPreferences.sliderResolution,
                value = 1,
                notifier = function(n)
                    local nScaled = math.ceil(n / defaultPreferences.sliderResolution * preferences.gridWidth.value *
                        preferences.gridXZoom.value)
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
            },
            module.noteControl("button", {
                width = (gridStepSizeW * gridWidth) + 2,
                height = gridStepSizeH + 4,
                active = false,
                color = colors.colorKeyBlack,
                origin = {
                    x = -1,
                    y = 0
                },
            }),
            module.vb:column {
                module.vb:space {
                    width = gridStepSizeW * gridWidth - (geometry.gridSpacing * (gridWidth)) + 6,
                },
                module.vb:row {
                    margin = -1,
                    module.vb:space {
                        id = "blockloopspc",
                        width = gridStepSizeW * 1 - (geometry.gridSpacing * 1),
                        height = 5,
                    },
                    module.noteControl("button", {
                        id = "blockloop",
                        height = gridStepSizeH + 4,
                        width = gridStepSizeW * 3 - (geometry.gridSpacing * 2),
                        active = false,
                        visible = false,
                    }),
                },
            },
        }
        for i = 1, math.ceil(gridWidth * defaultPreferences.gridXZoomMax) do
            local temp = module.vb:text {
                origin = {
                    x = 0,
                    y = 0
                },
                id = "timeline" .. i,
                visible = false,
                height = gridStepSizeH + 4,
            }
            timeline:add_child(temp)
        end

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
                                        notifier = grid.toggleFold,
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
