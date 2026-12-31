return function(modules)
    local host = modules.host
    local music = modules.music
    local preferences = modules.settings.preferences
    local scaleDialog = modules.scaleDialog
    local defaultPreferences = modules.settings.defaultPreferences
    local session = modules.session
    local auxiliaryUi = modules.auxiliaryUi
    local colors = modules.colors
    local dialog = modules.dialog
    local module = modules.preferencesDialog

    --preferences window
    function module.showPreferences()
        auxiliaryUi.dialogVars.preferencesWasShown = true
        if auxiliaryUi.dialogVars.preferencesContent == nil then
            --preinit colors, when piano roll wasn't opened before
            if not dialog.vbw then
                colors.initColors()
            end
            auxiliaryUi.dialogVars.preferencesContent = auxiliaryUi.vbp:column {
                spacing = -8,
                auxiliaryUi.vbp:row {
                    auxiliaryUi.vbp:row {
                        uniform = true,
                        margin = 5,
                        spacing = 5,
                        auxiliaryUi.vbp:column {
                            style = "group",
                            margin = 5,
                            spacing = 4,
                            auxiliaryUi.vbp:text {
                                text = "Piano roll grid",
                                width = "100%",
                                font = "bold",
                                style = "strong",
                                align = "center",
                            },
                            auxiliaryUi.vbp:horizontal_aligner {
                                mode = "justify",
                                auxiliaryUi.vbp:text {text = "Pattern view:", width = "50%"},
                                auxiliaryUi.vbp:popup {
                                    id = "song_sequence_view",
                                    items = {"Single Pattern", "Song Sequence"},
                                    value = preferences.songSequenceView.value and 2 or 1,
                                    width = "50%",
                                    notifier = function(value)
                                        if value == 1 then modules.mouse.cancelSongScrub() end
                                        local songMode = value == 2
                                        if songMode ~= preferences.songSequenceView.value then
                                            modules.geometry.resetHorizontalViewport()
                                            preferences.songSequenceView.value = songMode
                                        end
                                        session.refreshStates.refreshAfterPreferencesClose = true
                                    end,
                                },
                            },
                            auxiliaryUi.vbp:horizontal_aligner {
                                mode = "justify",
                                auxiliaryUi.vbp:text {
                                    text = "Grid size:",
                                },
                                auxiliaryUi.vbp:row {
                                    auxiliaryUi.vbp:valuebox {
                                        steps = { 1, 2 },
                                        min = 16,
                                        max = 256,
                                        bind = preferences.gridWidth,
                                        notifier = function()
                                            session.refreshStates.rebuildWindowDialog = true
                                        end
                                    },
                                    auxiliaryUi.vbp:text { text = "x", align = "center", },
                                    auxiliaryUi.vbp:valuebox {
                                        steps = { 1, 2 },
                                        min = 16,
                                        max = 64,
                                        bind = preferences.gridHeight,
                                        notifier = function()
                                            session.refreshStates.rebuildWindowDialog = true
                                        end
                                    },
                                },
                            },
                            auxiliaryUi.vbp:text {
                                text = "Grid size settings takes effect,\nwhen the piano roll will be reopened.",
                            },
                            auxiliaryUi.vbp:horizontal_aligner {
                                mode = "justify",
                                auxiliaryUi.vbp:text {
                                    text = "Vertical grid lines:",
                                    width = "50%"
                                },
                                auxiliaryUi.vbp:popup {
                                    width = "50%",
                                    bind = preferences.gridVLines,
                                    items = {
                                        "None",
                                        "Per bar",
                                        "Per beat",
                                    },
                                },
                            },
                            auxiliaryUi.vbp:horizontal_aligner {
                                mode = "justify",
                                auxiliaryUi.vbp:text {
                                    text = "Horizontal grid lines:",
                                    width = "50%"
                                },
                                auxiliaryUi.vbp:popup {
                                    width = "50%",
                                    items = {
                                        "None",
                                        "Per octave",
                                        "Per root note",
                                    },
                                    bind = preferences.gridHLines,
                                },
                            },
                            auxiliaryUi.vbp:horizontal_aligner {
                                mode = "justify",
                                auxiliaryUi.vbp:text {
                                    text = "Click area size for scaling (px):",
                                },
                                auxiliaryUi.vbp:valuebox {
                                    steps = { 1, 2 },
                                    min = 6,
                                    max = 15,
                                    bind = preferences.clickAreaSizeForScalingPx,
                                    tostring = function(v)
                                        return string.format("%i", v)
                                    end,
                                    tonumber = function(v)
                                        return tonumber(v)
                                    end
                                },
                            },
                            auxiliaryUi.vbp:horizontal_aligner {
                                mode = "justify",
                                auxiliaryUi.vbp:text {
                                    text = "Shading amount of out of scale notes:",
                                },
                                auxiliaryUi.vbp:valuebox {
                                    steps = { 0.01, 0.1 },
                                    min = 0,
                                    max = 1,
                                    bind = preferences.outOfNoteScaleShadingAmount,
                                    tostring = function(v)
                                        return string.format("%.2f", v)
                                    end,
                                    tonumber = function(v)
                                        return tonumber(v)
                                    end
                                },
                            },
                            auxiliaryUi.vbp:horizontal_aligner {
                                mode = "justify",
                                auxiliaryUi.vbp:text {
                                    text = "Shading amount of odd bars:",
                                },
                                auxiliaryUi.vbp:valuebox {
                                    steps = { 0.01, 0.1 },
                                    min = 0,
                                    max = 1,
                                    bind = preferences.oddBarsShadingAmount,
                                    tostring = function(v)
                                        return string.format("%.2f", v)
                                    end,
                                    tonumber = function(v)
                                        return tonumber(v)
                                    end
                                },
                            },
                            auxiliaryUi.vbp:horizontal_aligner {
                                mode = "justify",
                                auxiliaryUi.vbp:text {
                                    text = "Shading amount of odd beats:",
                                },
                                auxiliaryUi.vbp:valuebox {
                                    steps = { 0.01, 0.1 },
                                    min = 0,
                                    max = 1,
                                    bind = preferences.oddBeatShadingAmount,
                                    tostring = function(v)
                                        return string.format("%.2f", v)
                                    end,
                                    tonumber = function(v)
                                        return tonumber(v)
                                    end
                                },
                            },
                            auxiliaryUi.vbp:horizontal_aligner {
                                mode = "justify",
                                auxiliaryUi.vbp:text {
                                    text = "Shading amount for scale part of notes:",
                                },
                                auxiliaryUi.vbp:valuebox {
                                    steps = { 0.01, 0.1 },
                                    min = 0,
                                    max = 1,
                                    bind = preferences.scaleBtnShadingAmount,
                                    tostring = function(v)
                                        return string.format("%.2f", v)
                                    end,
                                    tonumber = function(v)
                                        return tonumber(v)
                                    end
                                },
                            },
                            auxiliaryUi.vbp:horizontal_aligner {
                                mode = "justify",
                                auxiliaryUi.vbp:text {
                                    text = "Shading amount of root keys:",
                                },
                                auxiliaryUi.vbp:valuebox {
                                    steps = { 0.01, 0.1 },
                                    min = 0,
                                    max = 1,
                                    bind = preferences.rootKeyShadingAmount,
                                    tostring = function(v)
                                        return string.format("%.2f", v)
                                    end,
                                    tonumber = function(v)
                                        return tonumber(v)
                                    end
                                },
                            },
                            auxiliaryUi.vbp:horizontal_aligner {
                                mode = "justify",
                                auxiliaryUi.vbp:text {
                                    text = "Shading amount for folded octaves:",
                                },
                                auxiliaryUi.vbp:valuebox {
                                    steps = { 0.01, 0.1 },
                                    min = 0,
                                    max = 1,
                                    bind = preferences.foldOctaveShadingAmount,
                                    tostring = function(v)
                                        return string.format("%.2f", v)
                                    end,
                                    tonumber = function(v)
                                        return tonumber(v)
                                    end
                                },
                            },
                            auxiliaryUi.vbp:horizontal_aligner {
                                mode = "justify",
                                auxiliaryUi.vbp:text {
                                    text = "Emboss effect amount:",
                                },
                                auxiliaryUi.vbp:valuebox {
                                    steps = { 0.01, 0.1 },
                                    min = 0,
                                    max = 1,
                                    bind = preferences.gridEmbossEffectAmount,
                                    tostring = function(v)
                                        return string.format("%.2f", v)
                                    end,
                                    tonumber = function(v)
                                        return tonumber(v)
                                    end
                                },
                            },
                            auxiliaryUi.vbp:horizontal_aligner {
                                mode = "justify",
                                auxiliaryUi.vbp:text {
                                    text = "Highlighting amount of non pentatonic keys:",
                                },
                                auxiliaryUi.vbp:valuebox {
                                    steps = { 0.01, 0.1 },
                                    min = 0,
                                    max = 1,
                                    bind = preferences.outOfPentatonicScaleHighlightingAmount,
                                    tostring = function(v)
                                        return string.format("%.2f", v)
                                    end,
                                    tonumber = function(v)
                                        return tonumber(v)
                                    end
                                },
                            },
                            auxiliaryUi.vbp:horizontal_aligner {
                                mode = "justify",
                                auxiliaryUi.vbp:text {
                                    text = "Base hue shift value (degree):",
                                },
                                auxiliaryUi.vbp:valuebox {
                                    min = 0,
                                    max = 360,
                                    bind = preferences.noteColorShiftDegree,
                                    tostring = function(v)
                                        return string.format("%i°", v)
                                    end,
                                    tonumber = function(v)
                                        return tonumber(v)
                                    end
                                },
                            },
                            auxiliaryUi.vbp:row {
                                auxiliaryUi.vbp:checkbox {
                                    bind = preferences.applyVelocityColorShading
                                },
                                auxiliaryUi.vbp:text {
                                    text = "Shading note color according to velocity",
                                },
                            },
                            auxiliaryUi.vbp:horizontal_aligner {
                                mode = "justify",
                                auxiliaryUi.vbp:text {
                                    text = "Shading mode type:",
                                },
                                auxiliaryUi.vbp:popup {
                                    width = 110,
                                    items = {
                                        "Shading",
                                        "Alpha blending",
                                    },
                                    bind = preferences.shadingType,
                                },
                            },
                            auxiliaryUi.vbp:horizontal_aligner {
                                mode = "justify",
                                auxiliaryUi.vbp:text {
                                    text = "Shading / alpha blending amount:",
                                },
                                auxiliaryUi.vbp:valuebox {
                                    steps = { 0.01, 0.1 },
                                    min = 0,
                                    max = 1,
                                    bind = preferences.velocityColorShadingAmount,
                                    tostring = function(v)
                                        return string.format("%.2f", v)
                                    end,
                                    tonumber = function(v)
                                        return tonumber(v)
                                    end
                                },
                            },
                            auxiliaryUi.vbp:horizontal_aligner {
                                mode = "justify",
                                auxiliaryUi.vbp:text {
                                    text = "Highlighting amount:",
                                },
                                auxiliaryUi.vbp:valuebox {
                                    steps = { 0.01, 0.1 },
                                    min = 0,
                                    max = 1,
                                    bind = preferences.rowHighlightingAmount,
                                    tostring = function(v)
                                        return string.format("%.2f", v)
                                    end,
                                    tonumber = function(v)
                                        return tonumber(v)
                                    end
                                },
                            },
                            auxiliaryUi.vbp:row {
                                auxiliaryUi.vbp:checkbox {
                                    id = "show_note_lane",
                                    value = preferences.showNoteLane.value,
                                    notifier = function(value) modules.noteLane.setVisible(value) end,
                                },
                                auxiliaryUi.vbp:text {text = "Show note velocity and pan"},
                            },
                            auxiliaryUi.vbp:space {
                                height = 8,
                            },
                            auxiliaryUi.vbp:text {
                                text = "Scale and virtual piano keyboard",
                                width = "100%",
                                font = "bold",
                                style = "strong",
                                align = "center",
                            },
                            auxiliaryUi.vbp:horizontal_aligner {
                                mode = "justify",
                                auxiliaryUi.vbp:text {
                                    text = "Scale highlighting:",
                                },
                                scaleDialog.methodSwitch(216),
                            },
                            auxiliaryUi.vbp:horizontal_aligner {
                                mode = "justify",
                                auxiliaryUi.vbp:text {
                                    text = "Scale:",
                                },
                                scaleDialog.scaleSelector("prefs_manual_scale", 140, "preferencesObj"),
                            },
                            auxiliaryUi.vbp:horizontal_aligner {
                                mode = "justify",
                                auxiliaryUi.vbp:text {
                                    text = "Key for selected scale:",
                                    width = "50%"
                                },
                                scaleDialog.rootSelector("popup", "prefs_scale_root"),
                            },
                            auxiliaryUi.vbp:horizontal_aligner {
                                mode = "justify",
                                auxiliaryUi.vbp:text {
                                    text = "Keyboard style:",
                                    width = "50%"
                                },
                                auxiliaryUi.vbp:popup {
                                    items = {
                                        "Flat",
                                        "List",
                                    },
                                    bind = preferences.keyboardStyle,
                                },
                            },
                            auxiliaryUi.vbp:horizontal_aligner {
                                mode = "justify",
                                auxiliaryUi.vbp:text {
                                    text = "Key labels:",
                                    width = "50%"
                                },
                                auxiliaryUi.vbp:popup {
                                    items = {
                                        "None",
                                        "Root notes",
                                        "In scale",
                                        "All notes",
                                    },
                                    bind = preferences.keyLabels,
                                },
                            },
                        },
                        auxiliaryUi.vbp:column {
                            style = "group",
                            margin = 5,
                            spacing = 4,
                            auxiliaryUi.vbp:text {
                                text = "Color Settings",
                                width = "100%",
                                font = "bold",
                                style = "strong",
                                align = "center",
                            },
                            auxiliaryUi.vbp:horizontal_aligner {
                                mode = "justify",
                                auxiliaryUi.vbp:text {
                                    text = "Use track color for:",
                                    width = "50%"
                                },
                                auxiliaryUi.vbp:popup {
                                    width = "50%",
                                    items = {
                                        "Nothing",
                                        "Note highlighting",
                                        "Note color",
                                    },
                                    bind = preferences.useTrackColorFor,
                                },
                            },
                            auxiliaryUi.vbp:horizontal_aligner {
                                mode = "justify",
                                auxiliaryUi.vbp:text {
                                    text = "Base grid:",
                                },
                                auxiliaryUi.vbp:row {
                                    auxiliaryUi.vbp:textfield {
                                        id = "colorBaseGridColorField",
                                        bind = preferences.colorBaseGridColor,
                                        notifier = function()
                                            colors.initColors()
                                            auxiliaryUi.vbwp.colorBaseGridColor.color = colors.colorBaseGridColor
                                            auxiliaryUi.vbwp.colorBaseGridColorField.value = colors.convertColorValueToString(
                                                colors.colorBaseGridColor)
                                        end
                                    },
                                    auxiliaryUi.vbp:button {
                                        id = "colorBaseGridColor",
                                        color = colors.colorBaseGridColor,
                                    }, },
                            },
                            auxiliaryUi.vbp:horizontal_aligner {
                                mode = "justify",
                                auxiliaryUi.vbp:text {
                                    text = "Note:",
                                },
                                auxiliaryUi.vbp:row {
                                    auxiliaryUi.vbp:textfield {
                                        id = "colorNoteField",
                                        bind = preferences.colorNote,
                                        notifier = function()
                                            colors.initColors()
                                            auxiliaryUi.vbwp.colorNote.color = colors.colorNote
                                            auxiliaryUi.vbwp.colorNoteField.value = colors.convertColorValueToString(colors.colorNote)
                                        end
                                    },
                                    auxiliaryUi.vbp:button {
                                        id = "colorNote",
                                        color = colors.colorNote,
                                    }, },
                            },
                            auxiliaryUi.vbp:horizontal_aligner {
                                mode = "justify",
                                auxiliaryUi.vbp:text {
                                    text = "Highlighting note:",
                                },
                                auxiliaryUi.vbp:row {
                                    auxiliaryUi.vbp:textfield {
                                        id = "colorNoteHighlightField",
                                        bind = preferences.colorNoteHighlight,
                                        notifier = function()
                                            colors.initColors()
                                            auxiliaryUi.vbwp.colorNoteHighlight.color = colors.colorNoteHighlight
                                            auxiliaryUi.vbwp.colorNoteHighlightField.value = colors.convertColorValueToString(
                                                colors.colorNoteHighlight)
                                        end
                                    },
                                    auxiliaryUi.vbp:button {
                                        id = "colorNoteHighlight",
                                        color = colors.colorNoteHighlight,
                                    }, },
                            },
                            auxiliaryUi.vbp:horizontal_aligner {
                                mode = "justify",
                                auxiliaryUi.vbp:text {
                                    text = "Highlighting note 2:",
                                },
                                auxiliaryUi.vbp:row {
                                    auxiliaryUi.vbp:textfield {
                                        id = "colorNoteHighlight2Field",
                                        bind = preferences.colorNoteHighlight2,
                                        notifier = function()
                                            colors.initColors()
                                            auxiliaryUi.vbwp.colorNoteHighlight2.color = colors.colorNoteHighlight2
                                            auxiliaryUi.vbwp.colorNoteHighlight2Field.value = colors.convertColorValueToString(
                                                colors.colorNoteHighlight2)
                                        end
                                    },
                                    auxiliaryUi.vbp:button {
                                        id = "colorNoteHighlight2",
                                        color = colors.colorNoteHighlight2,
                                    }, },
                            },
                            auxiliaryUi.vbp:horizontal_aligner {
                                mode = "justify",
                                auxiliaryUi.vbp:text {
                                    text = "Muted note:",
                                },
                                auxiliaryUi.vbp:row {
                                    auxiliaryUi.vbp:textfield {
                                        id = "colorNoteMutedField",
                                        bind = preferences.colorNoteMuted,
                                        notifier = function()
                                            colors.initColors()
                                            auxiliaryUi.vbwp.colorNoteMuted.color = colors.colorNoteMuted
                                            auxiliaryUi.vbwp.colorNoteMutedField.value = colors.convertColorValueToString(colors.colorNoteMuted)
                                        end
                                    },
                                    auxiliaryUi.vbp:button {
                                        id = "colorNoteMuted",
                                        color = colors.colorNoteMuted,
                                    }, },
                            },
                            auxiliaryUi.vbp:horizontal_aligner {
                                mode = "justify",
                                auxiliaryUi.vbp:text {
                                    text = "Selected note:",
                                },
                                auxiliaryUi.vbp:row {
                                    auxiliaryUi.vbp:textfield {
                                        id = "colorNoteSelectedField",
                                        bind = preferences.colorNoteSelected,
                                        notifier = function()
                                            colors.initColors()
                                            auxiliaryUi.vbwp.colorNoteSelected.color = colors.colorNoteSelected
                                            auxiliaryUi.vbwp.colorNoteSelectedField.value = colors.convertColorValueToString(colors.colorNoteSelected)
                                        end
                                    },
                                    auxiliaryUi.vbp:button {
                                        id = "colorNoteSelected",
                                        color = colors.colorNoteSelected,
                                    }, },
                            },
                            auxiliaryUi.vbp:horizontal_aligner {
                                mode = "justify",
                                auxiliaryUi.vbp:text {
                                    text = "Step on / Active btn:",
                                },
                                auxiliaryUi.vbp:row {
                                    auxiliaryUi.vbp:textfield {
                                        id = "colorStepOnField",
                                        bind = preferences.colorStepOn,
                                        notifier = function()
                                            colors.initColors()
                                            auxiliaryUi.vbwp.colorStepOn.color = colors.colorStepOn
                                            auxiliaryUi.vbwp.colorStepOnField.value = colors.convertColorValueToString(colors.colorStepOn)
                                        end
                                    },
                                    auxiliaryUi.vbp:button {
                                        id = "colorStepOn",
                                        color = colors.colorStepOn,
                                    }, },
                            },
                            auxiliaryUi.vbp:horizontal_aligner {
                                mode = "justify",
                                auxiliaryUi.vbp:text {
                                    text = "Step off:",
                                },
                                auxiliaryUi.vbp:row {
                                    auxiliaryUi.vbp:textfield {
                                        id = "colorStepOffField",
                                        bind = preferences.colorStepOff,
                                        notifier = function()
                                            colors.initColors()
                                            auxiliaryUi.vbwp.colorStepOff.color = colors.colorStepOff
                                            auxiliaryUi.vbwp.colorStepOffField.value = colors.convertColorValueToString(colors.colorStepOff)
                                        end
                                    },
                                    auxiliaryUi.vbp:button {
                                        id = "colorStepOff",
                                        color = colors.colorStepOff,
                                    }, },
                            },
                            auxiliaryUi.vbp:horizontal_aligner {
                                mode = "justify",
                                auxiliaryUi.vbp:text {
                                    text = "Keyboard list:",
                                },
                                auxiliaryUi.vbp:row {
                                    auxiliaryUi.vbp:textfield {
                                        id = "colorListField",
                                        bind = preferences.colorList,
                                        notifier = function()
                                            colors.initColors()
                                            auxiliaryUi.vbwp.colorList.color = colors.colorList
                                            auxiliaryUi.vbwp.colorListField.value = colors.convertColorValueToString(colors.colorList)
                                        end
                                    },
                                    auxiliaryUi.vbp:button {
                                        id = "colorList",
                                        color = colors.colorList,
                                    }, },
                            },
                            auxiliaryUi.vbp:horizontal_aligner {
                                mode = "justify",
                                auxiliaryUi.vbp:text {
                                    text = "Keyboard white key:",
                                },
                                auxiliaryUi.vbp:row {
                                    auxiliaryUi.vbp:textfield {
                                        id = "colorKeyWhiteField",
                                        bind = preferences.colorKeyWhite,
                                        notifier = function()
                                            colors.initColors()
                                            auxiliaryUi.vbwp.colorKeyWhite.color = colors.colorKeyWhite
                                            auxiliaryUi.vbwp.colorKeyWhiteField.value = colors.convertColorValueToString(colors.colorKeyWhite)
                                        end
                                    },
                                    auxiliaryUi.vbp:button {
                                        id = "colorKeyWhite",
                                        color = colors.colorKeyWhite,
                                    }, },
                            },
                            auxiliaryUi.vbp:horizontal_aligner {
                                mode = "justify",
                                auxiliaryUi.vbp:text {
                                    text = "Keyboard black key:",
                                },
                                auxiliaryUi.vbp:row {
                                    auxiliaryUi.vbp:textfield {
                                        id = "colorKeyBlackField",
                                        bind = preferences.colorKeyBlack,
                                        notifier = function()
                                            colors.initColors()
                                            auxiliaryUi.vbwp.colorKeyBlack.color = colors.colorKeyBlack
                                            auxiliaryUi.vbwp.colorKeyBlackField.value = colors.convertColorValueToString(colors.colorKeyBlack)
                                        end
                                    },
                                    auxiliaryUi.vbp:button {
                                        id = "colorKeyBlack",
                                        color = colors.colorKeyBlack,
                                    }, },
                            },
                            auxiliaryUi.vbp:horizontal_aligner {
                                mode = "justify",
                                auxiliaryUi.vbp:text {
                                    text = "Vol button:",
                                },
                                auxiliaryUi.vbp:row {
                                    auxiliaryUi.vbp:textfield {
                                        id = "colorVelocityField",
                                        bind = preferences.colorVelocity,
                                        notifier = function()
                                            colors.initColors()
                                            auxiliaryUi.vbwp.colorVelocity.color = colors.colorVelocity
                                            auxiliaryUi.vbwp.colorVelocityField.value = colors.convertColorValueToString(colors.colorVelocity)
                                        end
                                    },
                                    auxiliaryUi.vbp:button {
                                        id = "colorVelocity",
                                        color = colors.colorVelocity,
                                    }, },
                            },
                            auxiliaryUi.vbp:horizontal_aligner {
                                mode = "justify",
                                auxiliaryUi.vbp:text {
                                    text = "Pan button:",
                                },
                                auxiliaryUi.vbp:row {
                                    auxiliaryUi.vbp:textfield {
                                        id = "colorPanField",
                                        bind = preferences.colorPan,
                                        notifier = function()
                                            colors.initColors()
                                            auxiliaryUi.vbwp.colorPan.color = colors.colorPan
                                            auxiliaryUi.vbwp.colorPanField.value = colors.convertColorValueToString(colors.colorPan)
                                        end
                                    },
                                    auxiliaryUi.vbp:button {
                                        id = "colorPan",
                                        color = colors.colorPan,
                                    }, },
                            },
                            auxiliaryUi.vbp:horizontal_aligner {
                                mode = "justify",
                                auxiliaryUi.vbp:text {
                                    text = "Dly button:",
                                },
                                auxiliaryUi.vbp:row {
                                    auxiliaryUi.vbp:textfield {
                                        id = "colorDelayField",
                                        bind = preferences.colorDelay,
                                        notifier = function()
                                            colors.initColors()
                                            auxiliaryUi.vbwp.colorDelay.color = colors.colorDelay
                                            auxiliaryUi.vbwp.colorDelayField.value = colors.convertColorValueToString(colors.colorDelay)
                                        end
                                    },
                                    auxiliaryUi.vbp:button {
                                        id = "colorDelay",
                                        color = colors.colorDelay,
                                    }, },
                            },
                            auxiliaryUi.vbp:horizontal_aligner {
                                mode = "justify",
                                auxiliaryUi.vbp:text {
                                    text = "Loop selection:",
                                },
                                auxiliaryUi.vbp:row {
                                    auxiliaryUi.vbp:textfield {
                                        id = "colorLoopSelectionField",
                                        bind = preferences.colorLoopSelection,
                                        notifier = function()
                                            colors.initColors()
                                            auxiliaryUi.vbwp.colorLoopSelection.color = colors.colorLoopSelection
                                            auxiliaryUi.vbwp.colorLoopSelectionField.value = colors.convertColorValueToString(
                                                colors.colorLoopSelection)
                                        end
                                    },
                                    auxiliaryUi.vbp:button {
                                        id = "colorLoopSelection",
                                        color = colors.colorLoopSelection,
                                    }, },
                            },
                            auxiliaryUi.vbp:horizontal_aligner {
                                mode = "justify",
                                auxiliaryUi.vbp:text {
                                    text = "Timeline even font stlye:",
                                    width = "60%"
                                },
                                auxiliaryUi.vbp:popup {
                                    width = "40%",
                                    items = {
                                        "normal",
                                        "strong",
                                        "disabled",
                                    },
                                    bind = preferences.timelineEven,
                                    notifier = function()
                                        session.refreshStates.refreshTimeline = true
                                    end
                                },
                            },
                            auxiliaryUi.vbp:horizontal_aligner {
                                mode = "justify",
                                auxiliaryUi.vbp:text {
                                    text = "Timeline odd font stlye:",
                                    width = "60%"
                                },
                                auxiliaryUi.vbp:popup {
                                    width = "40%",
                                    items = {
                                        "normal",
                                        "strong",
                                        "disabled",
                                    },
                                    bind = preferences.timelineOdd,
                                    notifier = function()
                                        session.refreshStates.refreshTimeline = true
                                    end
                                },
                            },
                            auxiliaryUi.vbp:text {
                                text = "IMPORTANT: Please note that color #000000\n" ..
                                    "will use the default control theme color. It's a\n" ..
                                    "Renoise Viewbuilder restriction, which can't be\n" .. "changed, yet."
                            },
                        },
                        auxiliaryUi.vbp:column {
                            style = "group",
                            margin = 5,
                            spacing = 4,
                            auxiliaryUi.vbp:text {
                                text = "Note playback and preview",
                                width = "100%",
                                font = "bold",
                                style = "strong",
                                align = "center",
                            },
                            auxiliaryUi.vbp:row {
                                auxiliaryUi.vbp:checkbox {
                                    bind = preferences.notePreview
                                },
                                auxiliaryUi.vbp:text {
                                    text = "Enable note preview",
                                },
                            },
                            auxiliaryUi.vbp:row {
                                auxiliaryUi.vbp:checkbox {
                                    bind = preferences.noNotePreviewDuringSongPlayback,
                                },
                                auxiliaryUi.vbp:text {
                                    text = "Mute edit previews during song playback",
                                },
                            },
                            auxiliaryUi.vbp:row {
                                auxiliaryUi.vbp:checkbox {
                                    bind = preferences.restrictNotesToScale
                                },
                                auxiliaryUi.vbp:text {
                                    text = "Restrict notes to scale (computer keyboard and midi)",
                                },
                            },
                            auxiliaryUi.vbp:row {
                                auxiliaryUi.vbp:checkbox {
                                    bind = preferences.phraseNotePreview,
                                },
                                auxiliaryUi.vbp:text {
                                    text = "Enable note preview in phrases",
                                },
                            },
                            auxiliaryUi.vbp:horizontal_aligner {
                                mode = "justify",
                                auxiliaryUi.vbp:text {
                                    text = "Note preview polyphony:",
                                },
                                auxiliaryUi.vbp:valuebox {
                                    steps = { 1, 2 },
                                    min = 1,
                                    max = 32,
                                    bind = preferences.previewPolyphony,
                                },
                            },
                            auxiliaryUi.vbp:row {
                                auxiliaryUi.vbp:checkbox {
                                    bind = preferences.limitPreviewBySelectionSize,
                                },
                                auxiliaryUi.vbp:text {
                                    text = "Reduce preview polyphony to selection size",
                                },
                            },
                            auxiliaryUi.vbp:horizontal_aligner {
                                mode = "justify",
                                auxiliaryUi.vbp:text {
                                    text = "Note preview length (ms):",
                                },
                                auxiliaryUi.vbp:valuebox {
                                    steps = { 1, 2 },
                                    min = 50,
                                    max = 2000,
                                    bind = preferences.triggerTime,
                                },
                            },
                            auxiliaryUi.vbp:space {
                                height = 8,
                            },
                            auxiliaryUi.vbp:text {
                                text = "Workflow",
                                width = "100%",
                                font = "bold",
                                style = "strong",
                                align = "center",
                            },
                            auxiliaryUi.vbp:horizontal_aligner {
                                mode = "justify",
                                auxiliaryUi.vbp:text {
                                    text = "Note length display:",
                                    width = "50%",
                                },
                                auxiliaryUi.vbp:popup {
                                    width = "50%",
                                    items = {"Lines", "Note values"},
                                    bind = preferences.noteLengthDisplay,
                                },
                            },
                            auxiliaryUi.vbp:horizontal_aligner {
                                mode = "justify",
                                auxiliaryUi.vbp:text {
                                    text = "Sort new notes by:",
                                    width = "50%"
                                },
                                auxiliaryUi.vbp:popup {
                                    width = "50%",
                                    items = {
                                        "None",
                                        "Force first available column",
                                        "Per note pitch ascending"
                                    },
                                    bind = preferences.sortNewNotesMode,
                                },
                            },
                            auxiliaryUi.vbp:row {
                                auxiliaryUi.vbp:checkbox {
                                    bind = preferences.forceSelectMode,
                                },
                                auxiliaryUi.vbp:text {
                                    text = "Enable select mode by default",
                                },
                            },
                            auxiliaryUi.vbp:row {
                                auxiliaryUi.vbp:checkbox {
                                    bind = preferences.enableInvisibleLasso,
                                },
                                auxiliaryUi.vbp:text {
                                    text = "Enable Invisible Lasso selection",
                                },
                            },
                            auxiliaryUi.vbp:horizontal_aligner {
                                width = "100%",
                                mode = "justify",
                                auxiliaryUi.vbp:text {text = "Drag after drawing notes:", width = "50%"},
                                auxiliaryUi.vbp:popup {
                                    width = "50%", items = {"Resize", "Move"}, bind = preferences.dragNewNoteMode,
                                    tooltip = "Choose how the current drag edits newly drawn notes in Pen and Chord modes",
                                },
                            },
                            auxiliaryUi.vbp:row {
                                auxiliaryUi.vbp:checkbox {
                                    bind = preferences.resetNoteSizeOnNoteDraw,
                                },
                                auxiliaryUi.vbp:text {
                                    text = "Reset note size when note drawing",
                                },
                            },
                            auxiliaryUi.vbp:row {
                                auxiliaryUi.vbp:checkbox {bind = preferences.resizeNotesFromLeftEdge},
                                auxiliaryUi.vbp:text {text = "Resize notes from the left edge"},
                            },
                            auxiliaryUi.vbp:row {
                                auxiliaryUi.vbp:checkbox {
                                    bind = preferences.setVelocityWhenDrawingNotes,
                                },
                                auxiliaryUi.vbp:text {
                                    text = "Set velocity when drawing notes",
                                },
                            },
                            auxiliaryUi.vbp:row {
                                auxiliaryUi.vbp:checkbox {
                                    bind = preferences.pauseFollowPlayerWhileEditing,
                                },
                                auxiliaryUi.vbp:text {
                                    text = "Pause player follow while editing",
                                },
                            },
                            auxiliaryUi.vbp:row {
                                auxiliaryUi.vbp:checkbox {
                                    bind = preferences.setVelPanDlyLenFromLastNote,
                                },
                                auxiliaryUi.vbp:text {
                                    text = "Set vel, pan, dly and len from last drawn note or selection",
                                },
                            },
                            auxiliaryUi.vbp:row {
                                auxiliaryUi.vbp:checkbox {
                                    bind = preferences.resetVolPanDlyControlOnClick,
                                },
                                auxiliaryUi.vbp:text {
                                    text = "Reset vol, pan and dly on grid click, when nothing is selected",
                                },
                            },
                            auxiliaryUi.vbp:row {
                                auxiliaryUi.vbp:checkbox {
                                    bind = preferences.setComputerKeyboardVelocity,
                                },
                                auxiliaryUi.vbp:text {
                                    text = "Set preview velocity also to Renoise computer keyboard velocity",
                                },
                            },
                            auxiliaryUi.vbp:row {
                                auxiliaryUi.vbp:checkbox {
                                    bind = preferences.followPlayCursor,
                                },
                                auxiliaryUi.vbp:text {
                                    text = "Follow play cursor, when enabled in Renoise",
                                },
                            },
                            auxiliaryUi.vbp:row {
                                auxiliaryUi.vbp:checkbox {
                                    bind = preferences.setEditPosToSelectedNote,
                                },
                                auxiliaryUi.vbp:text {
                                    text = "Edit position follows note selection",
                                },
                            },
                            auxiliaryUi.vbp:row {
                                auxiliaryUi.vbp:checkbox {
                                    bind = preferences.centerViewOnOpen,
                                },
                                auxiliaryUi.vbp:text {
                                    text = "Center piano roll when opening based on pattern notes",
                                },
                            },
                            auxiliaryUi.vbp:row {
                                auxiliaryUi.vbp:checkbox {
                                    bind = preferences.addNoteColumnsIfNeeded,
                                },
                                auxiliaryUi.vbp:text {
                                    text = "Automatically add or remove note columns, when needed",
                                },
                            },
                            auxiliaryUi.vbp:row {
                                auxiliaryUi.vbp:checkbox {
                                    bind = preferences.addNoteOffToEmptyNoteColumns,
                                },
                                auxiliaryUi.vbp:text {
                                    text = "Automatically add Note-Off in empty note columns",
                                },
                            },
                            auxiliaryUi.vbp:row {
                                auxiliaryUi.vbp:checkbox {
                                    bind = preferences.autoEnableDelayWhenNeeded,
                                },
                                auxiliaryUi.vbp:text {
                                    text = "Automatically enable delay column, when needed",
                                },
                            },
                            auxiliaryUi.vbp:row {
                                auxiliaryUi.vbp:checkbox {
                                    bind = preferences.setLastEditedTrackAsGhost,
                                },
                                auxiliaryUi.vbp:text {
                                    text = "Automatically set the last edited track as ghost track",
                                },
                            },
                        },
                        auxiliaryUi.vbp:column {
                            style = "group",
                            margin = 5,
                            spacing = 4,
                            auxiliaryUi.vbp:text {
                                text = "Keyboard",
                                width = "100%",
                                font = "bold",
                                style = "strong",
                                align = "center",
                            },
                            auxiliaryUi.vbp:row {
                                auxiliaryUi.vbp:checkbox {
                                    bind = preferences.azertyMode,
                                },
                                auxiliaryUi.vbp:text {
                                    text = "Enable AZERTY keyboard mode",
                                },
                            },
                            auxiliaryUi.vbp:row {
                                auxiliaryUi.vbp:checkbox {
                                    bind = preferences.swapCtrlAlt,
                                },
                                auxiliaryUi.vbp:text {
                                    text = "Swap left ctrl and alt key",
                                },
                            },
                            auxiliaryUi.vbp:row {
                                auxiliaryUi.vbp:checkbox {
                                    bind = preferences.disableAltClickNoteRemove,
                                },
                                auxiliaryUi.vbp:text {
                                    text = "Disable alt key click note remove",
                                },
                            },
                            auxiliaryUi.vbp:row {
                                auxiliaryUi.vbp:checkbox {
                                    bind = preferences.disableKeyHandler,
                                },
                                auxiliaryUi.vbp:text {
                                    text = "Disable all keyboard shortcuts",
                                },
                            },
                            auxiliaryUi.vbp:row {
                                auxiliaryUi.vbp:checkbox {
                                    bind = preferences.enableKeyInfo,
                                },
                                auxiliaryUi.vbp:text {
                                    text = "Show current pressed keyboard keys in the status bar",
                                },
                            },
                            auxiliaryUi.vbp:horizontal_aligner {
                                mode = "justify",
                                auxiliaryUi.vbp:text {
                                    text = "Max display time of status bar text (s):",
                                },
                                auxiliaryUi.vbp:valuebox {
                                    steps = { 1, 2 },
                                    min = 1,
                                    max = 10,
                                    bind = preferences.keyInfoTime,
                                    tostring = function(v)
                                        return string.format("%i", v)
                                    end,
                                    tonumber = function(v)
                                        return tonumber(v)
                                    end
                                },
                            },
                            auxiliaryUi.vbp:space {
                                height = 8,
                            },
                            auxiliaryUi.vbp:text {
                                text = "Mouse",
                                width = "100%",
                                font = "bold",
                                style = "strong",
                                align = "center",
                            },
                            auxiliaryUi.vbp:horizontal_aligner {
                                mode = "justify",
                                auxiliaryUi.vbp:text {
                                    text = "Scroll wheel speed (lines):",
                                },
                                auxiliaryUi.vbp:valuebox {
                                    steps = { 1, 2 },
                                    min = 1,
                                    max = 6,
                                    bind = preferences.scrollWheelSpeed,
                                    tostring = function(v)
                                        return string.format("%i", v)
                                    end,
                                    tonumber = function(v)
                                        return tonumber(v)
                                    end
                                },
                            },
                            auxiliaryUi.vbp:horizontal_aligner {
                                mode = "justify",
                                auxiliaryUi.vbp:text {
                                    text = "Snap to grid amount for scaling (%):",
                                },
                                auxiliaryUi.vbp:valuebox {
                                    steps = { 1, 2 },
                                    min = 0,
                                    max = 50,
                                    bind = preferences.snapToGridSize,
                                    tostring = function(v)
                                        return string.format("%i", v)
                                    end,
                                    tonumber = function(v)
                                        return tonumber(v)
                                    end
                                },
                            },
                            auxiliaryUi.vbp:space {
                                height = 8,
                            },
                            auxiliaryUi.vbp:text {
                                text = "MIDI In",
                                width = "100%",
                                font = "bold",
                                style = "strong",
                                align = "center",
                            },
                            auxiliaryUi.vbp:row {
                                auxiliaryUi.vbp:checkbox {
                                    bind = preferences.midiIn,
                                },
                                auxiliaryUi.vbp:text {
                                    text = "Enable MIDI In support",
                                },
                            },
                            auxiliaryUi.vbp:horizontal_aligner {
                                mode = "justify",
                                auxiliaryUi.vbp:text {
                                    text = "Input Device:",
                                    width = "50%"
                                },
                                auxiliaryUi.vbp:popup {
                                    id = "midi",
                                    width = "50%",
                                    notifier = function(i)
                                        preferences.midiDevice.value = auxiliaryUi.vbwp.midi.items[i]
                                        --reset midi device, when initialized
                                        if session.midiDevice and session.midiDevice.is_open then
                                            session.midiDevice:close()
                                            session.midiDevice = nil
                                        end
                                    end
                                },
                            },
                            auxiliaryUi.vbp:space {
                                height = 8,
                            },
                            auxiliaryUi.vbp:text {
                                text = "Additional features",
                                width = "100%",
                                font = "bold",
                                style = "strong",
                                align = "center",
                            },
                            auxiliaryUi.vbp:row {
                                auxiliaryUi.vbp:checkbox {
                                    bind = preferences.chordDetection,
                                },
                                auxiliaryUi.vbp:text {
                                    text = "Enable chord detection for playing and selected notes",
                                },
                            },
                            auxiliaryUi.vbp:row {
                                auxiliaryUi.vbp:checkbox {
                                    bind = preferences.mirroringGhostTrack,
                                },
                                auxiliaryUi.vbp:text {
                                    text = "Mirror notes of the current ghost track",
                                },
                            },
                            auxiliaryUi.vbp:row {
                                auxiliaryUi.vbp:checkbox {
                                    bind = preferences.useChordStampingForNotePreview,
                                },
                                auxiliaryUi.vbp:text {
                                    text = "Use chord stamping for mouse, keyboard and MIDI preview",
                                },
                            },
                            auxiliaryUi.vbp:row {
                                auxiliaryUi.vbp:checkbox {
                                    bind = preferences.chordGunPreset,
                                },
                                auxiliaryUi.vbp:text {
                                    text = "Load ChordGun presets for chord stamping",
                                },
                            },
                            auxiliaryUi.vbp:row {
                                auxiliaryUi.vbp:checkbox {
                                    bind = preferences.enableAdditionalSampleToolsContextMenu,
                                },
                                auxiliaryUi.vbp:text {
                                    text = "Show optional editing tools in context menus",
                                },
                            },
                        },
                    }
                },
                auxiliaryUi.vbp:stack {
                    width = "100%",
                    height = auxiliaryUi.vbc.DEFAULT_DIALOG_BUTTON_HEIGHT,

                    auxiliaryUi.vbp:horizontal_aligner {
                        width = "100%",
                        mode = "right",
                        margin = auxiliaryUi.vbc.DEFAULT_DIALOG_MARGIN,

                        auxiliaryUi.vbp:text {
                            text = host.manifest:property("BuildInfo").value
                        }
                    },

                    auxiliaryUi.vbp:horizontal_aligner {
                        width = "100%",
                        mode = "center",
                        margin = auxiliaryUi.vbc.DEFAULT_DIALOG_MARGIN,
                        spacing = auxiliaryUi.vbc.DEFAULT_CONTROL_SPACING * 10,

                        auxiliaryUi.vbp:button {
                            text = "Close",
                            height = auxiliaryUi.vbc.DEFAULT_DIALOG_BUTTON_HEIGHT,
                            width = 100,
                            notifier = function()
                                auxiliaryUi.dialogVars.preferencesObj:close()
                                dialog.restoreFocus()
                            end
                        },
                        auxiliaryUi.vbp:button {
                            text = "Reset to default",
                            height = auxiliaryUi.vbc.DEFAULT_DIALOG_BUTTON_HEIGHT,
                            width = 100,
                            notifier = function()
                                if host.app:show_prompt(
                                        "Reset to default - Simple Pianoroll v" .. host.manifest:property("Version").value,
                                        "Are you sure you want to reset all settings to their default values?",
                                        { "Yes", "No" }
                                    ) == "Yes" then
                                    modules.noteLane.setVisible(defaultPreferences.showNoteLane)
                                    for key in pairs(defaultPreferences) do
                                        if preferences[key] then
                                            preferences[key].value = defaultPreferences[key]
                                        end
                                    end
                                    scaleDialog.refreshControls()
                                    host.app:show_message("All preferences was set to default values.")
                                end
                            end
                        },
                        auxiliaryUi.vbp:button {
                            text = "Help / Feedback",
                            height = auxiliaryUi.vbc.DEFAULT_DIALOG_BUTTON_HEIGHT,
                            width = 100,
                            notifier = function()
                                host.app:open_url(
                                    "https://forum.renoise.com/t/simple-pianoroll-com-duftetools-simplepianoroll-xrnx/63034")
                                auxiliaryUi.dialogVars.preferencesObj:close()
                            end
                        }
                    }
                }
            }
        end
        --refresh midi in list
        auxiliaryUi.vbwp.midi.items = renoise.Midi.available_input_devices()
        --set first midi device as default one
        local found = false
        if #auxiliaryUi.vbwp.midi.items > 0 then
            if preferences.midiDevice.value == "" then
                preferences.midiDevice.value = auxiliaryUi.vbwp.midi.items[1]
            else
                --search for midi device in list and preselect it
                for i = 1, #auxiliaryUi.vbwp.midi.items do
                    if auxiliaryUi.vbwp.midi.items[i] == preferences.midiDevice.value then
                        auxiliaryUi.vbwp.midi.value = i
                        found = true
                        break
                    end
                end
            end
        end
        --add device to the list, when it's still missing
        if not found and preferences.midiDevice.value ~= "" then
            local newList = auxiliaryUi.vbwp.midi.items
            newList[#newList + 1] = preferences.midiDevice.value
            auxiliaryUi.vbwp.midi.items = newList
            auxiliaryUi.vbwp.midi.value = #newList
        end
        auxiliaryUi.vbwp.song_sequence_view.value = preferences.songSequenceView.value and 2 or 1
        auxiliaryUi.vbwp.show_note_lane.value = preferences.showNoteLane.value
        scaleDialog.refreshControls()
        if not auxiliaryUi.dialogVars.preferencesObj or not auxiliaryUi.dialogVars.preferencesObj.visible then
            auxiliaryUi.dialogVars.preferencesObj = host.app:show_custom_dialog(
                "Preferences - " .. "Simple Pianoroll v" .. host.manifest:property("Version").value, auxiliaryUi.dialogVars
                .preferencesContent)
        else
            auxiliaryUi.dialogVars.preferencesObj:show()
        end
        session.refreshStates.refreshAfterPreferencesClose = true
    end
end
