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
- Enable **Resize notes from the left edge**. In Single Pattern, Song Sequence
  and a pattern phrase, drag the start of one note and of a selection. The end
  of each note should stay in place as the starts move, including a delayed
  Note-Off when Alt-dragging across a line with Delay visible. Drag vertically
  from the edge before resizing to move the note. After resizing, verify that
  a vertical drag stays in resize mode. Try short notes, a clipped left edge
  and a blocked destination. Check Undo and Redo in Renoise, then turn the preference off
  and confirm the left side moves notes again while the right edge still resizes.
- Build a pattern with note delays, delayed Note-Offs, Cut and Retrigger
  commands, a muted column, and overlapping notes. Scroll or zoom to force a
  full redraw, then drag selected notes to exercise the quick redraw. Check
  labels, clipping, segment positions, and selection highlighting.
  Enter `R1` in the native Panning column before opening the Piano Roll.
  Confirm that the editor opens and the Retrigger marker follows the note when dragged.
- On a 256-line pattern, zoom in several steps and then out as far as
  possible. Check that the start of short and delayed notes aligns with
  the faint line grid and that short notes fit within their line. Switch
  to a 64-line pattern with the window open, then repeat with the window
  closed and reopen the Piano Roll. The 64-line pattern should fill the
  grid. Repeat at a closer zoom that already fits and check it is kept.
- Select several notes in a song pattern and in a phrase. Move them
  toward a blocked column, then try a shorter drag or a microstep. Check
  that a failed step leaves the whole selection and nearby notes intact.
  In a song, switch patterns, then change the old pattern's length through
  the scripting console. Check that the open pattern is untouched and
  still receives its own Note-offs when you extend it.
- Open a pattern phrase through **Edit Phrase with Simple Pianoroll …** in
  Renoise's Phrase Editor or **Tools → Simple Pianoroll → Edit Selected
  Phrase …**. Give the phrase a different LPB from the song,
  then draw, move, resize and delete notes. Move a note with a sample
  assignment and a sample effect across columns and check their values
  in the Phrase Editor. Select another phrase and track in Renoise and
  check that the original phrase is still the target. Edit it in Renoise
  and exercise native Undo and Redo. Delete the pinned phrase, then open
  another phrase explicitly and switch back through the Song Pattern entry.
- In Phrase mode, verify that a long instrument/phrase name fits the
  original track-header width. Toggle the sample column and check that
  the sample picker follows it. Preview the pinned phrase with Play and
  Stop and verify that the instrument's original phrase program is restored.
  Open a Phrase Script and check that its grid is read-only.
- Audition individual notes with the piano keys and F3, both with the
  sample column hidden and with a sample assigned. Click the timeline
  to move the edit cursor and check it follows the native Phrase Editor
  while the pinned phrase is selected. Play one-shot and looping phrases from
  the toolbar and with Space, then stop with Shift+Space. The timeline should
  continue to show the edit cursor during playback. Scroll over the piano keys
  and grid, use Shift+wheel for horizontal scrolling, and zoom over the
  timeline or with Control+wheel over the grid.
- In a pattern phrase, use F2 to click notes, extend the selection with
  Shift-click, toggle notes with Ctrl/Command-click, and drag a selection
  rectangle. Drag selected notes and their right edges. In F1, draw with
  the pen and erase with the right mouse button. Repeat the selection
  and editing actions with keyboard shortcuts, including copy, paste,
  transpose, length, Delete and Undo. Hold a note key or MIDI note and
  advance the edit cursor to enter a step. Repeat with a Phrase Script
  selected and check that editing stays locked.
- Use the Tool Panel in a pattern phrase. Select notes, transpose and
  reverse them, cut and paste, and apply Quick Arp with a different LPB from
  the song. Run Undo and Redo and check the pinned phrase. Enable the sample
  column and use **Paste with Cur. Sample**. Try a paste beyond the last
  line and check that the phrase and selection survive. Open a Phrase Script
  and check that the Tool Panel is disabled.
- Right-click **Len**, the Quick Arp length and **Step Length** in a song and
  in a pattern phrase with a different LPB. Check the menu opens on release
  and stays open for selection. Check the current value is marked
  and that fractional line lengths and presets longer than the pattern or
  phrase are omitted. Select a length with notes selected, apply Quick Arp,
  and change Step Length with Live Generate on. Verify that left-click,
  dragging and manual entry still work and that read-only targets have no menu.
- With the Piano Roll open, edit and delete notes directly in the Renoise
  Pattern Editor. Undo and redo there and check that the raster reflects the
  live pattern. Move a selected note to another column in the same row and
  verify that an unambiguous match stays selected. Check that deleting or
  replacing a note drops only that note from the selection. Check the Piano
  Roll’s own Undo and Redo buttons separately.
- Open the histogram from both entry points. For volume, pan, delay, and
  pitch, check preview, Chaos, Reset, Apply, and Undo. Preview and Reset
  leave the underlying pattern alone. Apply writes the displayed changes.
  With the Piano Roll open, switch pattern and track in Renoise and immediately
  invoke the Pattern Editor's Histogram menu or shortcut. Check the note count
  and that Apply modifies only the new native selection.
- In Song Sequence view, place notes on either side of a boundary between
  patterns of different lengths. Scrub across it in both directions in Preview
  mode and with the middle button in Pen mode. The edit pattern should follow
  the pointer. Scrub over gaps and past the window edge, then re-enter with the
  button held. Check for silence outside the grid and clean release when
  letting go outside. Repeat while interrupting the gesture with transport
  start, a track switch, or window close.
- Drag the timeline with the left and middle buttons. Check horizontal scrolling,
  vertical zoom, the zoom cursor and release outside the window. Confirm that a
  short left click still sets the edit cursor and that Ctrl/Shift loop gestures work.
  On a trackpad, check two-finger scrolling and the horizontal scroll modifier.
- Click the rectangles above the horizontal scrollbar. Verify playback from an active
  pattern, activation alone in a neighboring pattern, and edit-position movement
  in a phrase. Try Ctrl-click and Ctrl+Shift-click, and release outside the pressed
  rectangle. Zoom out across patterns of different lengths and check that the
  play marker and both edit lines align with the grouped rectangles. On a Dev
  build, verify that moving either marker without scrolling or zooming produces
  no additional position bar renders.
- Preview notes with mouse and computer keyboard. Check release, polyphony,
  and playback highlighting. With a MIDI device, preview a chord and advance
  the edit cursor to enter a step. Release all keys and check that sound and
  highlighting clear. Repeat in a phrase with a different LPB from the song.
- On Windows with display scaling above 100%, select a Ghost Track with notes
  across several octaves. On a Dev build, scroll vertically with the Ghost Track
  on and compare to scrolling with it off. Check smoothness and confirm vertical
  scrolling alone produces zero ghost renders after the layer has been built.
  Delete the last sequencer track while it is displayed as the Ghost Track.
  Check that its layer disappears, the scripting terminal stays clear, and a
  new Ghost Track can be selected.
- To check the development watcher, run `make watch` and save a nested Lua
  file. Verify the corresponding file in the Renoise tool folder was updated.

## Rendering performance on Windows and macOS

Use `make package-dev` and install the same `_dev.xrnx` on both machines.
Use the same Renoise version, song, and Piano Roll settings. Record the Git
commit, OS version, display scaling, and grid size with the reports. Start
with playback stopped. Keep the Scripting Terminal closed during each run.

Choose **Tools → Simple Pianoroll → Toggle Performance Recording** to begin.
Use the same command immediately after the gesture to end the run and print
the report in the Scripting Terminal. Take one warm-up run and three measured
runs of each scenario. Start each run at the same position and zoom.

| Scenario | Gesture |
| --- | --- |
| Single Pattern, small horizontal movement | Drag the timeline horizontally back and forth over about four tracker lines, staying inside the raster buffer. |
| Single Pattern, longer horizontal movement | Drag horizontally across several dozen lines, crossing the buffer boundaries. |
| Vertical scroll | Scroll the same pitch range up and down with horizontal position and zoom fixed. |
| Zoom | Drag the timeline vertically through the same range of zoom levels and back. |
| Song Sequence | Scroll through the same boundaries between patterns of different lengths. |
| Note drag | Drag the same multi-note selection by the same distance, then undo outside the recording. |

Start with Ghost Track and Note Lane off. Repeat the slowest scenario with
each feature enabled on its own. If the Windows machine normally uses display
scaling above 100%, capture that separately. Keep the operation count similar
and use the logged input-call counts to spot runs that differ substantially.

- Compare Canvas moves, explicit update requests, and render callbacks
  separately. A Canvas may also render after a size, theme, or display scaling
  change. Repeated moves inside the buffer should produce no additional
  background Canvas callbacks once the buffer is populated.
- Use totals to find expensive sections and p95 or max to find spikes.
  Parent timings include child timings. The report keeps all counts, totals,
  and maxima, and uses the latest 2048 samples per section for median and p95.
- The Lua durations use `os.clock()`, whose semantics can differ across
  platforms. Compare like-for-like runs on each machine first. If the Lua
  work and Canvas callback counts look similar but the UI still behaves
  differently, capture the same gesture with the host's UI profiler
  to measure native drawing and presentation.
