local modules = {host={canEditNotes=function(song) return song.selected_track_index == 2 end}, preview={}, settings={preferences={}}, grid={}, timeline={notesPlaying={},notesPlayingLine={}},
    selection={noteSelection={}}, controls={}, mouse={xypadpos={}}, session={refreshStates={}}}
local prefs = modules.settings.preferences
for key, value in pairs({notePreview=true,noNotePreviewDuringSongPlayback=false,previewPolyphony=2,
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
