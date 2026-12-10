return function(modules)
    local chordStamping = modules.chordStamping
    local host = modules.host
    local music = modules.music
    local preferences = modules.settings.preferences
    local preview = modules.preview
    local session = modules.session
    local auxiliaryUi = modules.auxiliaryUi
    local colors = modules.colors
    local dialog = modules.dialog
    local module = modules.penDialog

    local updatingPresetBank = false

    local function selectPresetBank(bank)
        local views = auxiliaryUi.vbwp
        updatingPresetBank = true
        preferences.chordPainterPresetTbl.value = bank
        views.chordpreset.value = 1
        views.chordpreset.items = (bank == 2 and chordStamping.chordPainterPresets.chordgun
            or chordStamping.chordPainterPresets.inbuild).name
        views.chordpreset.value = bank == 1 and chordStamping.defaultPreset or 1
        updatingPresetBank = false
        chordStamping.setupChordPainter()
    end

    --pen settings window
    function module.showPenSettingsDialog()
        if auxiliaryUi.dialogVars.penSettingsContent == nil then
            auxiliaryUi.dialogVars.penSettingsContent = auxiliaryUi.vbp:column {
                spacing = -8,
                auxiliaryUi.vbp:column {
                    uniform = true,
                    margin = 5,
                    spacing = 5,
                    auxiliaryUi.vbp:column {
                        style = "group",
                        margin = 5,
                        uniform = true,
                        spacing = 4,
                        width = 250,
                        auxiliaryUi.vbp:text {
                            text = "Note drawing",
                            font = "big",
                            style = "strong",
                        },
                        auxiliaryUi.vbp:row {
                            auxiliaryUi.vbp:checkbox {
                                bind = preferences.setVelocityWhenDrawingNotes,
                            },
                            auxiliaryUi.vbp:text {
                                text = "Set velocity when drawing notes",
                            },
                        },
                    },
                    auxiliaryUi.vbp:column {
                        style = "group",
                        margin = 5,
                        uniform = true,
                        spacing = 4,
                        width = 250,
                        auxiliaryUi.vbp:text {
                            text = "Chord stamping",
                            font = "big",
                            style = "strong",
                        },
                        auxiliaryUi.vbp:switch {
                            id = "chordpresettbl",
                            width = 180,
                            value = 1,
                            items = {
                                "Inbuild",
                                "Chordgun",
                            },
                            notifier = selectPresetBank
                        },
                        auxiliaryUi.vbp:horizontal_aligner {
                            mode = "justify",
                            auxiliaryUi.vbp:text {
                                text = "Chord preset:",
                            },
                            auxiliaryUi.vbp:popup {
                                id = "chordpreset",
                                width = 180,
                                items = chordStamping.chordPainterPresets.inbuild.name,
                                value = chordStamping.defaultPreset,
                                notifier = function()
                                    if not updatingPresetBank then chordStamping.setupChordPainter() end
                                end
                            },
                        },
                        auxiliaryUi.vbp:space {
                            height = 8,
                        },
                        auxiliaryUi.vbp:horizontal_aligner {
                            mode = "justify",
                            auxiliaryUi.vbp:text {
                                text = "Chord inversion:",
                            },
                            auxiliaryUi.vbp:valuebox {
                                id = "chrdinvers",
                                width = 60,
                                min = -7,
                                max = 7,
                                value = 0,
                                notifier = function()
                                    chordStamping.setupChordPainter()
                                end
                            },
                        },
                        auxiliaryUi.vbp:space {
                            height = 8,
                        },
                        auxiliaryUi.vbp:horizontal_aligner {
                            mode = "justify",
                            auxiliaryUi.vbp:text {
                                text = "Duplicate chord:",
                            },
                            auxiliaryUi.vbp:row {
                                spacing = -3,
                                auxiliaryUi.vbp:button {
                                    id = "dupchrddown",
                                    text = "-1",
                                    width = 40,
                                    color = { 0, 0, 0 },
                                    notifier = function()
                                        if auxiliaryUi.vbwp.dupchrddown.color[1] == 0 then
                                            auxiliaryUi.vbwp.dupchrddown.color = colors.colorStepOn
                                        else
                                            auxiliaryUi.vbwp.dupchrddown.color = { 0, 0, 0 }
                                        end
                                        chordStamping.setupChordPainter()
                                    end
                                },
                                auxiliaryUi.vbp:button {
                                    text = "None",
                                    width = 40,
                                    notifier = function()
                                        auxiliaryUi.vbwp.dupchrddown.color = { 0, 0, 0 }
                                        auxiliaryUi.vbwp.dupchrdup.color = { 0, 0, 0 }
                                        chordStamping.setupChordPainter()
                                    end
                                },
                                auxiliaryUi.vbp:button {
                                    id = "dupchrdup",
                                    text = "+1",
                                    width = 40,
                                    color = { 0, 0, 0 },
                                    notifier = function()
                                        if auxiliaryUi.vbwp.dupchrdup.color[1] == 0 then
                                            auxiliaryUi.vbwp.dupchrdup.color = colors.colorStepOn
                                        else
                                            auxiliaryUi.vbwp.dupchrdup.color = { 0, 0, 0 }
                                        end
                                        chordStamping.setupChordPainter()
                                    end
                                },
                            },
                        },
                        auxiliaryUi.vbp:space {
                            height = 8,
                        },
                        auxiliaryUi.vbp:horizontal_aligner {
                            mode = "justify",
                            auxiliaryUi.vbp:text {
                                text = "Add octave:",
                            },
                            auxiliaryUi.vbp:row {
                                spacing = -3,
                                auxiliaryUi.vbp:button {
                                    id = "octsub2",
                                    text = "-2",
                                    width = 40,
                                    color = { 0, 0, 0 },
                                    notifier = function()
                                        if auxiliaryUi.vbwp.octsub2.color[1] == 0 then
                                            auxiliaryUi.vbwp.octsub2.color = colors.colorStepOn
                                        else
                                            auxiliaryUi.vbwp.octsub2.color = { 0, 0, 0 }
                                        end
                                        chordStamping.setupChordPainter()
                                    end
                                },
                                auxiliaryUi.vbp:button {
                                    id = "octsub1",
                                    text = "-1",
                                    width = 40,
                                    color = { 0, 0, 0 },
                                    notifier = function()
                                        if auxiliaryUi.vbwp.octsub1.color[1] == 0 then
                                            auxiliaryUi.vbwp.octsub1.color = colors.colorStepOn
                                        else
                                            auxiliaryUi.vbwp.octsub1.color = { 0, 0, 0 }
                                        end
                                        chordStamping.setupChordPainter()
                                    end
                                },
                                auxiliaryUi.vbp:button {
                                    text = "None",
                                    width = 40,
                                    notifier = function()
                                        auxiliaryUi.vbwp.octsub1.color = { 0, 0, 0 }
                                        auxiliaryUi.vbwp.octadd1.color = { 0, 0, 0 }
                                        auxiliaryUi.vbwp.octsub2.color = { 0, 0, 0 }
                                        auxiliaryUi.vbwp.octadd2.color = { 0, 0, 0 }
                                        chordStamping.setupChordPainter()
                                    end
                                },
                                auxiliaryUi.vbp:button {
                                    id = "octadd1",
                                    text = "+1",
                                    width = 40,
                                    color = { 0, 0, 0 },
                                    notifier = function()
                                        if auxiliaryUi.vbwp.octadd1.color[1] == 0 then
                                            auxiliaryUi.vbwp.octadd1.color = colors.colorStepOn
                                        else
                                            auxiliaryUi.vbwp.octadd1.color = { 0, 0, 0 }
                                        end
                                        chordStamping.setupChordPainter()
                                    end
                                },
                                auxiliaryUi.vbp:button {
                                    id = "octadd2",
                                    text = "+2",
                                    width = 40,
                                    color = { 0, 0, 0 },
                                    notifier = function()
                                        if auxiliaryUi.vbwp.octadd2.color[1] == 0 then
                                            auxiliaryUi.vbwp.octadd2.color = colors.colorStepOn
                                        else
                                            auxiliaryUi.vbwp.octadd2.color = { 0, 0, 0 }
                                        end
                                        chordStamping.setupChordPainter()
                                    end
                                },
                            },
                        },
                        auxiliaryUi.vbp:horizontal_aligner {
                            mode = "justify",
                            auxiliaryUi.vbp:text {
                                text = "Add perfect 5th:",
                            },
                            auxiliaryUi.vbp:row {
                                spacing = -3,
                                auxiliaryUi.vbp:button {
                                    id = "p5sub2",
                                    text = "-2",
                                    width = 40,
                                    color = { 0, 0, 0 },
                                    notifier = function()
                                        if auxiliaryUi.vbwp.p5sub2.color[1] == 0 then
                                            auxiliaryUi.vbwp.p5sub2.color = colors.colorStepOn
                                        else
                                            auxiliaryUi.vbwp.p5sub2.color = { 0, 0, 0 }
                                        end
                                        chordStamping.setupChordPainter()
                                    end
                                },
                                auxiliaryUi.vbp:button {
                                    id = "p5sub1",
                                    text = "-1",
                                    width = 40,
                                    color = { 0, 0, 0 },
                                    notifier = function()
                                        if auxiliaryUi.vbwp.p5sub1.color[1] == 0 then
                                            auxiliaryUi.vbwp.p5sub1.color = colors.colorStepOn
                                        else
                                            auxiliaryUi.vbwp.p5sub1.color = { 0, 0, 0 }
                                        end
                                        chordStamping.setupChordPainter()
                                    end
                                },
                                auxiliaryUi.vbp:button {
                                    text = "None",
                                    width = 40,
                                    notifier = function()
                                        auxiliaryUi.vbwp.p5sub1.color = { 0, 0, 0 }
                                        auxiliaryUi.vbwp.p5add1.color = { 0, 0, 0 }
                                        auxiliaryUi.vbwp.p5sub2.color = { 0, 0, 0 }
                                        auxiliaryUi.vbwp.p5add2.color = { 0, 0, 0 }
                                        chordStamping.setupChordPainter()
                                    end
                                },
                                auxiliaryUi.vbp:button {
                                    id = "p5add1",
                                    text = "+1",
                                    width = 40,
                                    color = { 0, 0, 0 },
                                    notifier = function()
                                        if auxiliaryUi.vbwp.p5add1.color[1] == 0 then
                                            auxiliaryUi.vbwp.p5add1.color = colors.colorStepOn
                                        else
                                            auxiliaryUi.vbwp.p5add1.color = { 0, 0, 0 }
                                        end
                                        chordStamping.setupChordPainter()
                                    end
                                },
                                auxiliaryUi.vbp:button {
                                    id = "p5add2",
                                    text = "+2",
                                    width = 40,
                                    color = { 0, 0, 0 },
                                    notifier = function()
                                        if auxiliaryUi.vbwp.p5add2.color[1] == 0 then
                                            auxiliaryUi.vbwp.p5add2.color = colors.colorStepOn
                                        else
                                            auxiliaryUi.vbwp.p5add2.color = { 0, 0, 0 }
                                        end
                                        chordStamping.setupChordPainter()
                                    end
                                },
                            },
                        },
                        auxiliaryUi.vbp:space {
                            height = 8,
                        },
                        auxiliaryUi.vbp:horizontal_aligner {
                            mode = "justify",
                            auxiliaryUi.vbp:text {
                                text = "Set max upper note:",
                            },
                            auxiliaryUi.vbp:valuebox {
                                id = "chordupperlimit",
                                width = 60,
                                min = 11,
                                max = 120,
                                value = chordStamping.chordPainterUpperNoteLimit,
                                tooltip = "Set the maximum allowable note value. Any note\n" ..
                                    "value above this threshold is transposed down.",
                                notifier = function(v)
                                    chordStamping.chordPainterUpperNoteLimit = v
                                end,
                                tostring = function(v)
                                    local text = ""
                                    if v == 120 then
                                        text = "No"
                                    else
                                        text = text .. music.notesTable[(v % 12) + 1]
                                        text = text .. math.floor((v / 12))
                                    end
                                    return text
                                end,
                                tonumber = function(v)
                                    local note, oct
                                    v = string.upper(v)
                                    note, oct = string.match(v, '^([CDEFGAB])([0-9])$')
                                    if not note then
                                        note, oct = string.match(v, '^([CDEFGAB]#)([0-9])$')
                                    end
                                    if note and oct then
                                        v = nil
                                        for i = 1, #music.notesTable do
                                            if music.notesTable[i] == note then
                                                v = i - 1
                                                break
                                            end
                                        end
                                        if v then
                                            v = v + (12 * tonumber(oct))
                                        else
                                            v = 120
                                        end
                                    else
                                        v = 120
                                    end
                                    return tonumber(v)
                                end
                            },
                        },
                        auxiliaryUi.vbp:row {
                            auxiliaryUi.vbp:checkbox {
                                id = "chordinscale",
                                value = chordStamping.chordPainterForceInScale,
                                notifier = function(b)
                                    chordStamping.chordPainterForceInScale = b
                                end
                            },
                            auxiliaryUi.vbp:text {
                                text = "Keep notes in scale",
                            },
                        },
                        auxiliaryUi.vbp:horizontal_aligner {
                            mode = "center",
                            auxiliaryUi.vbp:button {
                                text = "Reset chord stamping settings",
                                height = auxiliaryUi.vbc.DEFAULT_DIALOG_BUTTON_HEIGHT,
                                width = 100,
                                notifier = function()
                                    auxiliaryUi.vbwp.chordinscale.value = true
                                    auxiliaryUi.vbwp.chordupperlimit.value = 120
                                    auxiliaryUi.vbwp.octsub1.color = { 0, 0, 0 }
                                    auxiliaryUi.vbwp.octadd1.color = { 0, 0, 0 }
                                    auxiliaryUi.vbwp.octsub2.color = { 0, 0, 0 }
                                    auxiliaryUi.vbwp.octadd2.color = { 0, 0, 0 }
                                    auxiliaryUi.vbwp.p5sub1.color = { 0, 0, 0 }
                                    auxiliaryUi.vbwp.p5add1.color = { 0, 0, 0 }
                                    auxiliaryUi.vbwp.p5sub2.color = { 0, 0, 0 }
                                    auxiliaryUi.vbwp.p5add2.color = { 0, 0, 0 }
                                    auxiliaryUi.vbwp.dupchrddown.color = { 0, 0, 0 }
                                    auxiliaryUi.vbwp.dupchrdup.color = { 0, 0, 0 }
                                    auxiliaryUi.vbwp.chordpresettbl.value = 1
                                    auxiliaryUi.vbwp.chordpreset.value = chordStamping.defaultPreset
                                    auxiliaryUi.vbwp.chrdinvers.value = 0
                                    chordStamping.setupChordPainter()
                                end
                            },
                            auxiliaryUi.vbp:button {
                                text = "Preview chord",
                                height = auxiliaryUi.vbc.DEFAULT_DIALOG_BUTTON_HEIGHT,
                                pressed = function()
                                    for i = 1, #chordStamping.chordPainter do
                                        preview.triggerNoteOfCurrentInstrument(host.song, 48 + chordStamping.chordPainter[i], true)
                                    end
                                end,
                                released = function()
                                    for i = 1, #chordStamping.chordPainter do
                                        preview.triggerNoteOfCurrentInstrument(host.song, 48 + chordStamping.chordPainter[i], false)
                                    end
                                end
                            }
                        },
                        auxiliaryUi.vbp:text {
                            text = "IMPORTANT: Please note that Renoise has a note column\n" ..
                                "limit of 12. So there is only space for 12 notes per line."
                        },
                        auxiliaryUi.vbp:space {
                            height = 8,
                        },
                        auxiliaryUi.vbp:text {
                            text = "Other settings",
                            font = "big",
                            style = "strong",
                        },
                        auxiliaryUi.vbp:row {
                            auxiliaryUi.vbp:checkbox {
                                bind = preferences.useChordStampingForNotePreview,
                            },
                            auxiliaryUi.vbp:text {
                                text = "Use chord stamping for mouse, keyboard and MIDI preview",
                            },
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
                            session.refreshStates.refreshPianoRollNeeded = true
                            auxiliaryUi.dialogVars.penSettingsObj:close()
                            dialog.restoreFocus()
                        end
                    },
                },
            }
        end
        if not auxiliaryUi.dialogVars.penSettingsObj or not auxiliaryUi.dialogVars.penSettingsObj.visible then
            --cleanup preset table
            chordStamping.chordPainterPresets.chordgun.name = {}
            chordStamping.chordPainterPresets.chordgun.notes = {}
            --check for chordgun chords file
            if preferences.chordGunPreset.value then
                local f = io.open("../com.pandabot.ChordGun.xrnx/chords.lua", "r")
                if f then
                    local chords
                    local luacontent = f:read("*all")
                    f:close()
                    luacontent = loadstring(luacontent .. ";return chords")
                    --load presets
                    chords = luacontent()
                    table.insert(chordStamping.chordPainterPresets.chordgun.name, "None")
                    table.insert(chordStamping.chordPainterPresets.chordgun.notes, { 0 })
                    for i = 1, #chords do
                        local notes = {}
                        table.insert(chordStamping.chordPainterPresets.chordgun.name, "[" .. chords[i].code .. "] " .. chords[i].name)
                        for j = 1, #chords[i].pattern do
                            if chords[i].pattern:sub(j, j) == "1" then
                                table.insert(notes, j - 1)
                            end
                        end
                        table.insert(chordStamping.chordPainterPresets.chordgun.notes, notes)
                    end
                end
            end
            --no chordgun presets? hide
            local bank = auxiliaryUi.vbwp.chordpresettbl
            bank.visible = #chordStamping.chordPainterPresets.chordgun.notes > 1
            local selectedBank = bank.visible and preferences.chordPainterPresetTbl.value or 1
            if bank.value ~= selectedBank then bank.value = selectedBank end
            --
            auxiliaryUi.dialogVars.penSettingsObj = host.app:show_custom_dialog(
                "Pen settings - " .. "Simple Pianoroll v" .. host.manifest:property("Version").value,
                auxiliaryUi.dialogVars.penSettingsContent, function(_, key)
                    if key.name == "esc" then
                        session.refreshStates.refreshPianoRollNeeded = true
                        auxiliaryUi.dialogVars.penSettingsObj:close()
                        dialog.restoreFocus()
                    end
                    return key
                end)
        else
            auxiliaryUi.dialogVars.penSettingsObj:show()
        end
    end
end
