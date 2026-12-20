return function(modules)
    local auxiliaryUi = modules.auxiliaryUi
    local vb, dialogs = auxiliaryUi.vbp, auxiliaryUi.dialogVars
    local controls = modules.controls
    local colors = modules.colors
    local host = modules.host
    local music = modules.music
    local module = modules.sequencerDialog

    local stepsPerRow, maxSteps = 8, 64
    local stepWidth = 58
    local maxVoltage = 8
    local kinds = {"note", "tie", "rest"}
    local kindIndices = {note = 1, tie = 2, rest = 3}
    local settings = {octaveRange = 3, rootOctave = 4, transpose = 0, loop = false}
    local content, stepRows, scope, scaleButton, keySelector, liveToggle
    local randomizeButton, randomPitch, randomKind, randomAccent, randomSlide, complexRandomOptions
    local rows, knobs = {}, {}
    local stepCount = 0
    local updatingSteps = false
    local complexMode, slideAvailable = false, false

    local function activeSteps()
        local steps = {}
        for index = 1, stepCount do steps[index] = knobs[index].step end
        return steps
    end

    local function generate(live)
        local steps = activeSteps()
        settings.stepOptions = complexMode and steps or nil
        settings.steps = {}
        for index, step in ipairs(steps) do settings.steps[index] = step.pitch end
        local ok, result = modules.sequencer.generate(settings, live)
        controls.showStatus(ok and string.format("%d notes generated.", result) or result)
    end

    local function generateIfLive()
        local window = dialogs.sequencerObj
        if window and window.visible and liveToggle.value and not updatingSteps then generate(true) end
    end

    local function refreshStepButtons(knob)
        local playsNote = knob.step.kind == "note"
        knob.accent.active = playsNote
        knob.accent.color = knob.step.accent and colors.colorStepOn or colors.colorDefault
        knob.slide.active = playsNote and slideAvailable
        knob.slide.color = knob.step.slide and colors.colorStepOn or colors.colorDefault
        knob.slide.tooltip = slideAvailable and "Slide: Overlap the next note for mono legato"
            or "Slide: Enable the Delay column in the current track or phrase"
        knob.lock.color = knob.step.locked and colors.colorStepOn or colors.colorDefault
        knob.lock.tooltip = knob.step.locked and "Unlock this step for randomizing" or "Lock this step when randomizing"
    end

    local function randomizeOptions()
        return {
            pitch = randomPitch.value,
            kind = complexMode and randomKind.value,
            accent = complexMode and randomAccent.value,
            slide = complexMode and slideAvailable and randomSlide.value,
        }
    end

    local function refreshRandomizeButton()
        if not randomizeButton then return end
        local options = randomizeOptions()
        randomizeButton.active = options.pitch or options.kind or options.accent or options.slide
    end

    function module.refreshTarget()
        local window = dialogs.sequencerObj
        if not complexMode or not window or not window.visible then return end
        local target = host.canEditNotes() and host.noteTarget()
        local enabled = target and target.columns.delay_column_visible == true or false
        if slideAvailable == enabled then return end
        slideAvailable = enabled
        randomSlide.active = enabled
        refreshRandomizeButton()
        for _, knob in ipairs(knobs) do refreshStepButtons(knob) end
    end

    local function updateSteps(steps)
        updatingSteps = true
        for index, step in ipairs(steps) do
            local knob = knobs[index]
            knob.step = step
            knob.rotary.value = step.pitch
            knob.kind.value = kindIndices[step.kind]
            refreshStepButtons(knob)
        end
        updatingSteps = false
        generateIfLive()
    end

    local function randomizeSteps(options)
        local steps = activeSteps()
        if modules.sequencer.randomizeSteps(steps, options) then updateSteps(steps) end
    end

    local function shiftSteps(direction)
        if stepCount < 2 then return end
        local steps, shifted = activeSteps(), {}
        for index = 1, stepCount do shifted[index] = steps[(index - 1 - direction) % stepCount + 1] end
        updateSteps(shifted)
    end

    local function updateVoltage(knob, position)
        knob.voltage.text = string.format("%.4f V", position * maxVoltage)
    end

    local function makeKnob(index)
        local knob = {
            step = {pitch = 0, kind = "note", accent = false, slide = false},
            voltage = vb:text {text = "0.0000 V", width = "100%", align = "center", font = "mono"},
        }
        knob.rotary = vb:rotary {
            min = 0,
            max = 1,
            default = 0,
            value = 0,
            size = {width = 28, height = 28},
            notifier = function(position)
                knob.step.pitch = position
                updateVoltage(knob, position)
                generateIfLive()
            end,
        }
        knob.kind = vb:popup {
            width = stepWidth,
            items = {"Note", "Tie", "Rest"},
            tooltip = "Step type: Note, Tie or Rest",
            value = 1,
            notifier = function(value)
                knob.step.kind = kinds[value]
                refreshStepButtons(knob)
                generateIfLive()
            end,
        }
        knob.accent = vb:button {
            bitmap = "Icons/ArrowUp.bmp",
            width = 28,
            tooltip = "Accent: Play this note with velocity 127",
            notifier = function()
                knob.step.accent = not knob.step.accent
                refreshStepButtons(knob)
                generateIfLive()
            end,
        }
        knob.slide = vb:button {
            bitmap = "Icons/Instrument_Legato.bmp",
            width = 28,
            notifier = function()
                knob.step.slide = not knob.step.slide
                refreshStepButtons(knob)
                generateIfLive()
            end,
        }
        knob.lock = vb:button {
            bitmap = "Icons/Lock.bmp",
            width = 24,
            notifier = function()
                knob.step.locked = not knob.step.locked
                refreshStepButtons(knob)
            end,
        }
        knob.options = vb:column {
            width = stepWidth,
            visible = complexMode,
            spacing = 2,
            knob.kind,
            vb:row {spacing = 2, knob.accent, knob.slide},
        }
        refreshStepButtons(knob)
        knob.view = vb:column {
            width = stepWidth,
            spacing = 2,
            vb:text {text = tostring(index), width = "100%", align = "center"},
            vb:horizontal_aligner {width = "100%", mode = "center", knob.rotary},
            knob.voltage,
            knob.options,
            vb:horizontal_aligner {width = "100%", mode = "center", knob.lock},
        }
        return knob
    end

    local function setStepCount(count)
        for index = stepCount + 1, count do
            local rowIndex = math.floor((index - 1) / stepsPerRow) + 1
            if not rows[rowIndex] then
                rows[rowIndex] = vb:horizontal_aligner {width = "100%", mode = "center", spacing = 10}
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
        stepRows = vb:column {width = "100%", spacing = 10}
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
        local generateButton = vb:button {text = "Generate", active = true, notifier = function() generate() end}
        liveToggle = vb:checkbox {value = false}
        randomPitch = vb:checkbox {value = true, notifier = refreshRandomizeButton}
        randomKind = vb:checkbox {value = false, notifier = refreshRandomizeButton}
        randomAccent = vb:checkbox {value = false, notifier = refreshRandomizeButton}
        randomSlide = vb:checkbox {value = false, active = false, notifier = refreshRandomizeButton}
        complexRandomOptions = vb:row {
            visible = complexMode, spacing = 8,
            randomKind, vb:text {text = "Tie / Rest"},
            randomAccent, vb:text {text = "Accent"},
            randomSlide, vb:text {text = "Slide"},
        }
        randomizeButton = vb:button {
            text = "Randomize",
            tooltip = "Randomize the selected step properties",
            active = true,
            notifier = function()
                module.refreshTarget()
                if randomizeButton.active then randomizeSteps(randomizeOptions()) end
            end,
        }
        return vb:column {
            width = 704,
            margin = 8,
            spacing = 8,
            vb:horizontal_aligner {
                width = "100%", mode = "center",
                vb:switch {
                    items = {"Simple", "Complex"}, width = 160, value = 1,
                    notifier = function(value)
                        complexMode = value == 2
                        for _, knob in ipairs(knobs) do
                            knob.options.visible = complexMode
                        end
                        complexRandomOptions.visible = complexMode
                        module.refreshTarget()
                        refreshRandomizeButton()
                        generateIfLive()
                    end,
                },
            },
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
            vb:column {
                style = "group", width = "100%", margin = 6, spacing = 6,
                stepRows,
                vb:horizontal_aligner {
                    width = "100%", mode = "center", spacing = 8,
                    vb:button {text = "Shift Left", notifier = function() shiftSteps(-1) end},
                    vb:button {text = "Shift Right", notifier = function() shiftSteps(1) end},
                },
            },
            scope,
            vb:horizontal_aligner {
                width = "100%", mode = "center", spacing = 8,
                vb:column {
                    style = "group", width = 310, margin = 6, spacing = 4,
                    vb:horizontal_aligner {width = "100%", mode = "center", randomizeButton},
                    vb:horizontal_aligner {
                        width = "100%", mode = "center", spacing = 8,
                        randomPitch, vb:text {text = "Pitch"},
                        complexRandomOptions,
                    },
                },
                vb:column {
                    style = "group", width = 310, margin = 6, spacing = 4,
                    vb:horizontal_aligner {width = "100%", mode = "center", generateButton},
                    vb:horizontal_aligner {
                        width = "100%", mode = "center", spacing = 8,
                        vb:checkbox {
                            value = settings.loop,
                            notifier = function(value)
                                settings.loop = value
                                generateIfLive()
                            end,
                        },
                        vb:text {text = "Loop"},
                        liveToggle, vb:text {text = "Live Generate"},
                    },
                },
            },
        }
    end

    function module.show()
        local window = dialogs.sequencerObj
        if window and window.visible then
            module.refreshTarget()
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
        module.refreshTarget()
    end
end
