return function(modules)
    local host = modules.host
    local music = modules.music
    local preferences = modules.settings.preferences
    local scale = modules.scale
    local session = modules.session
    local auxiliaryUi = modules.auxiliaryUi
    local dialog = modules.dialog
    local module = modules.scaleDialog

    --setscale window
    function module.showSetScaleDialog()
        if auxiliaryUi.dialogVars.setScaleContent == nil then
            auxiliaryUi.dialogVars.setScaleContent = auxiliaryUi.vbp:column {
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
                        width = 462,
                        auxiliaryUi.vbp:text {
                            text = "Scale highlighting:",
                        },
                        auxiliaryUi.vbp:switch {
                            width = "100%",
                            items = music.scaleTypes,
                            bind = preferences.scaleHighlightingType,
                            notifier = function()
                                session.refreshStates.updateGridCanvas = true
                                session.refreshStates.refreshPianoRollNeeded = true
                            end
                        },
                        auxiliaryUi.vbp:horizontal_aligner {
                            mode = "center",
                            auxiliaryUi.vbp:button {
                                text = "Switch to relative minor or major key",
                                notifier = function()
                                    scale.switchToRelativeScale()
                                end
                            },
                        },
                        auxiliaryUi.vbp:text {
                            text = "Key for selected scale:",
                        },
                        auxiliaryUi.vbp:switch {
                            width = "100%",
                            items = music.notesTable,
                            bind = preferences.keyForSelectedScale,
                            notifier = function()
                                session.refreshStates.updateGridCanvas = true
                                session.refreshStates.refreshPianoRollNeeded = true
                            end
                        },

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
                            session.refreshStates.updateGridCanvas = true
                            session.refreshStates.refreshPianoRollNeeded = true
                            auxiliaryUi.dialogVars.setScaleObj:close()
                            dialog.restoreFocus()
                        end
                    },
                },
            }
        end
        if not auxiliaryUi.dialogVars.setScaleObj or not auxiliaryUi.dialogVars.setScaleObj.visible then
            auxiliaryUi.dialogVars.setScaleObj = host.app:show_custom_dialog(
                "Scale highlighting - " .. "Simple Pianoroll v" .. host.manifest:property("Version").value,
                auxiliaryUi.dialogVars.setScaleContent, function(_, key)
                    if key.name == "esc" then
                        session.refreshStates.updateGridCanvas = true
                        session.refreshStates.refreshPianoRollNeeded = true
                        auxiliaryUi.dialogVars.setScaleObj:close()
                        dialog.restoreFocus()
                    end
                    return key
                end)
        else
            auxiliaryUi.dialogVars.setScaleObj:show()
        end
    end
end
