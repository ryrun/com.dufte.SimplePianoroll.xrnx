return function(modules)
    local auxiliaryUi = modules.auxiliaryUi
    local vb, dialogs = auxiliaryUi.vbp, auxiliaryUi.dialogVars
    local controls = modules.controls
    local host = modules.host
    local music = modules.music
    local module = modules.sequencerDialog

    local stepsPerRow, maxSteps = 8, 64
    local maxVoltage = 8
    local settings = {steps = {}, octaveRange = 3, rootOctave = 4, transpose = 0, loop = false}
    local content, stepRows, scope, scaleButton, keySelector, liveToggle
    local rows, knobs = {}, {}
    local stepCount = 0
    local updatingSteps = false

    local function stepPositions()
        local steps = {}
        for index = 1, stepCount do steps[index] = knobs[index].rotary.value end
        return steps
    end

    local function generate()
        settings.steps = stepPositions()
        local ok, result = modules.sequencer.generate(settings)
        controls.showStatus(ok and string.format("%d notes generated.", result) or result)
    end

    local function generateIfLive()
        local window = dialogs.sequencerObj
        if window and window.visible and liveToggle.value and not updatingSteps then generate() end
    end

    local function updateSteps(positionAt)
        updatingSteps = true
        for index = 1, stepCount do knobs[index].rotary.value = positionAt(index) end
        updatingSteps = false
        generateIfLive()
    end

    local function shiftSteps(direction)
        if stepCount < 2 then return end
        local steps = stepPositions()
        updateSteps(function(index)
            return steps[(index - 1 - direction) % stepCount + 1]
        end)
    end

    local function updateVoltage(knob, position)
        knob.voltage.text = string.format("%.4f V", position * maxVoltage)
    end

    local function makeKnob(index)
        local knob = {
            voltage = vb:text {text = "0.0000 V", width = "100%", align = "center", font = "mono"},
        }
        knob.rotary = vb:rotary {
            min = 0,
            max = 1,
            default = 0,
            value = 0,
            size = {width = 28, height = 28},
            notifier = function(position)
                updateVoltage(knob, position)
                generateIfLive()
            end,
        }
        knob.view = vb:column {
            width = 58,
            spacing = 2,
            vb:text {text = tostring(index), width = "100%", align = "center"},
            vb:horizontal_aligner {width = "100%", mode = "center", knob.rotary},
            knob.voltage,
        }
        return knob
    end

    local function setStepCount(count)
        for index = stepCount + 1, count do
            local rowIndex = math.floor((index - 1) / stepsPerRow) + 1
            if not rows[rowIndex] then
                rows[rowIndex] = vb:horizontal_aligner {width = "100%", mode = "center", spacing = 2}
            end
            if not knobs[index] then knobs[index] = makeKnob(index) end
            local knob = knobs[index]
            local row = rows[rowIndex]
            row:add_view(knob.view)
            if (index - 1) % stepsPerRow == 0 then stepRows:add_view(row) end
        end
        for index = stepCount, count + 1, -1 do
            local row = rows[math.floor((index - 1) / stepsPerRow) + 1]
            if (index - 1) % stepsPerRow == 0 then stepRows:remove_view(row) end
            row:remove_view(knobs[index].view)
        end
        stepCount = count
        generateIfLive()
    end

    local function refreshScaleSelector()
        scaleButton.text = music.manualScaleNames[settings.scaleIndex] .. " ▾"
        scaleButton.width = 190
        keySelector.active = settings.scaleIndex ~= 1
    end

    local function labelled(label, view)
        return vb:column {
            spacing = 2,
            vb:text {text = label, width = "100%", align = "center"},
            view,
        }
    end

    local function integerBox(properties)
        local min, max = properties.min, properties.max
        properties.steps = {1, 4}
        properties.tostring = properties.tostring or tostring
        properties.tonumber = function(text)
            local value = tonumber(text)
            if value and value >= min and value <= max and value % 1 == 0 then return value end
        end
        return vb:valuebox(properties)
    end

    local function buildContent()
        stepRows = vb:column {width = "100%", spacing = 6}
        setStepCount(8)
        keySelector = vb:popup {
            width = 48,
            items = music.notesTable,
            notifier = function(value)
                settings.key = value
                generateIfLive()
            end,
        }
        scaleButton = vb:button {
            width = 190,
            text = music.manualScaleNames[1] .. " ▾",
            notifier = function()
                local entries = modules.scaleDialog.scaleMenuEntries(settings.scaleIndex, function(index)
                    if settings.scaleIndex == index then return end
                    settings.scaleIndex = index
                    refreshScaleSelector()
                    generateIfLive()
                end)
                host.app:show_menu(dialogs.sequencerObj, entries, scaleButton)
            end,
        }
        scope = vb:text {text = " ", width = "100%", align = "center"}
        local generateButton = vb:button {text = "Generate", active = true, notifier = generate}
        liveToggle = vb:checkbox {
            value = false,
            notifier = function(value) generateButton.active = not value end,
        }
        return vb:column {
            width = 704,
            margin = 8,
            spacing = 8,
            vb:horizontal_aligner {
                width = "100%",
                mode = "center",
                spacing = 8,
                labelled("Steps", integerBox {min = 1, max = maxSteps, value = stepCount, width = 64, notifier = setStepCount}),
                labelled("Octave Range", integerBox {
                    min = 1, max = 8, value = settings.octaveRange, width = 80,
                    notifier = function(value)
                        settings.octaveRange = value
                        generateIfLive()
                    end,
                }),
                labelled("Root Octave", integerBox {
                    min = 0, max = 9, value = settings.rootOctave, width = 75,
                    notifier = function(value)
                        settings.rootOctave = value
                        generateIfLive()
                    end,
                }),
                labelled("Transpose", integerBox {
                    min = -12, max = 12, value = settings.transpose, width = 68,
                    tostring = function(value)
                        if value > 0 then return "+" .. value end
                        return tostring(value)
                    end,
                    notifier = function(value)
                        settings.transpose = value
                        generateIfLive()
                    end,
                }),
                labelled("Step Length", vb:valuebox {
                    min = 1, max = 512, steps = {1, 2}, value = settings.stepLength, width = 80,
                    tonumber = controls.parseNoteLength,
                    tostring = controls.formatNoteLength,
                    notifier = function(value)
                        settings.stepLength = value
                        generateIfLive()
                    end,
                }),
                labelled("Scale", scaleButton),
                labelled("Key", keySelector),
            },
            vb:column {style = "group", width = "100%", margin = 6, stepRows},
            scope,
            vb:horizontal_aligner {
                width = "100%",
                mode = "center",
                spacing = 8,
                vb:button {
                    text = "Randomize",
                    notifier = function()
                        updateSteps(function() return math.random() end)
                    end,
                },
                vb:button {
                    text = "Shift Left",
                    notifier = function() shiftSteps(-1) end,
                },
                vb:button {
                    text = "Shift Right",
                    notifier = function() shiftSteps(1) end,
                },
                vb:checkbox {
                    value = settings.loop,
                    notifier = function(value)
                        settings.loop = value
                        generateIfLive()
                    end,
                },
                vb:text {text = "Loop"},
                generateButton,
                liveToggle,
                vb:text {text = "Live Generate"},
            },
        }
    end

    function module.show()
        local window = dialogs.sequencerObj
        if window and window.visible then
            window:show()
            return
        end
        if not content then
            settings.stepLength = controls.currentNoteLength
            content = buildContent()
        end
        liveToggle.value = false
        local index, key = modules.scale.displayScale()
        settings.scaleIndex, settings.key = index, key or 1
        keySelector.value = settings.key
        refreshScaleSelector()
        scope.text = host.isPhraseMode() and "Replaces notes in visible, unmuted note columns of the current phrase."
            or "Replaces notes in visible, unmuted note columns of the selected track in the current pattern."
        local title = "Sequencer - Simple Pianoroll v" .. host.manifest:property("Version").value
        dialogs.sequencerObj = host.app:show_custom_dialog(title, content, function(dialog, keyEvent)
            if keyEvent.name == "esc" then
                dialog:close()
                modules.dialog.restoreFocus()
                return
            end
            return keyEvent
        end)
    end
end
