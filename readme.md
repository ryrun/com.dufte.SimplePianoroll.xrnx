![GitHub License](https://img.shields.io/github/license/ryrun/com.dufte.SimplePianoroll.xrnx)

<h1>Simple Pianoroll Tool for Renoise</h1>

> ⚠️ This README is currently outdated. Will be updated soon.

<img src="https://github.com/ryrun/com.dufte.SimplePianoroll.xrnx/blob/master/docs/images/pianorollanim3.gif?raw=true" alt="Simple Pianoroll Tool for Renoise" />

<h2>Table of contents</h2>

<!-- TOC -->
  * [Videos on Youtube](#videos-on-youtube)
    * [Older ones](#older-ones)
  * [Thread on official Renoise forum](#thread-on-official-renoise-forum)
  * [Features](#features)
  * [Important](#important)
  * [Note rendering in piano roll](#note-rendering-in-piano-roll)
      * [Note overlapping](#note-overlapping)
      * [Note cut fx](#note-cut-fx)
      * [Note retrigger fx](#note-retrigger-fx)
      * [Note delay](#note-delay)
      * [Note delay for note off](#note-delay-for-note-off)
      * [Different instruments in one pattern](#different-instruments-in-one-pattern)
  * [Install and Update](#install-and-update)
  * [How to use it](#how-to-use-it)
    * [General](#general)
    * [Eraser sub mode](#eraser-sub-mode)
    * [Open the piano roll](#open-the-piano-roll)
      * [Pattern editor](#pattern-editor)
      * [Matrix view](#matrix-view)
    * [Note preview](#note-preview)
    * [Timeline bar](#timeline-bar)
    * [Scale highlighting](#scale-highlighting)
    * [Ghost track](#ghost-track)
      * [Chord ghost track](#chord-ghost-track)
    * [Step sequencing with computer keyboard](#step-sequencing-with-computer-keyboard)
    * [Histogram](#histogram)
    * [Chord detection and scale degree detection](#chord-detection-and-scale-degree-detection)
    * [Chord stamping](#chord-stamping)
  * [Mouse actions](#mouse-actions)
  * [Keyboard actions](#keyboard-actions)
    * [Nothing selected](#nothing-selected)
    * [One or more notes selected](#one-or-more-notes-selected)
  * [Inbuilt additional tools](#inbuilt-additional-tools)
    * [Sample Editor - Fit sample to beat sync ...](#sample-editor---fit-sample-to-beat-sync-)
      * [Sample Editor - Fit sample to beat sync (Song BPM)](#sample-editor---fit-sample-to-beat-sync--song-bpm-)
    * [Sample Editor - Align sample selection to beat](#sample-editor---align-sample-selection-to-beat)
    * [Instrument box - Change instruments global pitch](#instrument-box---change-instruments-global-pitch)
    * [Matrix view - Duplicate content](#matrix-view---duplicate-content)
    * [Useful global keyboard shortcuts](#useful-global-keyboard-shortcuts)
      * [Audio reference switch](#audio-reference-switch)
      * [Sub Filter switch](#sub-filter-switch)
      * [Show / Hide Analyzer](#show--hide-analyzer)
      * [Show / Hide Waveform Analyzer](#show--hide-waveform-analyzer)
    * [Other tools via main menu](#other-tools-via-main-menu)
      * [Upgrade filters of all instruments](#upgrade-filters-of-all-instruments)
  * [Developer guide](#developer-guide)
<!-- TOC -->

## Videos on Youtube

Showing version 5.6 in action:

[<img src="https://img.youtube.com/vi/an2ybtQbXaE/0.jpg" alt="Simple Pianoroll 5.6 feature overview" width="400">](https://www.youtube.com/watch?v=an2ybtQbXaE)

### Older ones

v5.3:

[<img src="https://img.youtube.com/vi/cw2Mbst8Hgc/0.jpg" alt="Simple Pianoroll 5.3 in action" width="150">](https://www.youtube.com/watch?v=cw2Mbst8Hgc)

v2.0:

[<img src="https://img.youtube.com/vi/EZJcpnwaY1I/0.jpg" width="150">](https://www.youtube.com/watch?v=EZJcpnwaY1I)

v0.7:

[<img src="https://img.youtube.com/vi/zUIjN6Wwrgs/0.jpg" width="150">](https://www.youtube.com/watch?v=zUIjN6Wwrgs)

v0.1:

[<img src="https://img.youtube.com/vi/5qJCNvbco7M/0.jpg" width="150">](https://www.youtube.com/watch?v=5qJCNvbco7M)

## Thread on official Renoise forum

https://forum.renoise.com/t/simple-pianoroll-com-duftetools-simplepianoroll-xrnx/63034

## Features

* Piano roll workflow (inspired by FL piano roll)
* Mouse support for note moving, scaling and drawing
* Mouse scroll wheel support for scrolling through grid or change the velocity of selected notes
* Follows Renoise user interface scaling option
* Polyphony support (automatically adds and remove note columns, if needed)
* Note preview using the Renoise Song API
* Ghost Track
* Many useful mouse and keyboard shortcuts (inspired by FL, Bitwig, Ableton and Reason)
* Show several tracker related effects like note cut, note retrigger, delay
* Scale highlighting with manual, instrument and automatic modes, including blues, pentatonic and modal scales
* Many useful options to change the behavior for your own taste
* Chord detection for playing and selected notes
* Chord stamping
* Tool Updater support
* Step sequencing via computer keyboard
* Histogram for note property manipulations
* Basic MIDI Input support for playing (no recording yet)
* And more...

## Important

* To improve mouse handling, please disable mouse warping in Renoise preferences. This also fix the jumping mouse
  cursor. There is an option called "Mouse warping compatibility mode", if you still want to use mouse warping in
  Renoise. It will disable some internal functions, where disabled mouse warping is needed.
* The key combination <kbd>alt + shift</kbd> is a default shortcut to change the keyboard layout on Windows OS. It is
  recommended to switch this off or change the keyboard shortcut to avoid problems. <br>See following for more
  details: https://answers.microsoft.com/en-us/windows/forum/all/how-to-disable-the-windows-10-language-shortcut/030016c9-bfed-48d9-8e4f-7d1030ced338
* Renoise have a 12 column limit per tack. So when more than 12 columns are needed, then some notes will stick in the
  current position. A hint should be displayed in Renoise toolbar.

## Note rendering in piano roll

It supports different note column effects, and it will also use different note colors, when more than one instrument was
used in the pattern.

#### Note overlapping

<img src="https://github.com/ryrun/com.dufte.SimplePianoroll.xrnx/blob/master/docs/images/noteoverlapping.png?raw=true" width="400" alt="Note overlapping" />

#### Note cut fx

<img src="https://github.com/ryrun/com.dufte.SimplePianoroll.xrnx/blob/master/docs/images/notecutfx.png?raw=true" width="400" alt="Note cut fx" />

#### Note retrigger fx

<img src="https://github.com/ryrun/com.dufte.SimplePianoroll.xrnx/blob/master/docs/images/noteretriggerfx.png?raw=true" width="400" alt="Note retrigger fx" />

#### Note delay

<img src="https://github.com/ryrun/com.dufte.SimplePianoroll.xrnx/blob/master/docs/images/notedelay.png?raw=true" width="400" alt="Note delay" />

#### Note delay for note off

<img src="https://github.com/ryrun/com.dufte.SimplePianoroll.xrnx/blob/master/docs/images/noteoffdelay.png?raw=true" width="400" alt="Note delay for note off" />

#### Different instruments in one pattern

<img src="https://github.com/ryrun/com.dufte.SimplePianoroll.xrnx/blob/master/docs/images/diffinsinpattern.png?raw=true" width="400" alt="Note delay for note off" />

## Install and Update

Download the latest version from official tool page:<br>https://www.renoise.com/tools/simple-pianoroll

Alternatively, you can download the latest build and install it by dragging the file onto Renoise (beta build):<br>https://ryrun.github.io/com.dufte.SimplePianoroll.xrnx/com.duftetools.SimplePianoroll.xrnx

Tool updater is supported, so when a new version is released, it should show you an update prompt.

More information about how you can install and update Renoise tools:

[<img src="https://img.youtube.com/vi/E3ZfSlQ8m_4/0.jpg" width="400">](https://www.youtube.com/watch?v=E3ZfSlQ8m_4)

## How to use it

### General

Everyone who is familiar with a piano roll, can use it right away. It's heavily inspired by FL, Bitwig and Reason. DAW's
which I've used in the past. Most common keyboard shortcuts of these like <kbd>ctrl+b</kbd>
or <kbd>ctrl+d</kbd> for note duplication are working here, too.

### Eraser sub mode

When you hold the mouse button on note deletion and move, you can remove others notes, too. It will internally swap to the eraser mode, you can see in the toolbar, where the pen tool icon swaps to “X”.

<img src="https://github.com/ryrun/com.dufte.SimplePianoroll.xrnx/blob/master/docs/images/eraser_mode.gif?raw=true" width="400" alt="Eraser mode" />

### Open the piano roll

There are several ways to open the piano roll. It's possible in the pattern view, matrix view, mixer view, instruments
pane and also via main menu.

#### Pattern editor

<img src="https://github.com/ryrun/com.dufte.SimplePianoroll.xrnx/blob/master/docs/images/openit.gif?raw=true" width="400" alt="Open Piano Roll in Renoise">

#### Matrix view

<img src="https://github.com/ryrun/com.dufte.SimplePianoroll.xrnx/blob/master/docs/images/editviamatrix.gif?raw=true" width="400" alt="Open Piano Roll in Renoise in the Matrix view">

### Note preview

You can preview drawn or selected notes directly. You can also play notes using the same computer keyboard keys as in
the Renoise Pattern Editor. With the preview tool, you can scroll through the pattern and hear all notes at the current
position.

In Simple Pianoroll's Phrase mode, Space starts or restarts phrase preview and
Shift+Space stops it. The timeline shows the edit cursor during preview.

### Timeline bar

With the timeline bar it is possible to set, move or remove loop areas. To draw in a loop, simply hold down the <kbd>
ctrl</kbd> key and mark the desired area with the left mouse button pressed. If the <kbd>shift</kbd> key is pressed, the
loop area can be moved. While the song is playing and the play point is outside the loop on the right, it will be moved
back into the loop automatically. Double click removes the current loop. Single click sets the editor cursor positions.

<img src="https://github.com/ryrun/com.dufte.SimplePianoroll.xrnx/blob/master/docs/images/timelineloop.gif?raw=true" alt="Showing usage of timeline" width="600">

Made a Youtube short about this, so you can see it in action:

[<img src="https://img.youtube.com/vi/Ay_wcQsvPrE/0.jpg" width="400">](https://www.youtube.com/shorts/Ay_wcQsvPrE)

### Scale highlighting

The scale button at the bottom left opens the scale highlighting dialog. Choose Manual to set the scale and root key,
Instrument to follow the instrument, or Automatic to infer a scale from the notes. Ctrl-click the button to switch
between relative major and minor when either is selected manually.

<img src="https://github.com/ryrun/com.dufte.SimplePianoroll.xrnx/blob/master/docs/images/scalehighswitch.gif?raw=true" alt="Showing usage of scale highlighting dialog" width="600">

### Ghost track

With a ghost track, you can easily set note guidelines for composing. Simply choose a track, and you will see the notes
in the piano roll background. With enabled mirroring, every note of your selected track will be spread across all
octaves. So manually copy or transpose notes across octaves is not needed anymore. There is also a button to easily
switch between the current and the ghost track.

<img src="https://github.com/ryrun/com.dufte.SimplePianoroll.xrnx/blob/master/docs/images/ghosttrack.gif?raw=true" alt="Ghost track" width="600">

#### Chord ghost track

When no ghost track target is set, you can enable the ghost chord track. It’s using the lowest note as the first note of a chord and showing your notes above it as ghost to, so you create a chord very fast. I used it alot lately for chord melodies.

<img src="https://github.com/ryrun/com.dufte.SimplePianoroll.xrnx/blob/master/docs/images/chordtrack.png?raw=true" alt="Chord track">

### Step sequencing with computer keyboard

In Renoise, you can use your computer keyboard to play notes. This is also possible in the piano roll. So, when you play
and hold notes and use the cursor keys left or right to move the edit cursor, it will create or remove notes on the
current cursor position. You can also use your midi kleyboard to play a chords and use the cursor keys to draw them,
when you have seleted the midi in device in the preferences.

<img src="https://github.com/ryrun/com.dufte.SimplePianoroll.xrnx/blob/master/docs/images/stepseq.gif?raw=true" alt="Step sequecing in Simple Pianoroll Tool for Renoise" width="600">

### Histogram

The histogram shows you note values (volume, panning, delay and pitch) of your current note selection in a simple graph.
It can be used to add randomness to your notes. It's inspired by Bitwig's powerful histogram feature.

There are 4 controls to manipulate these values:

* **Offset** is used to move the values up or down.
* **Scale** can be used to grow or shrink the spread across the x-axis. It can also be used to mirror the values via
  negative scale values.
* **Chaos** can be used to add randomness to each value.
* **Asc by Pos / Note** can be used to ascending or descending the values by note position or by note pitch.

With **Apply** the values will be written. With **Reset** the histogram controls will be set back to defaul values.

<img src="https://github.com/ryrun/com.dufte.SimplePianoroll.xrnx/blob/master/docs/images/histogram.gif?raw=true" alt="Histogram feature"  width="600">

Here a little video showing you, how you can use it:

[<img src="https://img.youtube.com/vi/zkE5SCw0TyE/0.jpg" width="400">](https://www.youtube.com/watch?v=zkE5SCw0TyE)

### Chord detection and scale degree detection

The piano roll will always try to detect chords of the current selected or played notes. It also tries to determine the
correct scale degree depending on the current scale. It can be used to unterstand music theory better and gives you more
information about the current playing notes.

<img src="https://github.com/ryrun/com.dufte.SimplePianoroll.xrnx/blob/master/docs/images/chorddetect.gif?raw=true" alt="Chord detection and scale degree detection" width="600">

### Chord stamping

With the chord stamping you can easily draw chords into the piano roll. The selected chord can be extended by further
notes
or chord inversion can be performed. If the note preview has been activated, the drawing in of chords can also be
done via step sequencing. In addition, it is possible that the drawn chords are always aligned to the currently
active scale. Finally, ChordGun chord templates can be read and used, too.

<img src="https://github.com/ryrun/com.dufte.SimplePianoroll.xrnx/blob/master/docs/images/pensettings.png?raw=true" alt="Pen settings chord stamping">

## Mouse actions

| Actions                                      |                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                 |
|----------------------------------------------|-------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Add notes                                    | Double click on a free spot in the grid<br>Alternative: While hold <kbd>alt</kbd> its just one click                                                                                                                                                                                                                                                                                                                                                                                            |
| Remove notes                                 | Double click on a note<br>Alternative: While hold <kbd>alt</kbd> its just one click                                                                                                                                                                                                                                                                                                                                                                                                             |
| Select a note                                | Click on a note.<br>*It also reads out note length and velocity of the selected note and set these values for new notes.*                                                                                                                                                                                                                                                                                                                                                                       |
| Move one note or multiple notes              | Click and drag a note. It will also move all selected notes, too.<br><br>When <kbd>alt</kbd> is holded, the notes will be moved in micro steps (using delay values). Please note, that alt + note click is note removing. So you need to click first, before you hold <kbd>alt</kbd>. Alternative: Alt click note remove can be disabled in options, so its easier to use. Using <kbd>shift</kbd> during micro step note movement, forces the note to snap into a special grid (0, 0x55, 0xaa). |
| Change note length                           | Click and hold the end of a note and move the mouse to the right. It will also increase the length of all selected notes. To decrease the note length, just move the mouse to the left. Using <kbd>alt</kbd> also allows you to change the length by micro steps                                                                                                                                                                                                                                |
| Change velocity of selected notes            | Hold <kbd>alt</kbd> and use the scroll whell                                                                                                                                                                                                                                                                                                                                                                                                                                                    |
| Preview a note                               | Click on a note or use preview mode                                                                                                                                                                                                                                                                                                                                                                                                                                                             |
| Play from mouse cursor                       | While holding <kbd>ctrl</kbd>, click on a freespot in the grid                                                                                                                                                                                                                                                                                                                                                                                                                                  |
| Play all notes from mouse cursor             | While holding <kbd>ctrl + shift</kbd>, click and hold on a freespot in the grid                                                                                                                                                                                                                                                                                                                                                                                                                 |
| Select multiple individual notes             | While holding <kbd>ctrl</kbd>, click on a note                                                                                                                                                                                                                                                                                                                                                                                                                                                  |
| Deselect individual notes in selection       | While holding <kbd>ctrl</kbd>, click on a selected note                                                                                                                                                                                                                                                                                                                                                                                                                                         |
| Deselect notes                               | Click on a free spot in the grid                                                                                                                                                                                                                                                                                                                                                                                                                                                                |
| Rectangle select notes                       | Click and hold left mouse button on a free spot, it starts to select all notes inside mouse position and start point. When you hold <kbd>shift</kbd>, the notes will be added to the current selection.                                                                                                                                                                                                                                                                                         |
| Select all notes with a specific note value  | Hold <kbd>ctrl</kbd> and click one of the notes in the piano keyboard control                                                                                                                                                                                                                                                                                                                                                                                                                   |
| Select all notes with on a specific position | Hold <kbd>ctrl</kbd> and click one of the position indicators above the piano grid                                                                                                                                                                                                                                                                                                                                                                                                              |
| Duplicate selected notes                     | Hold <kbd>shift</kbd> or <kbd>ctrl</kbd> and start dragging the selection to duplicate the notes                                                                                                                                                                                                                                                                                                                                                                                                |
| Scroll vertically                            | Use your mouse wheel above the piano roll grid or the piano roll keys on the left.                                                                                                                                                                                                                                                                                                                                                                                                              |
| Scroll horizontally                          | Use your mouse wheel and hold <kbd>alt</kbd> or <kbd>shift</kbd> or <kbd>control</kbd> above the piano roll grid or the piano roll keys on the left. Please note, some of these combinations only work, when no note is selected.                                                                                                                                                                                                                                                               |
| Quick clear of vol, pan and dly controls     | Left mouse click on the grid, when no note is selected. (can be disabled)                                                                                                                                                                                                                                                                                                                                                                                                                       |
| Set a loop range                             | Hold <kbd>ctrl</kbd> and use the mouse on the timeline bar with left mouse button to draw in a loop range                                                                                                                                                                                                                                                                                                                                                                                       |
| Move the current loop range                  | Hold <kbd>shift</kbd>, click and hold left mouse button on the current loop range and move your mouse                                                                                                                                                                                                                                                                                                                                                                                           |
| Remove the current loop range                | Double click on the timeline bar or use the loop button                                                                                                                                                                                                                                                                                                                                                                                                                                         |

## Keyboard actions

**Info:** Non handled keyboard events will be sent back to the host. So renoise default keyboard shortcuts should work.

**About AZERTY keyboard layout:** AZERTY mode in the preferences will internally convert non number keys to number keys.
So you don't need to hold <kbd>shift</kbd>.

### Nothing selected

| Keys                                                   | Description                                                                     |
|--------------------------------------------------------|---------------------------------------------------------------------------------|
| <kbd>F1</kbd>                                          | Switch to select tool                                                           |
| <kbd>F2</kbd>                                          | Switch to pen tool                                                              |
| <kbd>ctrl + F2</kbd>                                   | Open pen tool seetings dialog                                                   |
| <kbd>F3</kbd>                                          | Switch to audio preview tool                                                    |
| <kbd>up</kbd>                                          | Move in the grid upwards                                                        |
| <kbd>down</kbd>                                        | Move in the grid downwards                                                      |
| <kbd>left</kbd>                                        | Move edit position cursor leftwards, scroll when cursor get's outside the grid  |
| <kbd>right</kbd>                                       | Move edit position cursor rightwards, scroll when cursor get's outside the grid |
| <kbd>page up</kbd>                                     | Move in the grid 16 steps upwards                                               |
| <kbd>page down</kbd>                                   | Move in the grid 16 steps downwards                                             |
| <kbd>shift + up</kbd>                                  | Move in the grid 12 steps upwards                                               |
| <kbd>shift + down</kbd>                                | Move in the grid 12 steps downwards                                             |
| <kbd>shift + left</kbd>                                | Move in the grid 4 steps leftwards                                              |
| <kbd>shift + right</kbd>                               | Move in the grid 4 steps rightwards                                             |
| <kbd>ctrl + a</kbd>                                    | Select all visible notes                                                        |
| <kbd>ctrl + b</kbd> or<br><kbd>ctrl + d</kbd>          | Select all visible notes and duplicate it to the right                          |
| <kbd>ctrl + u</kbd>                                    | Select all visible notes and quick chop it                                      |
| <kbd>ctrl + 1 .. 9</kbd>                               | Set current note length                                                         |
| <kbd>ctrl + 0</kbd>                                    | Double current note length                                                      |
| <kbd>ctrl + shift + 0</kbd>                            | Halve current note length                                                       |
| <kbd>alt + m</kbd>                                     | Mute all visible notes (set volume to 0)                                        |
| <kbd>alt + h</kbd>                                     | All notes will be selected and histogram window will be opened                  |
| <kbd>alt + shift + m</kbd>                             | Unmute all visible notes (remove volume value)                                  |
| <kbd>ctrl + space</kbd> or<br><kbd>shift + space</kbd> | Play from edit cursor position                                                  |
| <kbd>ctrl + p</kbd>                                    | Show preferences                                                                |****

### One or more notes selected

| Keys                                                                                                         | Description                                                                                  |
|--------------------------------------------------------------------------------------------------------------|----------------------------------------------------------------------------------------------|
| <kbd>ctrl + space</kbd>                                                                                      | Play selection                                                                               |
| <kbd>ctrl + b</kbd> or<br><kbd>ctrl + d</kbd>                                                                | Duplicate selected notes to the right                                                        |
| <kbd>ctrl + u</kbd>                                                                                          | Quick chop all selected notes                                                                |
| <kbd>ctrl + 1 .. 9</kbd>                                                                                     | Set current note length and for very selected note                                           |
| <kbd>ctrl + 0</kbd>                                                                                          | Double current note length and for very selected note                                        |
| <kbd>ctrl + shift + 0</kbd>                                                                                  | Halve current note length and for very selected note                                         |
| <kbd>ctrl + c</kbd>                                                                                          | Copy selected notes to internal clipboard                                                    |
| <kbd>ctrl + x</kbd>                                                                                          | Cut selected notes to internal clipboard                                                     |
| <kbd>ctrl + v</kbd>                                                                                          | Paste notes to the last click grid position                                                  |
| <kbd>alt + n</kbd>                                                                                           | Match note value to the first selected one                                                   |
| <kbd>alt + m</kbd>                                                                                           | Mute selected notes (set volume to 0)                                                        |
| <kbd>alt + h</kbd>                                                                                           | Histogram window will be opened                                                              |
| <kbd>alt + shift + m</kbd>                                                                                   | Unmute selected notes (remove volume value)                                                  |
| <kbd>alt + left</kbd> or<br><kbd>alt + right</kbd> or<br><kbd>alt + up</kbd> or<br><kbd>alt + down</kbd><br> | Move note selection. When <kbd>shift</kbd> is holded, it add notes to the current selection. |
| <kbd>up</kbd>                                                                                                | Transpose note 1 semitone up                                                                 |
| <kbd>down</kbd>                                                                                              | Transpose note 1 semitone down                                                               |
| <kbd>shift + up</kbd>                                                                                        | Transpose note 12 semitones up                                                               |
| <kbd>shift + down</kbd>                                                                                      | Transpose note 12 semitones down                                                             |
| <kbd>ctrl + shift + up</kbd>                                                                                 | Transpose note 7 semitones up                                                                |
| <kbd>ctrl + shift + down</kbd>                                                                               | Transpose note 7 semitones down                                                              |
| <kbd>ctrl + up</kbd>                                                                                         | Transpose note 1 semitone up but stay in scale                                               |
| <kbd>ctrl + down</kbd>                                                                                       | Transpose note 1 semitone down but stay in scale                                             |
| <kbd>ctrl + shift + up</kbd>                                                                                 | Transpose note 12 semitone up but stay in scale                                              |
| <kbd>ctrl + shift + down</kbd>                                                                               | Transpose note 12 semitone down but stay in scale                                            |
| <kbd>left</kbd>                                                                                              | Move note 1 step left                                                                        |
| <kbd>right</kbd>                                                                                             | Move note 1 step right                                                                       |
| <kbd>shift + left</kbd>                                                                                      | Move note 4 steps left                                                                       |
| <kbd>shift + right</kbd>                                                                                     | Move note 4 steps right                                                                      |
| <kbd>ctrl + alt + left</kbd>                                                                                 | Move note 1 micro steps left (using note delay)                                              |
| <kbd>ctrl + alt + right</kbd>                                                                                | Move note 1 micro steps right (using note delay)                                             |
| <kbd>ctrl + left</kbd>                                                                                       | Increase note length by 1                                                                    |
| <kbd>ctrl + right</kbd>                                                                                      | Decrease note length by 1                                                                    |
| <kbd>ctrl + shift + left</kbd>                                                                               | Increase note length by 1 micro step                                                         |
| <kbd>ctrl + shift + right</kbd>                                                                              | Decrease note length by 1 micro step                                                         |
| <kbd>shift + i</kbd>                                                                                         | Invert note selection                                                                        |
| <kbd>del</kbd> or <kbd>backspace</kbd>                                                                       | Remove selected notes                                                                        |
| <kbd>esc</kbd>                                                                                               | Deselect all notes                                                                           |
| <kbd>ctrl + shift + r</kbd>                                                                                  | Randomly deselect all notes                                                                  |

## Inbuilt additional tools

I've added some of my internal tools, which improved my workflow in Renoise alot.
I don't want to mantain more than one tool, so I've added them to this tool instead.
The context menu ones are optional and disabled by default. You need to enable them in the piano roll settings (restart of Renoise is needed).

[<img src="https://img.youtube.com/vi/TYaiSegnP9A/0.jpg" width="400">](https://www.youtube.com/watch?v=TYaiSegnP9A)

### Sample Editor - Fit sample to beat sync ...

This tool helps you to calculate the correct beat sync value for timestretching of loops and set it. It tries to detect
the correct BPM by the sample length in samples. Please note that the beat sync value also use your lines per beat song
parameter. So this parameter shouldn't be automated in your song.
When you select a part of your sample (from snare to snare) to manually select a 4 bar loop, because the sample is longer,
it's using the selection length for calculation.
It'll also extend the sample, when the calculated beat sync value is not a whole number.
Float numbers for the beat sync parameter is currently not supported in Renoise.

<img src="https://github.com/ryrun/com.dufte.SimplePianoroll.xrnx/blob/master/docs/images/beatsynccalc.png?raw=true" width="400">

#### Sample Editor - Fit sample to beat sync (Song BPM)

Instead of calculate the correct BPM of a sample, it uses the current Song BPM.
You can use it for one shot synth for pitch shifting.
Or you can create some glitchy sounds, when you automate the line per beat parameter of your song.
Set a quite high LPB value, 16 for example. Then just load some drum sounds like kick / snare and hihats.
Apply the "Fit sample to beat sync (Song BPM)" to each drum sample.
Now create a simple drum pattern and use the ZLxx parameter to automate / change the line per beats in some parts of your loop.

This idea is inspired by a song from suunk. Here is a good interview about his technique:
[<img src="https://img.youtube.com/vi/G0ZRMnpBh1M/0.jpg" width="400">](https://www.youtube.com/watch?v=G0ZRMnpBh1M)

### Sample Editor - Align sample selection to beat

This tool helps you to align swoops or risers in your song. You set the selection cursor to a point of your riser sample,
where the crash would hit, and then you choose how many lines you would use for the "rising"-part fit in.
So, when you choose 32 lines, the "tail" part of the riser should be played from line 33.
This can also be used on reverse crash samples, when you want to have it exaclty 32 lines long for your song.

### Instrument box - Change instruments global pitch

With this function it's possible to change the instrument pitch of several instrument at once.
Because of the current API limitations, it's not possible to use the instrument selection.
Instead, its using empty instruments as selection borders.
So, when you group your instruments and want to change the pitch of these in one step, it's possible now.

<img src="https://github.com/ryrun/com.dufte.SimplePianoroll.xrnx/blob/master/docs/images/globalpitchinstr.png?raw=true" width="400">

### Matrix view - Duplicate content

I often want to duplicate a whole pattern.
So a 64 pattern can be enlarged to a 128 pattern and the content will be duplicated.
Just right-click on a pattern and choose "Duplicate content ...".

### Useful global keyboard shortcuts

Some useful keyboard shortcuts for mixing and analysing.
These can be found under "Global \ Simple Pianoroll - Workflow Tools".
Supported plugins are currently limited. Other plugins can be added via feature requests.

<img src="https://github.com/ryrun/com.dufte.SimplePianoroll.xrnx/blob/master/docs/images/keyshortcuts.png?raw=true" width="400">

#### Audio reference switch

Switch between Renoise song and a Reference song in your plugin on a master channel.
Supported plugins currently are:

* MeldaProduction: MCompare
* Plugin Alliance: ADPTR MetricAB

#### Sub Filter switch

Enable / disable sub only filter on master channel for checking sub frequencies.
Supported plugins currently are:

* MeldaProduction: MCompare
* Plugin Alliance: ADPTR MetricAB

#### Show / Hide Analyzer

Show or Hide the audio analyzer plugin on the master channel.
Supported plugins currently are:

* Voxengo: SPAN
* Plugin Alliance: ADPTR MetricAB

#### Show / Hide Waveform Analyzer

Show or Hide the waveform analyzer plugin on the master channel.
Supported plugins currently are:

* Xfer Records: LFOTool_x64
* Cableguys: ShaperBox 3

### Other tools via main menu

#### Upgrade filters of all instruments

A small tool to upgrade old Renoise filters in instruments to the new one.
Can also be used to enable anti aliasing in all samples.

## Renoise Lua API wishlist

- **Start, stop, and track preview for a specific phrase.** Let tools preview a
  phrase by instrument and phrase index without changing the instrument's
  playback mode or program. Expose which phrase is playing and its current line
  so the cursor can follow loops, shuffle, and tempo changes.
- **Preview an instrument note with phrase playback bypassed for that trigger.**
  Add a per-call option to `trigger_instrument_note_on`.
  To audition a single note in Phrase mode today, the tool briefly sets the
  instrument's phrase playback to Off and then restores its original settings.
  [Renoise Song API](https://renoise.github.io/xrnx/API/renoise/renoise.Song.html#trigger_instrument_note_on)
- **Read the Instrument Box multi-selection.** Expose the selected instrument
  indices. The global pitch tool currently infers a range from neighboring
  occupied slots and could transpose instruments outside the selection.
  [Renoise Song API](https://renoise.github.io/xrnx/API/renoise/renoise.Song.html#selected_instrument_index)
- **Update a custom dialog title.** Let tools change the title of an open dialog
  so it can reflect the current pattern and track.
  [Renoise Dialog API](https://renoise.github.io/xrnx/API/renoise/renoise.Dialog.html)
- **Bold submenu labels when they contain the current selection.** In
  `renoise.app():show_menu()`, automatically display a submenu label in bold
  when it contains an entry with `selected = true`. For example, selecting
  Pentatonic Major should bold its parent, “5-tone Scales”, as in Renoise’s
  native instrument scale menu.
- **Draw and measure text on a Canvas.** Support font size, color, and text
  measurement so tools can center labels such as `MASTER TRACK`,
  `SEND TRACK`, and `PHRASE SCRIPT` without drawing their own glyphs.

### Canvas redraw and compositing performance

Simple Pianoroll scrolls an opaque, buffered Canvas by moving its origin.
It redraws the buffer when the viewport leaves it or the content changes.
The expensive case is rebuilding an approximately 1568 × 810 view-pixel
background for a 1024 × 630 viewport, including 1 px grid lines, beat lines
and shaded bars. These measurements came from **Song Sequence** with the
Note Lane and Ghost Track hidden. Values are from `os.clock()` inside the
Lua callback unless stated otherwise.

| Observation | Measurement |
| --- | --- |
| Same grid size and 64 visible tracker lines | Windows, Renoise 3.5.3: roughly 34 ms median and 35–45 ms p95 per grid callback. macOS, Renoise 3.5.4: 13 ms median and 16.25 ms p95. Different machines and Renoise versions make this an observation, not an OS-only benchmark. |
| Work inside the callback | Base lines and beat/bar drawing accounted for roughly 25 ms on Windows and 9 ms on macOS, using the sum of the section medians. Pattern reading and note-button layout were measured separately and took much less time. |
| Rectangle vs. stroke | Narrow, pixel-aligned `fill_rect()` calls performed better than individual path strokes in the Windows trials. Batching strokes was slower in the recorded runs. Batching rectangle fills gave a lower median in one run but worsened p95. |
| Hard-stop gradients | On Windows, replacing the vertical line passes with gradients raised the median grid callback from 34 ms to 215.75 ms in the same Dev build. |
| File-backed bitmap prototype | On Windows, building, writing, and assigning an opaque BMP took 26 ms median, of which assigning the bitmap took 14.5 ms. The maintainer's macOS test found the bitmap slower than Canvas. We kept Canvas. The bitmap timing did not include any asynchronous texture upload. |

**Requested improvements**

- **Speed up many small opaque primitives on Canvas.** Please profile
  1 px aligned `fill_rect()` operations and short horizontal or vertical
  strokes on an opaque background at the same canvas size and UI scale on
  both platforms. Add a native bulk operation such as `fill_rects(rects)`
  so Lua tools can submit multiple rectangles of the current fill color in
  one call. A fast path for opaque, pixel-aligned rectangles could write
  directly to the Canvas pixel buffer while preserving clipping and draw
  order. Grid-like tools could submit one batch per color pass.
- **Measure cached transparent Canvas composition separately.** A Windows
  user reported that a large visible transparent Canvas can affect UI
  performance even without another render callback. Our measurements above
  isolate an opaque background and do not verify that report. A useful
  separate test moves an already rendered view with a large transparent
  overlay hidden and then visible, checking callback counts and native frame
  times independently.
- **Expose a developer timing breakdown for Canvas.** Separate Lua callback
  and drawing-command costs from rasterization, texture upload, and native
  presentation. A buffer-based image API would also let tools test pixel
  uploads without first writing and decoding a temporary image file.

**Reproduce without Simple Pianoroll.** Run the [standalone Canvas PoC](tests/canvas_perf_poc.lua)
from Renoise's Scripting Terminal with
`dofile("/absolute/path/to/tests/canvas_perf_poc.lua")`. Choose a drawing
method and click **Measure 30 renders**. The report gives the count, median,
p95, and maximum. Use the same Renoise version, UI scaling and display
settings where possible. For the composition test, drag the slider with
**Transparent overlay** off and on. **Print render counts** checks whether
the Canvas callbacks ran again. Use a native profiler or frame capture to
compare presentation. Neither callback counts nor `os.clock()` measure frame
presentation, and `os.clock()` semantics can differ across platforms.

## Developer guide

Renoise loads `main.lua` from the tool bundle. It initializes one set of modules
and registers the menu entries and keybindings. The first lines of each module
show which other modules it uses.

| To change | Start here |
| --- | --- |
| Pattern reading, Note-Offs, or note column allocation | [pattern.lua](pianoroll/pattern.lua) |
| Note operations or selection | [editor.lua](pianoroll/editor.lua), [selection.lua](pianoroll/selection.lua) |
| Mouse, keyboard, or MIDI input | [mouse.lua](pianoroll/mouse.lua), [input.lua](pianoroll/input.lua) |
| Histogram controls or value calculations | [histogram.lua](pianoroll/histogram.lua), [histogram_values.lua](pianoroll/histogram_values.lua) |
| Note preview or voice cleanup | [preview.lua](pianoroll/preview.lua) |
| Grid, timeline, toolbar, or settings dialogs | [ui/](pianoroll/ui/) |
| Window lifecycle, song changes, and Renoise observers | [session.lua](pianoroll/session.lua) |

Use `make install` to copy the source to the configured Renoise tools folder,
`make watch` to copy changes as you edit, or `make package` to create a single
installable XRNX. Set `TARGET_DIR` to install into a different tools folder.

Development builds enable Renoise's Auto Reload. With `make watch` running,
save a Lua change and return focus to Renoise to reload the tool. A running
installation may need **Tools → Reload All Tools** once to pick up the new
setting. Stable XRNX packages leave Auto Reload disabled.

### Testing

Run `make test` from the repository root with LuaJIT, `zip`, and `unzip`
installed. Use `make test LUAJIT=/path/to/luajit` for a custom LuaJIT executable.
The suite checks tool registration, pattern decoding, note redraws, histogram
calculations, and preview events against Lua stand-ins for the Renoise API.
It also tests installation and packing in a temporary directory. GitHub
Actions runs the same command on pushes and pull requests.

Use the [Renoise test checklist](tests/renoise.md) for integration checks in
the host application.
