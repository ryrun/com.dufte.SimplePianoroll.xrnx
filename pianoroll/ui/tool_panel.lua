return function(modules)
    local actions = modules.actions
    local controls = modules.controls
    local dialog = modules.dialog
    local host = modules.host
    local preferences = modules.settings.preferences

    function modules.toolPanel.createToolPanel()
        return dialog.vb:row {
            id = "toolpanel",
            visible = preferences.showToolPanel.value,
            dialog.vb:space {
                width = 2,
            },
            dialog.vb:column {
                style = "panel",
                margin = 4,
                width = 130,
                dialog.vb:text {
                    text = "Tool panel",
                    font = "bold",
                    style = "strong",
                    align = "center",
                    width = "100%",
                },
                dialog.vb:space {
                    height = 4,
                },
                dialog.vb:column {
                    spacing = 16,
                    width = "100%",
                    dialog.vb:column {
                        style = "group",
                        width = "100%",
                        spacing = 2,
                        dialog.vb:text {
                            text = "Renoise",
                            width = "100%",
                            font = "bold",
                            style = "strong",
                            align = "center",
                        },
                        dialog.vb:horizontal_aligner {
                            width = "100%",
                            mode = "justify",
                            dialog.noteControl("button", {
                                text = "↺ Undo",
                                width = "50%",
                                tooltip = "Undo last performed Renoise action ...",
                                notifier = function()
                                    actions.executeToolAction("undo")
                                end,
                            }),
                            dialog.noteControl("button", {
                                text = "↻ Redo",
                                width = "50%",
                                tooltip = "Redo last performed Renoise action ...",
                                notifier = function()
                                    actions.executeToolAction("redo")
                                end,
                            }),
                        },
                    },
                    dialog.vb:column {
                        style = "group",
                        width = "100%",
                        spacing = 2,
                        dialog.vb:text {
                            text = "Piano roll clipboard",
                            width = "100%",
                            font = "bold",
                            style = "strong",
                            align = "center",
                        },
                        dialog.vb:horizontal_aligner {
                            width = "100%",
                            mode = "justify",
                            dialog.noteControl("button", {
                                text = "Cut",
                                width = "33%",
                                tooltip = "Cut all or selected notes ...",
                                notifier = function()
                                    actions.executeToolAction("cut", true)
                                end,
                            }),
                            dialog.noteControl("button", {
                                text = "Copy",
                                width = "33%",
                                tooltip = "Copy all or selected notes ...",
                                notifier = function()
                                    actions.executeToolAction("copy", true)
                                end,
                            }),
                            dialog.noteControl("button", {
                                text = "Paste",
                                width = "33%",
                                tooltip = "Paste notes from piano roll clipboard ...",
                                notifier = function()
                                    actions.executeToolAction("paste")
                                end,
                            }),
                        },
                        dialog.noteControl("button", {
                            text = "Paste with Cur. Inst.",
                            width = "100%",
                            tooltip = "Paste notes from piano roll clipboard with current instrument ...",
                            notifier = function()
                                actions.executeToolAction("paste_with_current_instrument")
                            end,
                        }),
                    },
                    dialog.vb:column {
                        style = "group",
                        width = "100%",
                        spacing = 2,
                        dialog.vb:text {
                            text = "Selection",
                            width = "100%",
                            font = "bold",
                            style = "strong",
                            align = "center",
                        },
                        dialog.vb:horizontal_aligner {
                            width = "100%",
                            mode = "justify",
                            dialog.noteControl("button", {
                                text = "All",
                                width = "50%",
                                tooltip = "Select all notes ...",
                                notifier = function()
                                    actions.executeToolAction("select_all")
                                end,
                            }),
                            dialog.noteControl("button", {
                                text = "None",
                                width = "50%",
                                tooltip = "Deselect all notes ...",
                                notifier = function()
                                    actions.executeToolAction("select_none")
                                end,
                            }),
                        },
                        dialog.noteControl("button", {
                            text = "Invert",
                            width = "100%",
                            tooltip = "Invert note selection ...",
                            notifier = function()
                                actions.executeToolAction("invert_selection")
                            end,
                        }),
                        dialog.vb:horizontal_aligner {
                            width = "100%",
                            mode = "justify",
                            dialog.noteControl("button", {
                                text = "Top",
                                width = "50%",
                                tooltip = "Select all topmost notes ...",
                                notifier = function()
                                    actions.executeToolAction("select_topmost")
                                end,
                            }),
                            dialog.noteControl("button", {
                                text = "Bottom",
                                width = "50%",
                                tooltip = "Select all bottommost notes ...",
                                notifier = function()
                                    actions.executeToolAction("select_bottommost")
                                end,
                            }),
                        },
                        dialog.noteControl("button", {
                            text = "Odd deselect",
                            width = "100%",
                            tooltip = "Deselect odd notes in selection ...",
                            notifier = function()
                                actions.executeToolAction("odddeselect_selection")
                            end,
                        }),
                        dialog.noteControl("button", {
                            text = "Even deselect",
                            width = "100%",
                            tooltip = "Deselect odd notes in selection ...",
                            notifier = function()
                                actions.executeToolAction("evendeselect_selection")
                            end,
                        }),
                        dialog.noteControl("button", {
                            text = "Random deselect",
                            width = "100%",
                            tooltip = "Randomly deselect some of the selected notes ...",
                            notifier = function()
                                actions.executeToolAction("random_deselection")
                            end,
                        }),
                    },
                    dialog.vb:column {
                        style = "group",
                        width = "100%",
                        spacing = 2,
                        dialog.vb:text {
                            text = "Notes",
                            width = "100%",
                            font = "bold",
                            style = "strong",
                            align = "center",
                        },
                        dialog.vb:horizontal_aligner {
                            width = "100%",
                            mode = "justify",
                            dialog.noteControl("button", {
                                text = "-1 Oct",
                                width = "50%",
                                tooltip = "Transpose selected or all notes down one octave ...",
                                notifier = function()
                                    actions.executeToolAction("octdown_selected_notes", true)
                                end,
                            }),
                            dialog.noteControl("button", {
                                text = "+1 Oct",
                                width = "50%",
                                tooltip = "Transpose selected or all notes up one octave ...",
                                notifier = function()
                                    actions.executeToolAction("octup_selected_notes", true)
                                end,
                            }),
                        },
                        dialog.vb:horizontal_aligner {
                            width = "100%",
                            mode = "justify",
                            dialog.noteControl("button", {
                                text = "-1 in Scl",
                                width = "50%",
                                tooltip = "Transpose selected or all notes down one semitone in Scale ...",
                                notifier = function()
                                    actions.executeToolAction("semiinscaledown_selected_notes", true)
                                end,
                            }),
                            dialog.noteControl("button", {
                                text = "+1 in Scl",
                                width = "50%",
                                tooltip = "Transpose selected or all notes up one semitone in Scale ...",
                                notifier = function()
                                    actions.executeToolAction("semiinscaleup_selected_notes", true)
                                end,
                            }),
                        },
                        dialog.vb:horizontal_aligner {
                            width = "100%",
                            mode = "justify",
                            dialog.noteControl("button", {
                                text = "-1 Inv",
                                width = "50%",
                                tooltip = "Apply chord inversion down to selected or all notes ...",
                                notifier = function()
                                    actions.executeToolAction("inversiondown_selected_notes", true)
                                end,
                            }),
                            dialog.noteControl("button", {
                                text = "+1 Inv",
                                width = "50%",
                                tooltip = "Apply chord inversion up to selected or all notes  ...",
                                notifier = function()
                                    actions.executeToolAction("inversionup_selected_notes", true)
                                end,
                            }),
                        },
                        dialog.noteControl("button", {
                            text = "Fit to Scale",
                            width = "100%",
                            tooltip = "Fit selected or all notes to Scale ...",
                            notifier = function()
                                actions.executeToolAction("fittoscale_selected_notes", true)
                            end,
                        }),
                        dialog.vb:horizontal_aligner {
                            width = "100%",
                            mode = "justify",
                            dialog.noteControl("button", {
                                text = "½ Speed",
                                width = "50%",
                                tooltip = "Slow down selected or all notes ...",
                                notifier = function()
                                    actions.executeToolAction("scale_selected_notes", true)
                                end,
                            }),
                            dialog.noteControl("button", {
                                text = "Speed ×2",
                                width = "50%",
                                tooltip = "Speed up selected or all notes ...",
                                notifier = function()
                                    actions.executeToolAction("shrink_selected_notes", true)
                                end,
                            }),
                        },
                        dialog.noteControl("button", {
                            text = "Duplicate",
                            width = "100%",
                            tooltip = "Duplicate selected or all notes ...",
                            notifier = function()
                                actions.executeToolAction("duplicate_selected_notes", true)
                            end,
                        }),
                        dialog.noteControl("button", {
                            text = "Reverse",
                            width = "100%",
                            tooltip = "Reverse selected or all notes ...",
                            notifier = function()
                                actions.executeToolAction("reverse_selected_notes", true)
                            end,
                        }),
                        dialog.noteControl("button", {
                            text = "Pitch flip",
                            width = "100%",
                            tooltip = "Pitch flip selected or all notes ...",
                            notifier = function()
                                actions.executeToolAction("pitchflip_selected_notes", true)
                            end,
                        }),
                        dialog.vb:horizontal_aligner {
                            width = "100%",
                            mode = "justify",
                            dialog.noteControl("button", {
                                text = "Chop",
                                width = "50%",
                                tooltip = "Chop selected or all notes ...",
                                notifier = function()
                                    actions.executeToolAction("chop_selected_notes", true)
                                end,
                            }),
                            dialog.noteControl("button", {
                                text = "Glue",
                                width = "50%",
                                tooltip = "Glue selected or all notes ...",
                                notifier = function()
                                    actions.executeToolAction("glue_selected_notes", true)
                                end,
                            }),
                        },
                        dialog.noteControl("button", {
                            text = "Legato",
                            width = "100%",
                            tooltip = "Legato selected or all notes ...",
                            notifier = function()
                                actions.executeToolAction("legato_selected_notes", true)
                            end,
                        }),
                        dialog.noteControl("button", {
                            text = "Flatten",
                            width = "100%",
                            tooltip = "Flatten selected or all notes ...",
                            notifier = function()
                                actions.executeToolAction("flatten_selected_notes", true)
                            end,
                        }),
                        dialog.noteControl("button", {
                            text = "Monophy",
                            width = "100%",
                            tooltip = "Keep only the topmost notes ...",
                            notifier = function()
                                if actions.executeToolAction("select_topmost") then
                                    actions.executeToolAction("invert_selection")
                                    actions.executeToolAction("delete")
                                end
                            end,
                        }),
                        dialog.noteControl("button", {
                            text = "Histogram",
                            width = "100%",
                            tooltip = "Show histogram tool ...",
                            notifier = function()
                                actions.executeToolAction("histogram", true)
                            end,
                        }),
                    },
                    dialog.vb:column {
                        style = "group",
                        width = "100%",
                        spacing = 2,
                        dialog.vb:text {
                            text = "Quick Arp",
                            width = "100%",
                            font = "bold",
                            style = "strong",
                            align = "center",
                        },
                        dialog.vb:horizontal_aligner {
                            width = "100%",
                            mode = "justify",
                            tooltip = "Arpeggio mode.",
                            dialog.noteControl("popup", {
                                id = "arp_mode",
                                width = "50%",
                                items = {
                                    "Up",
                                    "Down",
                                    "Up-Down",
                                    "Down-Up",
                                    "Piano",
                                    "Random"
                                },
                            }),
                            dialog.noteControl("valuebox", {
                                id = "arp_notelen",
                                tooltip = "Note length for the arp",
                                width = "50%",
                                steps = { 1, 2 },
                                min = 1,
                                max = 512,
                                value = controls.currentNoteLength,
                                tonumber = function(string)
                                    local lpb = host.song.transport.lpb
                                    if string == "bar" then
                                        return lpb * 4
                                    elseif string == "beat" then
                                        return lpb
                                    end
                                    return tonumber(string)
                                end,
                                tostring = function(number)
                                    return tostring(number)
                                end
                            }),
                        },
                        dialog.noteControl("button", {
                            text = "Apply",
                            width = "100%",
                            tooltip = "Create an Arpeggio with the current note length for selected or all notes ...",
                            notifier = function()
                                actions.executeToolAction("arpeggio", true, dialog.vbw.arp_mode.value, dialog.vbw.arp_notelen.value)
                            end,
                        }),
                    },
                },
            }
        }
    end
end
