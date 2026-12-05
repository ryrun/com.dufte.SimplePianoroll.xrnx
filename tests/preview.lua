local modules = {host={isPhraseMode=function() return false end, canEditNotes=function(song) return song.selected_track_index == 2 end}, preview={}, settings={preferences={}}, grid={}, timeline={notesPlaying={},notesPlayingLine={}},
    selection={noteSelection={}}, controls={}, mouse={xypadpos={}}, session={refreshStates={}}}
local prefs = modules.settings.preferences
for key, value in pairs({notePreview=true,phraseNotePreview=true,previewPolyphony=2,
    limitPreviewBySelectionSize=false,triggerTime=250}) do
    prefs[key]={value=value}
end
local events = {}
local song = {selected_instrument_index=1,selected_track_index=2,instruments={{}},transport={}}
function song:trigger_instrument_note_on(ins, track, note, velocity)
    assert(ins==1 and track==2)
    events[#events+1]={type="on", note=note, velocity=velocity}
end
function song:trigger_instrument_note_off(ins, track, note)
    assert(ins==1 and track==2)
    events[#events+1]={type="off", note=note}
end
require("pianoroll.preview")(modules)
local preview = modules.preview
preview.triggerNoteOfCurrentInstrument(song, 60, true, 64)
preview.triggerNoteOfCurrentInstrument(song, 60, false)
assert(events[1].type=="on" and events[1].velocity==64/127 and events[2].type=="off")
assert(modules.timeline.notesPlaying[60] == nil)
preview.triggerNoteOfCurrentInstrument(song, 60, nil)
preview.triggerNoteOfCurrentInstrument(song, 64, nil)
preview.triggerNoteOfCurrentInstrument(song, 67, nil)
assert(#events == 6 and events[5].type=="off" and events[6].type=="on")
preview.expirePreviewNotes(song, os.clock()+1)
assert(#events == 8 and events[7].type=="off" and events[8].type=="off")
preview.expirePreviewNotes(song, os.clock()+1)
assert(#events==8)

preview.triggerNoteOfCurrentInstrument(song, 70, true)
song.selected_track_index = 3
preview.triggerNoteOfCurrentInstrument(song, 71, true)
preview.stopPreviewNotes(song)
assert(#events == 10 and events[9].type == "on" and events[10].type == "off")
assert(events[10].note == 70)

song.selected_track_index = 2
song.transport.playing = true
preview.triggerNoteOfCurrentInstrument(song, 72, true)
preview.triggerNoteOfCurrentInstrument(song, 72, false)
preview.triggerNoteOfCurrentInstrument(song, 73, nil, nil, true)
assert(#events == 10)
song.transport.playing = false

local timer
modules.host.tool = {
    has_timer = function(_, callback) return timer == callback end,
    add_timer = function(_, callback, interval)
        assert(timer == nil and interval == 75)
        timer = callback
    end,
    remove_timer = function(_, callback)
        assert(timer == callback)
        timer = nil
    end,
}
local savedRenoise = renoise
renoise = {Track = {TRACK_TYPE_SEQUENCER = 1}, Instrument = {PHRASES_OFF = 1}}
local context = {song = song, instrumentIndex = 1, sample = 0,
    instrument = {phrase_playback_mode = 3, phrase_program = 127, samples = {{}}},
    phrase = {instrument_column_visible = false}}
modules.host.phraseContext = context
modules.host.isPhraseMode = function() return true end
song.selected_track_index = 2
song.selected_track = {type = 1}
song.transport.edit_mode = true
function song:trigger_instrument_note_on(ins, track, note, velocity)
    assert(ins == 1 and track == 2 and context.instrument.phrase_playback_mode == 1 and context.instrument.phrase_program == 0)
    events[#events + 1] = {type = "on", note = note, velocity = velocity}
end
function song:trigger_sample_note_on(ins, sample, track, note, velocity)
    assert(ins == 1 and sample == 1 and track == 2 and context.instrument.phrase_playback_mode == 3)
    events[#events + 1] = {type = "sample_on", note = note, velocity = velocity}
end
function song:trigger_sample_note_off(ins, sample, track, note)
    assert(ins == 1 and sample == 1 and track == 2)
    events[#events + 1] = {type = "sample_off", note = note}
end
preview.triggerNoteOfCurrentInstrument(song, 60, true, 90)
assert(events[11].type == "on" and context.instrument.phrase_playback_mode == 1 and song.transport.edit_mode)
preview.triggerNoteOfCurrentInstrument(song, 60, false)
assert(events[12].type == "off" and context.instrument.phrase_program == 0)
assert(timer)
timer()
assert(timer == nil and context.instrument.phrase_playback_mode == 3 and context.instrument.phrase_program == 127)
context.phrase.instrument_column_visible = true
preview.triggerNoteOfCurrentInstrument(song, 61, nil, 64, true, 0)
assert(events[13].type == "sample_on" and events[13].velocity == 64/127)
preview.expirePreviewNotes(song, os.clock() + 1)
assert(events[14].type == "sample_off" and timer == nil)

context.phrase.instrument_column_visible = false
preview.triggerNoteOfCurrentInstrument(song, 62, true)
preview.triggerNoteOfCurrentInstrument(song, 65, true)
assert(timer and context.instrument.phrase_program == 0)
timer()
assert(context.instrument.phrase_playback_mode == 3 and context.instrument.phrase_program == 127)

preview.triggerNoteOfCurrentInstrument(song, 66, true)
context.instrument.phrase_program, context.instrument.phrase_playback_mode = 2, 2
timer()
assert(context.instrument.phrase_program == 2 and context.instrument.phrase_playback_mode == 2)
local eventCount = #events
prefs.phraseNotePreview.value = false
preview.triggerNoteOfCurrentInstrument(song, 67, true)
context.phrase.instrument_column_visible = true
preview.triggerNoteOfCurrentInstrument(song, 67, nil, 64, true, 0)
assert(#events == eventCount and timer == nil)
prefs.phraseNotePreview.value = true
song.transport.playing = true
preview.triggerNoteOfCurrentInstrument(song, 67, true, 64, false, 0)
assert(#events == eventCount and timer == nil)

song.transport.playing = false
context.instrument.phrase_playback_mode = 3
local releaseSample = preview.triggerNoteOfCurrentInstrument(song, 68, true, 64, false, 0)
context.phrase.instrument_column_visible = false
song.selected_track_index = 3
releaseSample()
releaseSample()
assert(#events == eventCount + 2 and events[#events].type == "sample_off" and events[#events].note == 68)

modules.host.isPhraseMode = function() return false end
song.selected_track_index = 2
function song:trigger_instrument_note_on(ins, track, note)
    assert(ins == 1 and track == 2)
    events[#events + 1] = {type = "on", note = note}
end
local releaseInstrument = preview.triggerNoteOfCurrentInstrument(song, 69, true)
song.selected_track_index = 3
releaseInstrument()
releaseInstrument()
assert(#events == eventCount + 4 and events[#events].type == "off" and events[#events].note == 69)

local function checkOverlappingKeys(on, off, firstToRelease)
    local start = #events
    local keyboard = assert(preview.holdPianoKey(song, 68, 64))
    local mouseKey = assert(preview.holdPianoKey(song, 68))
    local first, last = keyboard, mouseKey
    if firstToRelease == "mouse" then first, last = mouseKey, keyboard end
    assert(#events == start + 1 and events[#events].type == on)
    first()
    first()
    assert(#events == start + 1)
    last()
    assert(#events == start + 2 and events[#events].type == off and events[#events].note == 68)
end

local function checkCleanup(off)
    local keyboard = assert(preview.holdPianoKey(song, 68))
    local mouseKey = assert(preview.holdPianoKey(song, 68))
    local start = #events
    preview.stopPreviewNotes(song)
    assert(#events == start + 1 and events[#events].type == off)
    keyboard()
    mouseKey()
    assert(#events == start + 1)
end

song.selected_track_index = 2
preview.stopPhraseNotePreviews()
checkOverlappingKeys("on", "off", "mouse")
checkOverlappingKeys("on", "off", "keyboard")
checkCleanup("off")

local keyboard = assert(preview.holdPianoKey(song, 68))
local mouseKey = assert(preview.holdPianoKey(song, 68))
local start = #events
mouseKey()
local nextKey = assert(preview.holdPianoKey(song, 69))
nextKey()
assert(#events == start + 2 and events[#events].note == 69 and events[#events].type == "off")
assert(modules.timeline.notesPlaying[68])
keyboard()
assert(#events == start + 3 and events[#events].note == 68 and events[#events].type == "off")

modules.host.isPhraseMode = function() return true end
context.phrase.instrument_column_visible = true
checkOverlappingKeys("sample_on", "sample_off", "mouse")
checkOverlappingKeys("sample_on", "sample_off", "keyboard")
checkCleanup("sample_off")

modules.host.song = song
modules.music, modules.scale = {}, {}
local views = {currentnotes = {}, currentchord = {}, chordprog = {}}
modules.dialog = {vbw = views}
require("pianoroll.music")(modules)
require("pianoroll.scale")(modules)
modules.scale.currentScale, modules.scale.currentScaleOffset = 2, 1
local refreshChord = modules.scale.refreshDetectedChord
modules.selection.noteSelection = {{note = 62}, {note = 65}, {note = 69}}
modules.timeline.notesOnStep = {60}
refreshChord()
assert(views.currentchord.text == "D min")
local state = modules.mouse.xypadpos
state.previewmode, state.dragging = true, true
for _, pitch in ipairs({60, 64, 67}) do
    preview.triggerNoteOfCurrentInstrument(song, pitch, true, 127, false, 0)
end
assert(modules.session.refreshStates.refreshChordDetection)
refreshChord()
assert(views.currentnotes.text == "C,E,G" and views.currentchord.text == "C Maj")
preview.triggerNoteOfCurrentInstrument(song, 67, false, nil, nil, 0)
assert(modules.session.refreshStates.refreshChordDetection)
refreshChord()
assert(views.currentnotes.text == "C,E")
preview.stopPhraseNotePreviews()
state.previewmode, state.dragging = false, false
refreshChord()
assert(views.currentchord.text == "D min")
modules.selection.noteSelection = {}
refreshChord()
assert(views.currentnotes.text == "-" and views.currentchord.text == "-")

renoise = savedRenoise
