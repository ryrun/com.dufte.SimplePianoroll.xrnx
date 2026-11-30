return function(modules)
    local module = modules.extraTools
    local host = modules.host
    local preferences = modules.settings.preferences
    local fitSampleBeatSync
    local switchVSTFxReference

    --some values to remember for additional tools, prevent upval limit error
    local lastValTools = {
        lastRefValue = 0.04,
        lastBPM = 120,
        lastMode = nil,
        lastGlobalPitch = nil
    }

    function module.registerExtraTools()
        --upgrade filter tool
        host.tool:add_menu_entry {
            name = "Main Menu:Tools:Simple Pianoroll:Tools:Upgrade filters of all instruments ...",
            invoke = function()
                local res = host.app:show_custom_prompt(
                    "Upgrade filters of all instruments - " .. "Simple Pianoroll v" .. host.manifest:property("Version").value,
                    renoise.ViewBuilder():vertical_aligner {
                        renoise.ViewBuilder():space {
                            height = 10,
                        }
                    },
                    { 'Upgrade filters', 'Upgrade filters and enable anti aliasing', 'Cancel' }
                )
                if res ~= '' or res ~= 'Cancel' then
                    for _, i in pairs(renoise.song().instruments) do
                        for _, ms in pairs(i.sample_modulation_sets) do
                            ms:upgrade_filter_version()
                        end
                        if res == 'Upgrade filters and enable anti aliasing' then
                            for _, ms in pairs(i.samples) do
                                ms.oversample_enabled = true
                            end
                        end
                    end
                end
            end
        }

        --search for typical vstfx on master chain to switch reference
        local function switchVSTFxReference(type)
            --search for master track
            for it, track in ipairs(renoise.song().tracks) do
                if track.type == renoise.Track.TRACK_TYPE_MASTER then
                    --search for mcompare
                    for id, device in ipairs(track.devices) do
                        if type == 3 then
                            if device.name == "VST: Xfer Records: LFOTool_x64"
                                or device.name == "VST: Cableguys: ShaperBox 3"
                                or device.name == "VST: schulz.audio: Oszillos Mega Scope"
                                or device.name == "VST: Excite Audio: VISION 4X"
                            then
                                device.external_editor_visible = not device.external_editor_visible
                                return
                            end
                        elseif type == 2 then
                            if device.name == "VST: Voxengo: SPAN" or device.name == "VST: Plugin Alliance: ADPTR MetricAB" then
                                device.external_editor_visible = not device.external_editor_visible
                                return
                            end
                        else
                            if device.name == "VST: MeldaProduction: MCompare" then
                                for ip, parameter in ipairs(device.parameters) do
                                    if type == 0 then
                                        if parameter.name == "Selected" then
                                            if parameter.value > 0 then
                                                lastValTools.lastRefValue = parameter.value --save latest active reference
                                                renoise.song().tracks[it].devices[id].parameters[ip]:record_value(0)
                                            else
                                                renoise.song().tracks[it].devices[id].parameters[ip]:record_value(lastValTools
                                                    .lastRefValue)
                                            end
                                            return
                                        end
                                    else
                                        if parameter.name == "Filter - Filter" then
                                            if parameter.value > 0 then
                                                renoise.song().tracks[it].devices[id].parameters[ip]:record_value(0)
                                            else
                                                renoise.song().tracks[it].devices[id].parameters[ip]:record_value(1)
                                            end
                                            return
                                        end
                                    end
                                end
                            end
                            if device.name == "VST: Plugin Alliance: ADPTR MetricAB" then
                                for ip, parameter in ipairs(device.parameters) do
                                    if type == 0 then
                                        if parameter.name == "AB Switch" then
                                            if parameter.value > 0 then
                                                renoise.song().tracks[it].devices[id].parameters[ip]:record_value(0)
                                            else
                                                renoise.song().tracks[it].devices[id].parameters[ip]:record_value(1)
                                            end
                                            return
                                        end
                                    else
                                        if parameter.name == "Filter Preset" then
                                            if parameter.value == 1 then
                                                renoise.song().tracks[it].devices[id].parameters[ip]:record_value(0.6)
                                            else
                                                renoise.song().tracks[it].devices[id].parameters[ip]:record_value(1)
                                            end
                                            return
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end

        host.tool:add_keybinding {
            name = "Global:Simple Pianoroll - Workflow Tools:Audio reference switch ...",
            invoke = function()
                switchVSTFxReference(0)
            end
        }

        host.tool:add_keybinding {
            name = "Global:Simple Pianoroll - Workflow Tools:Sub Filter switch ...",
            invoke = function()
                switchVSTFxReference(1)
            end
        }

        host.tool:add_keybinding {
            name = "Global:Simple Pianoroll - Workflow Tools:Show / Hide Analyzer ...",
            invoke = function()
                switchVSTFxReference(2)
            end
        }

        host.tool:add_keybinding {
            name = "Global:Simple Pianoroll - Workflow Tools:Show / Hide Waveform Analyzer ...",
            invoke = function()
                switchVSTFxReference(3)
            end
        }

        --additional contextmenu tools non piano roll related
        if preferences.enableAdditionalSampleToolsContextMenu.value then
            local function fitSampleBeatSync(bpm)
                local song = renoise.song()
                local sample = song.selected_sample
                local sample_buffer = sample.sample_buffer
                local sample_rate = sample_buffer.sample_rate
                local song_bpm = song.transport.bpm
                local res = 'Percussion'

                if lastValTools.lastMode ~= nil then
                    res = lastValTools.lastMode
                end

                if (sample_buffer.has_sample_data) then
                    if bpm == nil then
                        --when there is a selection, try to calculate the bpm (dirty)
                        local samplecount = math.abs(sample_buffer.selection_end - sample_buffer.selection_start)
                        if samplecount > 100 then
                            local newbpm = 60.0 * sample_rate / samplecount
                            for _ = 0, 10 do
                                if newbpm > 180 then
                                    newbpm = newbpm / 2
                                end
                                if newbpm < 60 then
                                    newbpm = newbpm * 2
                                end
                                if newbpm > 60 and newbpm < 180 then
                                    break
                                end
                            end
                            --check if the doubled value is near the current song bpm
                            if math.abs(newbpm * 2 - song_bpm) < math.abs(newbpm - song_bpm) then
                                newbpm = newbpm * 2
                            end
                            lastValTools.lastBPM = math.floor(newbpm + 0.5)
                        end

                        local bpm_selector = renoise.ViewBuilder():valuebox { min = 20, max = 999, value = lastValTools.lastBPM }
                        local view = renoise.ViewBuilder():vertical_aligner {
                            margin = 10,
                            renoise.ViewBuilder():horizontal_aligner {
                                spacing = 10,
                                renoise.ViewBuilder():vertical_aligner {
                                    renoise.ViewBuilder():text { text = 'Calculate and set a fixed Beatsync value for the current sample and set a beat sync mode.' },
                                    renoise.ViewBuilder():text { text = 'When you select a range in the sample editor, the bpm value will be calculated.' },
                                    renoise.ViewBuilder():text { text = 'BPM of your sample:' },
                                    renoise.ViewBuilder():horizontal_aligner {
                                        bpm_selector,
                                        renoise.ViewBuilder():button {
                                            text = ":2",
                                            tooltip = "Halve BPM number",
                                            notifier = function()
                                                local new = bpm_selector.value / 2
                                                if new >= 20 then
                                                    bpm_selector.value = new
                                                end
                                            end,
                                        },
                                        renoise.ViewBuilder():button {
                                            text = "*2",
                                            tooltip = "Double BPM number",
                                            notifier = function()
                                                local new = bpm_selector.value * 2
                                                if new <= 999 then
                                                    bpm_selector.value = new
                                                end
                                            end,
                                        },
                                    }
                                },
                            },
                        }

                        res = host.app:show_custom_prompt(
                            "Set sample BPM - " .. "Simple Pianoroll v" .. host.manifest:property("Version").value,
                            view,
                            { 'Repitch', 'Percussion', 'Texture', 'Cancel' }
                        )
                        bpm = bpm_selector.value
                    end

                    if res ~= 'Cancel' and res ~= '' then
                        local num_frames = sample_buffer.number_of_frames
                        local num_channels = sample_buffer.number_of_channels
                        local bit_depth = sample_buffer.bit_depth
                        local sample_data_1 = {}
                        local sample_data_2 = {}
                        local lpb = song.transport.lpb
                        local samples_per_beat = 60.0 / bpm * sample_rate
                        local samples_per_line = samples_per_beat / lpb
                        local add_samples
                        lastValTools.lastBPM = bpm
                        lastValTools.lastMode = res

                        local lines_in_sample = num_frames / samples_per_line
                        local lines_in_sample_mod = num_frames % samples_per_line

                        if lines_in_sample < 512 then
                            if lines_in_sample_mod > 0 then
                                lines_in_sample = math.ceil(lines_in_sample)
                                add_samples = lines_in_sample * samples_per_line - sample_buffer.number_of_frames

                                for frame_idx = 1, num_frames do
                                    sample_data_1[frame_idx] = sample_buffer:sample_data(1, frame_idx)
                                    if (num_channels == 2) then
                                        sample_data_2[frame_idx] = sample_buffer:sample_data(2, frame_idx)
                                    end
                                end

                                sample_buffer:delete_sample_data()
                                sample_buffer:create_sample_data(sample_rate, bit_depth, num_channels, num_frames + add_samples)
                                sample_buffer:prepare_sample_data_changes()
                                for frame_idx = 1, num_frames do
                                    sample_buffer:set_sample_data(1, frame_idx, sample_data_1[frame_idx])
                                    if (num_channels == 2) then
                                        sample_buffer:set_sample_data(2, frame_idx, sample_data_2[frame_idx])
                                    end
                                end
                                sample_buffer:finalize_sample_data_changes()
                            end
                            sample.beat_sync_enabled = true
                            sample.beat_sync_lines = lines_in_sample
                            if res == 'Repitch' then
                                sample.beat_sync_mode = renoise.Sample.BEAT_SYNC_REPITCH
                            elseif res == 'Texture' then
                                sample.beat_sync_mode = renoise.Sample.BEAT_SYNC_TEXTURE
                            else
                                sample.beat_sync_mode = renoise.Sample.BEAT_SYNC_PERCUSSION
                            end
                            sample.autoseek = true
                        else
                            host.app:show_warning("Sample is too long, calculated beat sync value is higher than 512 (" ..
                                math.floor(lines_in_sample + 0.5) .. " calculated)!")
                        end
                    end
                end
            end

            --tool to fit sample length for beat sync feature
            host.tool:add_menu_entry {
                name = "Sample Editor:Process:Fit sample to beat sync ...",
                invoke = function()
                    fitSampleBeatSync()
                end
            }

            --tool to fit sample length for beat sync feature (use song bpm)
            host.tool:add_menu_entry {
                name = "Sample Editor:Process:Fit sample to beat sync (Song BPM) ...",
                invoke = function()
                    fitSampleBeatSync(renoise.song().transport.bpm)
                end
            }

            --tool to duplicate a pattern so 64 becomes 128
            host.tool:add_menu_entry {
                name = "Pattern Sequencer:Duplicate content ...",
                invoke = function()
                    local current_pattern = renoise.song().selected_pattern
                    local pattern_length = current_pattern.number_of_lines
                    if pattern_length * 2 <= renoise.Pattern.MAX_NUMBER_OF_LINES then
                        current_pattern.number_of_lines = pattern_length * 2
                        for _, current_patterntrack in ipairs(current_pattern.tracks) do
                            for line_idx = 1, pattern_length do
                                current_patterntrack:line(line_idx + pattern_length):copy_from(current_patterntrack:line(
                                    line_idx))
                            end
                        end
                    end
                end
            }

            -- tool to set transpose value for instruments
            host.tool:add_menu_entry {
                name = "Instrument Box:Change instrument's global pitch ...",
                invoke = function()
                    local song = renoise.song()
                    --there is current no way to get the selection via api, so search start and end by check for empty instruments
                    local from = song.selected_instrument_index
                    local to = song.selected_instrument_index
                    for i = from, 1, -1 do
                        local ins = song.instruments[i]
                        if not ins or (#ins.samples == 0 and ins.plugin_properties.plugin_loaded == false) then
                            break
                        end
                        from = i
                        lastValTools.lastGlobalPitch = ins.transpose
                    end
                    --check till next empty one
                    for i = to, math.min(from + renoise.Song.MAX_NUMBER_OF_INSTRUMENTS, renoise.Song.MAX_NUMBER_OF_INSTRUMENTS) do
                        local ins = song.instruments[i]
                        if not ins or (#ins.samples == 0 and ins.plugin_properties.plugin_loaded == false) then
                            break
                        end
                        to = i
                        lastValTools.lastGlobalPitch = ins.transpose
                    end
                    --show dialog
                    local global_pitch_box = renoise.ViewBuilder():valuebox { min = -120, max = 1220, value = lastValTools.lastGlobalPitch }
                    local view = renoise.ViewBuilder():vertical_aligner {
                        margin = 10,
                        renoise.ViewBuilder():horizontal_aligner {
                            spacing = 10,
                            renoise.ViewBuilder():vertical_aligner {
                                renoise.ViewBuilder():text { text = 'Because of the API limitations, empty instruments are used for to detect the selection.' },
                                renoise.ViewBuilder():text { text = "New instrument's global pitch:" },
                                global_pitch_box,
                            },
                        },
                    }
                    local res = host.app:show_custom_prompt(
                        "Change instrument's global pitch (" ..
                        (to - from + 1) .. " instrument's) - " .. "Simple Pianoroll v" .. host.manifest:property("Version").value,
                        view,
                        { 'Ok', 'Cancel' }
                    )
                    if res == 'Ok' then
                        --apply new transpose value
                        for i = from, to do
                            local ins = song.instruments[i]
                            ins.transpose = global_pitch_box.value
                        end
                    end
                end
            }

            --tool to fit risers a specific line length
            host.tool:add_menu_entry {
                name = "Sample Editor:Process:Align sample selection to beat ...",
                invoke = function()
                    local song = renoise.song()
                    local sample = song.selected_sample
                    local sample_buffer = sample.sample_buffer

                    if (sample_buffer.has_sample_data) then
                        local bpm = song.transport.bpm
                        local lpb = song.transport.lpb
                        local align_to_lines

                        local mpt = host.app:show_prompt(
                            "Align sample selection to beat - " .. "Simple Pianoroll v" .. host.manifest:property("Version").value,
                            "Please choose one of the following sizes to enlarge the sample selection:",
                            { "8", "16", "32", "64", "96", "128", "256", "Cancel" }
                        )

                        if (mpt == "8") then
                            align_to_lines = 8
                        elseif (mpt == "16") then
                            align_to_lines = 16
                        elseif (mpt == "32") then
                            align_to_lines = 32
                        elseif (mpt == "64") then
                            align_to_lines = 64
                        elseif (mpt == "96") then
                            align_to_lines = 96
                        elseif (mpt == "128") then
                            align_to_lines = 128
                        elseif (mpt == "256") then
                            align_to_lines = 256
                        else
                            return
                        end

                        if align_to_lines > 0 then
                            local num_frames = sample_buffer.number_of_frames
                            local num_channels = sample_buffer.number_of_channels
                            local bit_depth = sample_buffer.bit_depth
                            local sample_rate = sample_buffer.sample_rate
                            local sample_data_1 = {}
                            local sample_data_2 = {}
                            local samples_per_beat = 60.0 / bpm * sample_rate
                            local samples_per_line = samples_per_beat / lpb
                            local selection_end = sample_buffer.selection_end
                            local add_samples = (align_to_lines * samples_per_line) - selection_end

                            for frame_idx = 1, num_frames do
                                sample_data_1[frame_idx] = sample_buffer:sample_data(1, frame_idx)
                                if (num_channels == 2) then
                                    sample_data_2[frame_idx] = sample_buffer:sample_data(2, frame_idx)
                                end
                            end

                            if add_samples > 0 then
                                -- add silence before, so impakt will stay in sync with beat
                                sample_buffer:delete_sample_data()
                                sample_buffer:create_sample_data(sample_rate, bit_depth, num_channels, num_frames + add_samples)
                                sample_buffer:prepare_sample_data_changes()
                                for frame_idx = 1, num_frames do
                                    sample_buffer:set_sample_data(1, frame_idx + add_samples, sample_data_1[frame_idx])
                                    if (num_channels == 2) then
                                        sample_buffer:set_sample_data(2, frame_idx + add_samples, sample_data_2[frame_idx])
                                    end
                                end
                                sample_buffer:finalize_sample_data_changes()

                                -- enable auto seek
                                sample.autoseek = true
                            else
                                host.app:show_warning("End selection too long, Sample will not be truncated!")
                            end
                        end
                    end
                end
            }
        end
    end
end
