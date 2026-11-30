# Renoise integration checklist

Use Renoise 3.5.4 and a disposable song. Build with `make package` and install
the resulting XRNX in Renoise. Use a note-playing instrument and at least two
sequencer tracks.

- Open the Piano Roll from the Pattern Editor and Pattern Matrix. Open
  preferences, change a visible setting, reopen the window, and switch songs.
  Check the scripting terminal for errors after each step.
- Open the Piano Roll with the master track selected. Switch between master,
  send, group, and sequencer tracks. Check the centered track label, inactive
  note controls, and available transport and preferences. Switch away while
  auditioning a note or while the histogram is open, then return to a
  sequencer track and draw, move, and undo a note.
- Draw, select, move, resize, transpose, copy, paste, and erase notes. Overlap
  notes to force a different note column. With a full track, check the result
  against the current column-limit behavior.
- Build a pattern with note delays, delayed Note-Offs, Cut and Retrigger
  commands, a muted column, and overlapping notes. Scroll or zoom to force a
  full redraw, then drag selected notes to exercise the quick redraw. Check
  labels, clipping, segment positions, and selection highlighting.
- With the Piano Roll open, edit and delete notes directly in the Renoise
  Pattern Editor. Undo and redo there and check that the raster reflects the
  live pattern. Move a selected note to another column in the same row and
  verify that an unambiguous match stays selected. Check that deleting or
  replacing a note drops only that note from the selection. Check the Piano
  Roll’s own Undo and Redo buttons separately.
- Open the histogram from both entry points. For volume, pan, delay, and
  pitch, check preview, Chaos, Reset, Apply, and Undo. Preview and Reset
  leave the underlying pattern alone. Apply writes the displayed changes.
- Preview notes with mouse and keyboard. Check release, polyphony,
  playback highlighting, the timeline and ghost tracks. Check step
  sequencing and MIDI input if a MIDI device is available.
- To check the development watcher, run `make watch` and save a nested Lua
  file. Verify the corresponding file in the Renoise tool folder was updated.
