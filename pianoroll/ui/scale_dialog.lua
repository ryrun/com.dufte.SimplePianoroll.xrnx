return function(modules)
    local host = modules.host
    local music = modules.music
    local preferences = modules.settings.preferences
    local scale = modules.scale
    local session = modules.session
    local auxiliaryUi = modules.auxiliaryUi
    local dialog = modules.dialog
    local module = modules.scaleDialog
    local noRoot = {"—"}
    local syncingSelectors = false

    local function refreshScaleButton(button, scaleIndex, active)
        if not button then return end
        button.text = music.manualScaleNames[scaleIndex] .. " ▾"
        button.active = active
    end

    local function refreshSelector(view, value, active, items)
        if not view then return end
        view.active = active
        if items and #view.items ~= #items then view.items = items end
        if value and view.value ~= value then view.value = value end
    end

    function module.refreshControls()
        local views = auxiliaryUi.vbwp
        if not (views.dialog_manual_scale or views.prefs_manual_scale) then return end
        local manual = preferences.scaleHighlightingMethod.value == music.scaleMethods.manual
        local selectedScale, root = scale.displayScale()
        local roots = root and music.notesTable or noRoot
        syncingSelectors = true
        refreshScaleButton(views.dialog_manual_scale, selectedScale, manual)
        refreshScaleButton(views.prefs_manual_scale, selectedScale, manual)
        if views.dialog_no_scale_root then views.dialog_no_scale_root.visible = root == nil end
        if views.dialog_scale_root then
            views.dialog_scale_root.visible = root ~= nil
            refreshSelector(views.dialog_scale_root, root, manual)
        end
        refreshSelector(views.prefs_scale_root, root or 1, manual, roots)
        syncingSelectors = false
        if views.relative_scale then views.relative_scale.active = scale.canSwitchToRelativeScale() end
    end

    function module.selectionChanged()
        module.refreshControls()
        session.refreshStates.updateGridCanvas = true
        session.refreshStates.refreshPianoRollNeeded = true
    end

    function module.methodSwitch(width)
        return auxiliaryUi.vbp:switch {
            width = width,
            items = music.scaleMethodNames,
            bind = preferences.scaleHighlightingMethod,
            notifier = module.selectionChanged,
        }
    end

    function module.scaleMenuEntries(selectedIndex, onSelect)
        local entries, groups = {}, {}
        for index, name in ipairs(music.manualScaleNames) do
            local entry = {
                name = name,
                selected = index == selectedIndex,
                invoke = function()
                    onSelect(index)
                end,
            }
            if index <= 3 then
                if index == 2 then entry.name = "---" .. name end
                entries[#entries + 1] = entry
            else
                local tones = 0
                for _ in pairs(music.scales[index].pitches) do tones = tones + 1 end
                local group = groups[tones] or {}
                groups[tones] = group
                entry.name = string.format("%d-tone Scales:%s", tones, name)
                group[#group + 1] = entry
            end
        end
        for tones = 1, 12 do
            local group = groups[tones]
            if group then
                group[1].name = "---" .. group[1].name
                for _, entry in ipairs(group) do entries[#entries + 1] = entry end
            end
        end
        return entries
    end

    function module.scaleSelector(id, width, dialogKey)
        return auxiliaryUi.vbp:button {
            id = id,
            width = width,
            text = music.manualScaleNames[preferences.manualScale.value] .. " ▾",
            notifier = function()
                if preferences.scaleHighlightingMethod.value ~= music.scaleMethods.manual then return end
                local owner = auxiliaryUi.dialogVars[dialogKey]
                local button = auxiliaryUi.vbwp[id]
                if owner and owner.visible and button.visible then
                    host.app:show_menu(owner, module.scaleMenuEntries(preferences.manualScale.value, function(index)
                        preferences.manualScale.value = index
                        module.selectionChanged()
                    end), button)
                end
            end,
        }
    end

    function module.rootSelector(kind, id, width)
        local preference = preferences.keyForSelectedScale
        return auxiliaryUi.vbp[kind](auxiliaryUi.vbp, {
            id = id,
            width = width,
            items = music.notesTable,
            value = preference.value,
            notifier = function(value)
                if syncingSelectors or preferences.scaleHighlightingMethod.value ~= music.scaleMethods.manual then return end
                preference.value = value
                module.selectionChanged()
            end,
        })
    end

    --setscale window
    function module.showSetScaleDialog()
        if auxiliaryUi.dialogVars.setScaleContent == nil then
            auxiliaryUi.dialogVars.setScaleContent = auxiliaryUi.vbp:column {
                width = 462,
                margin = 5,
                spacing = 8,
                auxiliaryUi.vbp:column {
                    style = "group",
                    width = "100%",
                    margin = 5,
                    spacing = 4,
                    auxiliaryUi.vbp:text {
                        text = "Scale:",
                    },
                    module.scaleSelector("dialog_manual_scale", "100%", "setScaleObj"),
                    auxiliaryUi.vbp:horizontal_aligner {
                        width = "100%",
                        mode = "center",
                        module.methodSwitch(216),
                        auxiliaryUi.vbp:button {
                            id = "relative_scale",
                            text = "Switch to relative major/minor",
                            notifier = function()
                                scale.switchToRelativeScale()
                            end
                        },
                    },
                    auxiliaryUi.vbp:text {
                        text = "Key for selected scale:",
                    },
                    module.rootSelector("switch", "dialog_scale_root", "100%"),
                    auxiliaryUi.vbp:text {
                        id = "dialog_no_scale_root",
                        text = "—",
                        visible = false,
                    },
                },
                auxiliaryUi.vbp:horizontal_aligner {
                    width = "100%",
                    mode = "center",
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
        module.refreshControls()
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
