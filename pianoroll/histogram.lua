return function(modules)
    local editor = modules.editor
    local geometry = modules.geometry
    local module = modules.histogram
    local histogramValues = modules.histogramValues
    local host = modules.host
    local scaleModule = modules.scale
    local selection = modules.selection
    local session = modules.session
    local auxiliaryUi = modules.auxiliaryUi
    local colors = modules.colors
    local dialog = modules.dialog
    local histogramContent
    local pitchModes = {"All notes", "Current scale"}
    local pentatonicPitchModes = {"All notes", "Current scale", "Pentatonic"}
    local updatingPitchModes = false

    --table for histogram
    local randomHistogramValues = {}

    --refresh histogram / apply values
    function module.refreshHistogramWindow(apply)
        if not host.canEditNotes() then return end
        local mode = auxiliaryUi.vbwp.histogrammode.value
        local sortMode = auxiliaryUi.vbwp.histogramasctype.value
        local pitchMode = auxiliaryUi.vbwp.histogrampitchmode
        pitchMode.visible = mode == 4
        if mode == 4 then
            local items = scaleModule.hasPentatonicScale() and pentatonicPitchModes or pitchModes
            if #pitchMode.items ~= #items then
                updatingPitchModes = true
                local previous = pitchMode.value
                pitchMode.items = items
                pitchMode.value = math.min(previous, #items)
                updatingPitchModes = false
            end
        end
        auxiliaryUi.vbwp.histocount.text = "Humanizing " .. tostring(#selection.noteSelection) .. " note values."
        if #selection.noteSelection > 0 then
            if sortMode == 2 then
                selection.sortNoteSelection(selection.sortFunc.sortFromLowToTop)
            else
                selection.sortNoteSelection(selection.sortFunc.sortLeftOneFirstFromLowToTop)
            end
        end
        local options = {
            mode = mode,
            asctype = sortMode,
            ascgroup = auxiliaryUi.vbwp.histogramascgroup.value,
            asc = auxiliaryUi.vbwp.histogramasc.value,
            chaos = auxiliaryUi.vbwp.histogramchaos.value,
            scale = auxiliaryUi.vbwp.histogramscale.value,
            offset = auxiliaryUi.vbwp.histogramoffset.value,
            pitchmode = pitchMode.value,
        }
        local values, newnotevalue, min, max =
            histogramValues.calculateHistogram(selection.noteSelection, options, randomHistogramValues, scaleModule.fitNoteToScale)
        if #selection.noteSelection > 0 then
            auxiliaryUi.vbwp.histomin.text = tostring(min)
            auxiliaryUi.vbwp.histomax.text = tostring(max)
        end
        if apply ~= nil and #newnotevalue > 0 then
            editor.applyHistogramValues(mode, newnotevalue)
        end
        --set histogram
        for i = 1, #values do
            local note = auxiliaryUi.vbwp["histogram" .. tostring(i)]
            note.height = geometry.clamp(100 / math.min(#selection.noteSelection, 5) * values[i], 5, 100)
            if auxiliaryUi.vbwp["histogrammode"].value == 1 then
                note.color = colors.colorVelocity
            elseif auxiliaryUi.vbwp["histogrammode"].value == 2 then
                note.color = colors.colorPan
            elseif auxiliaryUi.vbwp["histogrammode"].value == 3 then
                note.color = colors.colorDelay
            elseif auxiliaryUi.vbwp["histogrammode"].value == 4 then
                note.color = colors.colorNote
            end
        end
    end

    --init histogram start values and random values
    local function initHistogram()
        --
        host.song.transport.edit_mode = false
        if host.song.transport.follow_player then
            session.pauseFollowPlayerWhileEditing()
        end
        randomHistogramValues = {}
        --set random values
        math.randomseed(os.time())
        for i = 1, math.max(#selection.noteSelection, 1000) do
            randomHistogramValues[i] = math.random(1, 1000) / 1000 - 0.5
        end
        auxiliaryUi.vbwp.histogramscale.value = 1
        auxiliaryUi.vbwp.histogramchaos.value = 0
        auxiliaryUi.vbwp.histogramoffset.value = 0
        auxiliaryUi.vbwp.histogramasc.value = 0
        module.refreshHistogramWindow()
    end

    --histogram window
    function module.showHistogram()
        if not host.canEditNotes() then return end
        if histogramContent == nil then
            histogramContent = auxiliaryUi.vbp:column {
                spacing = -8,
                auxiliaryUi.vbp:row {
                    uniform = true,
                    margin = 5,
                    spacing = 5,
                    auxiliaryUi.vbp:column {
                        style = "group",
                        margin = 5,
                        uniform = true,
                        spacing = 4,
                        width = 432,
                        auxiliaryUi.vbp:switch {
                            id = "histogrammode",
                            width = "100%",
                            items = {
                                "Vol",
                                "Pan",
                                "Dly",
                                "Pitch",
                            },
                            notifier = function()
                                module.refreshHistogramWindow()
                            end
                        },
                        dialog.vb:horizontal_aligner {
                            mode = "center",
                            auxiliaryUi.vbp:switch {
                                width = "80%",
                                id = "histogrampitchmode",
                                items = pitchModes,
                                notifier = function()
                                    if not updatingPitchModes then module.refreshHistogramWindow() end
                                end
                            },
                        },
                        auxiliaryUi.vbp:row {
                            id = "histogram",
                            spacing = -4,
                            style = "border",
                        },
                        auxiliaryUi.vbp:horizontal_aligner {
                            mode = "justify",
                            auxiliaryUi.vbp:text {
                                id = "histomin",
                                text = "",
                                font = "mono",
                            },
                            auxiliaryUi.vbp:text {
                                align = "center",
                                id = "histocount",
                                text = "",
                            },
                            auxiliaryUi.vbp:text {
                                id = "histomax",
                                text = "",
                                font = "mono",
                            },
                        },
                        auxiliaryUi.vbp:horizontal_aligner {
                            mode = "distribute",
                            dialog.vb:column {
                                auxiliaryUi.vbp:text {
                                    text = "Offset:",
                                },
                                auxiliaryUi.vbp:valuebox {
                                    id = "histogramoffset",
                                    steps = { 0.02, 0.01 },
                                    min = -1,
                                    max = 1,
                                    value = 0,
                                    width = 80,
                                    tostring = function(v)
                                        return string.format("%.1f %%", v * 100)
                                    end,
                                    tonumber = function(v)
                                        v = string.gsub(v, "[^0-9.-]", "")
                                        if tonumber(v) == nil then
                                            v = 0
                                        end
                                        return tonumber(v) / 100
                                    end,
                                    notifier = function()
                                        module.refreshHistogramWindow()
                                    end
                                },
                            },
                            dialog.vb:column {
                                auxiliaryUi.vbp:text {
                                    text = "Scale:",
                                },
                                auxiliaryUi.vbp:valuebox {
                                    id = "histogramscale",
                                    steps = { 0.02, 0.01 },
                                    min = -2,
                                    max = 2,
                                    value = 1,
                                    width = 80,
                                    tostring = function(v)
                                        return string.format("%.1f %%", v * 100)
                                    end,
                                    tonumber = function(v)
                                        v = string.gsub(v, "[^0-9.-]", "")
                                        if tonumber(v) == nil then
                                            v = 100
                                        end
                                        return tonumber(v) / 100
                                    end,
                                    notifier = function()
                                        module.refreshHistogramWindow()
                                    end
                                },
                            },
                            dialog.vb:column {
                                auxiliaryUi.vbp:text {
                                    text = "Chaos:",
                                },
                                auxiliaryUi.vbp:valuebox {
                                    id = "histogramchaos",
                                    steps = { 0.02, 0.01 },
                                    min = -1,
                                    max = 1,
                                    value = 0,
                                    width = 80,
                                    tostring = function(v)
                                        return string.format("%.1f %%", v * 100)
                                    end,
                                    tonumber = function(v)
                                        v = string.gsub(v, "[^0-9.-]", "")
                                        if tonumber(v) == nil then
                                            v = 0
                                        end
                                        return tonumber(v) / 100
                                    end,
                                    notifier = function()
                                        module.refreshHistogramWindow()
                                    end
                                },
                            },
                            dialog.vb:column {
                                auxiliaryUi.vbp:popup {
                                    id = "histogramasctype",
                                    items = {
                                        "Asc by pos",
                                        "Asc by note",
                                    },
                                    width = 82,
                                    tooltip = "Apply ascending values by note position or by note pitch",
                                    notifier = function(i)
                                        if i == 1 then
                                            auxiliaryUi.vbwp.groupthem.text = "Group: note"
                                        else
                                            auxiliaryUi.vbwp.groupthem.text = "Group: pos"
                                        end
                                    end
                                },
                                auxiliaryUi.vbp:valuebox {
                                    id = "histogramasc",
                                    steps = { 0.02, 0.01 },
                                    min = -1,
                                    max = 1,
                                    value = 0,
                                    width = 80,
                                    tostring = function(v)
                                        return string.format("%.1f %%", v * 100)
                                    end,
                                    tonumber = function(v)
                                        v = string.gsub(v, "[^0-9.-]", "")
                                        if tonumber(v) == nil then
                                            v = 0
                                        end
                                        return tonumber(v) / 100
                                    end,
                                    notifier = function()
                                        module.refreshHistogramWindow()
                                    end
                                },
                                auxiliaryUi.vbp:row {
                                    auxiliaryUi.vbp:checkbox {
                                        id = "histogramascgroup",
                                        tooltip = "Group note or pos values and apply them the same value.",
                                        value = false,
                                    },
                                    auxiliaryUi.vbp:text {
                                        id = "groupthem",
                                        text = "Group: note",
                                    },
                                },
                            },
                            auxiliaryUi.vbp:vertical_aligner {
                                mode = "center",
                                auxiliaryUi.vbp:row {
                                    auxiliaryUi.vbp:button {
                                        text = "Apply",
                                        notifier = function()
                                            module.refreshHistogramWindow(true)
                                            session.refreshStates.refreshPianoRollNeeded = true
                                            initHistogram()
                                        end
                                    },
                                    auxiliaryUi.vbp:button {
                                        text = "Reset",
                                        notifier = function()
                                            initHistogram()
                                        end
                                    },
                                },
                            },
                        },
                        auxiliaryUi.vbp:text {
                            align = "center",
                            text = "Please note that only NoteOn events will be processed, and muted notes\nfor volume changes, as well as notes with column effects, will be ignored."
                        }
                    }
                },
                auxiliaryUi.vbp:horizontal_aligner {
                    mode = "center",
                    margin = auxiliaryUi.vbc.DEFAULT_DIALOG_MARGIN,
                    spacing = auxiliaryUi.vbc.DEFAULT_CONTROL_SPACING,
                    auxiliaryUi.vbp:button {
                        text = "Ok",
                        height = auxiliaryUi.vbc.DEFAULT_DIALOG_BUTTON_HEIGHT,
                        width = 100,
                        notifier = function()
                            module.histogramObj:close()
                            dialog.restoreFocus()
                        end
                    },
                },
            }
            for i = 1, 100 do
                auxiliaryUi.vbwp.histogram:add_child(
                    dialog.vb:vertical_aligner {
                        mode = "bottom",
                        height = 100,
                        auxiliaryUi.vbp:button {
                            id = "histogram" .. tostring(i),
                            width = 8,
                            height = 100,
                            active = false,
                            color = colors.colorVelocity,
                        },
                    }
                )
            end
        end
        initHistogram()
        if not module.histogramObj or not module.histogramObj.visible then
            module.histogramObj = host.app:show_custom_dialog(
                "Histogram - " .. "Simple Pianoroll v" .. host.manifest:property("Version").value,
                histogramContent, function(_, key)
                    if key.name == "esc" then
                        module.histogramObj:close()
                        dialog.restoreFocus()
                    end
                    return key
                end)
        else
            module.histogramObj:show()
        end
    end
end
