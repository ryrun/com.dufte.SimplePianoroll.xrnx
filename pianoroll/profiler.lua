return function(modules, clock)
    local module = modules.profiler
    local host = modules.host
    clock = clock or os.clock
    local capacity = 2048
    local current

    function module.count(name)
        if current then
            local counters = current.counters
            counters[name] = (counters[name] or 0) + 1
        end
    end

    local function record(recording, name, elapsed)
        local bucket = recording.sections[name]
        if not bucket then
            bucket = {count = 0, total = 0, maximum = 0, samples = {}}
            recording.sections[name] = bucket
        end
        bucket.count = bucket.count + 1
        bucket.total = bucket.total + elapsed
        bucket.maximum = math.max(bucket.maximum, elapsed)
        bucket.samples[(bucket.count - 1) % capacity + 1] = elapsed
    end

    module.now = clock

    function module.mark(name, before)
        local now = clock()
        if current then record(current, name, (now - before) * 1000) end
        return now
    end

    local function finish(recording, name, before, ...)
        record(recording, name, (clock() - before) * 1000)
        return ...
    end

    function module.wrap(name, callback)
        return function(...)
            if not current then return callback(...) end
            return finish(current, name, clock(), callback(...))
        end
    end

    local function describeViewport()
        local geometry, dialog = modules.geometry, modules.dialog
        local preferences = modules.settings.preferences
        local target = host.canEditNotes() and host.noteTarget() or nil
        local views = dialog.vbw
        local viewport = views and views.pianorollColumns
        local canvas = views and views.canvas
        local ghostCanvas = views and views.canvas_ghosttrack
        local songMode = geometry.songView and geometry.songView.enabled()
        return string.format("view=%s; grid=%sx%s view px; canvas=%sx%s view px; target lines=%s; visible lines=%s; lane=%s; ghost=%s",
            not target and "none" or target.isPhrase and "phrase" or songMode and "song sequence" or "single pattern",
            viewport and viewport.width or "-", viewport and viewport.height or "-",
            canvas and canvas.width or "-", canvas and canvas.height or "-",
            target and target.numberOfLines or "-",
            viewport and string.format("%.2f", geometry.horizontalSpan()) or "-",
            preferences.showNoteLane.value and "on" or "off",
            ghostCanvas and ghostCanvas.visible and "on" or "off")
    end

    function module.start()
        if current then return end
        current = {sections = {}, counters = {}, started = os.time(), viewport = describeViewport()}
        module.active = true
    end

    local function sortedKeys(map)
        local keys = {}
        for key in pairs(map) do keys[#keys + 1] = key end
        table.sort(keys)
        return keys
    end

    function module.stop()
        local result = current
        if not result then return end
        current, module.active = nil, false
        local lines = {
            "Simple Pianoroll performance report",
            string.format("Platform=%s; Renoise=%s; build=%s; recording=%ds (os.time)",
                os.platform and os.platform() or "unknown", renoise.RENOISE_VERSION or "unknown",
                host.manifest:property("BuildInfo").value, os.difftime(os.time(), result.started)),
            "Start: " .. result.viewport,
            "End: " .. describeViewport(),
            "Counters (unlisted = 0):",
        }
        for _, name in ipairs(sortedKeys(result.counters)) do
            lines[#lines + 1] = string.format("%s: %d", name, result.counters[name])
        end
        lines[#lines + 1] = "Section durations in ms (os.clock; platform-dependent semantics; nested totals overlap)."
        lines[#lines + 1] = "Median and p95 use the latest " .. capacity
            .. " samples at most. Canvas callbacks exclude native presentation."
        for _, name in ipairs(sortedKeys(result.sections)) do
            local bucket = result.sections[name]
            local samples = bucket.samples
            table.sort(samples)
            local size = #samples
            local middle = math.floor((size + 1) / 2)
            local median = (samples[middle] + samples[math.ceil((size + 1) / 2)]) / 2
            lines[#lines + 1] = string.format("%s: n=%d total=%.3f median=%.3f p95=%.3f max=%.3f sampled=%d",
                name, bucket.count, bucket.total, median, samples[math.ceil(size * 0.95)], bucket.maximum, size)
        end
        return table.concat(lines, "\n")
    end

    function module.register()
        local function measure(owner, key, name)
            owner[key] = module.wrap(name, owner[key])
        end

        measure(modules.mouse, "handleMouse", "lua.input.grid")
        measure(modules.mouse, "handleTimelineMouse", "lua.input.timeline")
        measure(modules.mouse, "handlePianoKeys", "lua.input.keyboard")
        measure(modules.timeline, "handlePositionBarMouse", "lua.input.position")
        measure(modules.pattern, "readPatternNotes", "lua.read_notes")
        measure(modules.geometry.songView, "refreshPreviews", "lua.song_previews")
        measure(modules.grid, "fillPianoRoll", "lua.grid.refresh")
        measure(modules.grid, "redrawNotes", "lua.grid.drag")
        measure(modules.grid, "drawNotesToGrid", "lua.grid.note_buttons")
        measure(modules.grid, "clearNoteButtons", "lua.grid.clear_buttons")
        measure(modules.selection, "syncPatternNotes", "lua.grid.sync_selection")
        measure(modules.grid, "refreshGhostLayer", "lua.ghost.refresh")
        measure(modules.dialog, "refreshGridBackground", "lua.background.refresh")
        measure(modules.noteLane, "refresh", "lua.note_lane.refresh")
        measure(modules.timeline, "fillTimeline", "lua.timeline.refresh")
        measure(modules.timeline, "refreshPositionSteps", "lua.position.refresh")

        host.tool:add_menu_entry {
            name = "Main Menu:Tools:Simple Pianoroll:Toggle Performance Recording",
            invoke = function()
                if module.active then
                    for line in module.stop():gmatch("[^\n]+") do print(line) end
                    host.app:show_status("Simple Pianoroll: Performance report written to the Scripting Terminal.")
                else
                    module.start()
                    host.app:show_status("Simple Pianoroll: Performance recording started.")
                end
            end,
        }
    end
end
