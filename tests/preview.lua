local modules = {host={isPhraseMode=function() return false end, canEditNotes=function(song) return song.selected_track_index == 2 end}, preview={}, settings={preferences={}}, grid={}, timeline={notesPlaying={},notesPlayingLine={}},
    selection={noteSelection={}}, controls={}, mouse={xypadpos={}}, session={refreshStates={}}}
local prefs = modules.settings.preferences
for key, value in pairs({notePreview=true,phraseNotePreview=true,noNotePreviewDuringSongPlayback=false,previewPolyphony=2,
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
    assert(song.instruments[ins] and track==2)
    events[#events+1]={type="off", note=note, instrument=ins}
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
assert(preview.canPreviewEditNotes(song))
local keyRelease = assert(preview.holdPianoKey(song, 72))
local editRelease = assert(preview.holdVoice(preview.resolveVoice(song, 72), 64, true))
assert(#events == 11 and events[11].type == "on")
keyRelease()
assert(#events == 11)
editRelease()
assert(#events == 12 and events[12].type == "off")

prefs.noNotePreviewDuringSongPlayback.value = true
assert(not preview.canPreviewEditNotes(song))
assert(not preview.triggerNoteOfCurrentInstrument(song, 73, true, nil, true))
preview.triggerNoteOfCurrentInstrument(song, 73, nil, nil, true)
assert(#events == 12)
local manualRelease = assert(preview.holdPianoKey(song, 73))
manualRelease()
assert(#events == 14 and events[13].type == "on" and events[14].type == "off")
song.transport.playing = false
assert(preview.canPreviewEditNotes(song))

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
    assert(ins == 1 and context.instrument.samples[sample] and track == 2 and context.instrument.phrase_playback_mode == 3)
    events[#events + 1] = {type = "sample_on", note = note, velocity = velocity, sample = sample}
end
function song:trigger_sample_note_off(ins, sample, track, note)
    assert(ins == 1 and context.instrument.samples[sample] and track == 2)
    events[#events + 1] = {type = "sample_off", note = note, sample = sample}
end
local beforePhrase = #events
preview.triggerNoteOfCurrentInstrument(song, 60, true, 90)
assert(events[beforePhrase + 1].type == "on" and context.instrument.phrase_playback_mode == 1 and song.transport.edit_mode)
preview.triggerNoteOfCurrentInstrument(song, 60, false)
assert(events[beforePhrase + 2].type == "off" and context.instrument.phrase_program == 0)
assert(timer)
timer()
assert(timer == nil and context.instrument.phrase_playback_mode == 3 and context.instrument.phrase_program == 127)
context.phrase.instrument_column_visible = true
preview.triggerNoteOfCurrentInstrument(song, 61, nil, 64, true, 0)
assert(events[beforePhrase + 3].type == "sample_on" and events[beforePhrase + 3].velocity == 64/127)
preview.expirePreviewNotes(song, os.clock() + 1)
assert(events[beforePhrase + 4].type == "sample_off" and timer == nil)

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
assert(not preview.canPreviewEditNotes(song))
assert(not preview.triggerNoteOfCurrentInstrument(song, 67, true, 64, true, 0))
preview.triggerNoteOfCurrentInstrument(song, 67, nil, 64, true, 0)
assert(#events == eventCount and timer == nil)
context.instrument.phrase_playback_mode = 3
local manualSample = assert(preview.holdPianoKey(song, 67))
manualSample()
assert(#events == eventCount + 2 and events[#events].type == "sample_off")
prefs.noNotePreviewDuringSongPlayback.value = false
assert(preview.canPreviewEditNotes(song))
preview.triggerNoteOfCurrentInstrument(song, 67, nil, 64, true, 0)
preview.expirePreviewNotes(song, os.clock() + 1)
assert(#events == eventCount + 4 and events[#events].type == "sample_off")

context.phrase.instrument_column_visible = false
assert(not preview.canPreviewEditNotes(song) and not preview.holdPianoKey(song, 67))
assert(context.instrument.phrase_program == 2 and context.instrument.phrase_playback_mode == 3 and timer == nil)
context.instrument.phrase_program, context.instrument.phrase_playback_mode = 0, 1
assert(preview.canPreviewEditNotes(song))
local safeInstrument = assert(preview.holdVoice(preview.resolveVoice(song, 67), 64, true))
safeInstrument()
assert(#events == eventCount + 6 and events[#events].type == "off")
assert(context.instrument.phrase_program == 0 and context.instrument.phrase_playback_mode == 1 and timer == nil)

song.transport.playing = false
context.instrument.phrase_program, context.instrument.phrase_playback_mode = 127, 3
context.phrase.instrument_column_visible = true
eventCount = #events
local releaseSample = preview.triggerNoteOfCurrentInstrument(song, 68, true, 64, false, 0)
context.phrase.instrument_column_visible = false
song.selected_track_index = 3
releaseSample()
releaseSample()
assert(#events == eventCount + 2 and events[#events].type == "sample_off" and events[#events].note == 68)

modules.host.isPhraseMode = function() return false end
song.selected_track_index = 2
function song:trigger_instrument_note_on(ins, track, note)
    assert(song.instruments[ins] and track == 2)
    events[#events + 1] = {type = "on", note = note, instrument = ins}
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

local function checkSharedMouseVoice(on, off, instrument)
    local voice = assert(preview.resolveVoice(song, 68, instrument))
    for _, mouseFirst in ipairs({true, false}) do
        local before = #events
        local keyboard = assert(preview.holdPianoKey(song, 68))
        local mouse = assert(preview.holdVoice(voice, 64, true))
        assert(#events == before + 1 and events[#events].type == on)
        local first, last = mouse, keyboard
        if not mouseFirst then first, last = last, first end
        first()
        first()
        assert(#events == before + 1)
        last()
        assert(#events == before + 2 and events[#events].type == off and events[#events].note == 68)
    end
end

song.selected_track_index = 2
preview.stopPhraseNotePreviews()
checkOverlappingKeys("on", "off", "mouse")
checkOverlappingKeys("on", "off", "keyboard")
checkCleanup("off")

modules.grid.patternInstrument = 0
checkSharedMouseVoice("on", "off", 255)
song.instruments[2] = {}
do
    local before = #events
    local explicit = assert(preview.resolveVoice(song, 68, 0))
    local implicit = assert(preview.resolveVoice(song, 68, 255))
    local other = assert(preview.resolveVoice(song, 68, 1))
    assert(explicit.key == implicit.key and explicit.key ~= other.key)
    local release1 = assert(preview.holdVoice(explicit, 64, true))
    local release2 = assert(preview.holdVoice(implicit, 64, true))
    local release3 = assert(preview.holdVoice(other, 64, true))
    assert(#events == before + 2 and events[before + 1].instrument == 1 and events[before + 2].instrument == 2)
    release1()
    assert(#events == before + 2)
    release2()
    release3()
    assert(#events == before + 4 and events[before + 3].instrument == 1 and events[before + 4].instrument == 2)

    before = #events
    prefs.notePreview.value = false
    assert(not preview.holdVoice(explicit, 64, true))
    assert(#events == before)
    local releaseScrub = assert(preview.holdVoice(explicit, 64))
    releaseScrub()
    assert(#events == before + 2)
    prefs.notePreview.value = true
    song.transport.playing = true
    local edit = assert(preview.holdVoice(explicit, 64, true))
    local scrub = assert(preview.holdVoice(explicit, 64))
    assert(#events == before + 3 and events[#events].type == "on")
    edit()
    scrub()
    assert(#events == before + 4 and events[#events].type == "off")
    song.transport.playing = false
end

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
checkSharedMouseVoice("sample_on", "sample_off", 0)
context.instrument.samples[2] = {}
do
    local before = #events
    local first = assert(preview.resolveVoice(song, 68, 0))
    local second = assert(preview.resolveVoice(song, 68, 1))
    local release1 = assert(preview.holdVoice(first, 64, true))
    local release2 = assert(preview.holdVoice(second, 64))
    assert(#events == before + 2 and events[before + 1].sample == 1 and events[before + 2].sample == 2)
    release1()
    release2()
    assert(#events == before + 4 and events[before + 3].sample == 1 and events[before + 4].sample == 2)
    prefs.phraseNotePreview.value = false
    assert(not preview.holdVoice(first, 64, true) and not preview.holdVoice(second, 64))
    assert(#events == before + 4)
    prefs.phraseNotePreview.value = true
end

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
