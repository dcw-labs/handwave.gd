# Quick start

This guide tells you how to use each tool of handwave.gd in a running game. Each step is one action.

Words in this guide:

- **Node:** one object in the game: a prop, a sprite, a light, a 2D object or a UI widget.
- **Lock:** select a node. A locked node shows its card and its handles.
- **Patch:** the file `handwave_patch.json`. It holds your live changes. Your agent or the Godot editor reads it.
- **Pin:** a note that you attach to a place in the game. Your agent or the Godot editor reads it.
- **Handwave folder:** the folder that holds the patch and the pins. In a project, it is `.handwave/`.

## 0. Install

1. Get the handwave.gd repository.
2. Run `python3 handwave_gd/addons/handwave_gd/cli/handwave.py init <your project folder>`.
3. Start the game.

You do not write code or settings. handwave.gd finds the camera, the player, the floor, the props and the
characters of your project.

## 1. Mark a moment and open the HUD

1. Start the game in a debug build.
2. When you see a problem, push `F4`. The game saves a picture of the screen and your position. The game does
   not stop. A message shows: `Moment saved · Add note`.
3. Click `Add note` to write a note. If you do not click it, the moment stays saved.
4. Push `F2`. A small bar opens: `Mark moment`, `Pin object`, `Review pins (N)`, `Tools`. The game keeps all its
   keys and clicks.
5. Click `Pin object`, then click a thing in the game to attach a note to it.
6. Click `Review pins (N)` to see your pins.
7. Click `Tools` to open all the tools. The steps below use `Tools`. handwave.gd remembers this selection.
   Click `Playtest` to go back to the small bar.

Your project can set a different key or a gamepad button for `F4`: add the input action
`handwave_mark_moment` in the Input Map.

## 1a. Look and lock

1. Push `F2` and click `Tools`. The game continues to run and keeps its keys, but not `Space`, `1`, `2` and
   `4`. This mode is Peek.
3. Move the pointer above a node. The card at the top right shows its name, its source line and its light.
4. Click the node. The node is locked. The card shows `LOCKED` and the handles appear.
5. Hold `Alt` and click to lock the node behind the first node.
6. Push `Esc` to release the node.
7. Push `F2` again to close the HUD.
8. Push `F1` to show the help card. Push `F1` or `Esc` to close it.

If your game hides the mouse pointer, `F2` shows it. When you close the HUD, your game gets its mouse mode back.
In a 2D game or a menu, the HUD shows only the tools that work there.

When the HUD is closed, handwave.gd does no work in each frame.

## 1b. Try the full loop in the demo

The demo has a crate that hangs above the floor. You can walk below it.

1. Start the demo: `godot --path demo`.
2. Hold `Ctrl` and click the crate. Type `I can walk underneath this`. Push `Enter`.
3. Push `F2`. Click `Review pins (1)`. Click `Export playtest…`. A `.zip` file is on the Desktop.
4. Open the demo in the Godot editor. Open the `Handwave` panel at the bottom. Click the `Pins` tab.
5. Click `Import playtest…` and select the `.zip` file.
6. Double-click the note. The editor opens `demo_main.tscn` and selects `FloatingCrate`.
7. In the Inspector, set `y` of `Position` to 0. Push `Ctrl+S`.
8. Click `Resolve`.

## 2. StageCam (`Space`)

Peek has no fly camera. Use the StageCam to fly, or scrub (`F3`) to step through time.

1. Push `Space`. The game stops. A free camera replaces the game camera.
2. Hold the right mouse button. Push `W` `A` `S` `D` to move, `Q` to go down and `E` to go up.
3. Move the mouse to look. Hold `Shift` to fly faster. Turn the wheel to change the speed.
4. Push `Home` to go back to the position of the game camera.
5. Push `Space` again. The game camera returns and the game continues.

In the StageCam, these keys operate the tools: `L` `H` `O` `M` `C` `G` `P` `B`.

## 3. Move, drop, turn and size

Lock a node first. Each change goes into the patch.

| To do this | Do this |
|---|---|
| Move on one axis | Drag an arrow |
| Move on the floor | Drag the square |
| Turn | Drag the ring |
| Turn in steps of 15 degrees | Hold `Shift` and drag the ring |
| Turn in steps of 5, 15, 45 or 90 degrees | Click `Snap Off` in the strip at the top until it shows the step. Then drag a ring |
| Stand a flat thing up | Click `Flip +90` on the card, or drag the red ring |
| Move a copy and keep the node | Hold `Alt` and drag an arrow or the square |
| Change the size | Drag the gold knob, or move the `Size` slider on the card, or turn the wheel above the handles |
| Set the size to 1 | Click `1x` on the card |
| Put the node on the surface below it (a table, a shelf) | Click `G Drop` (in the StageCam: push `G`) |
| Put the node on the ground | In the StageCam: push `Shift+G` |
| Pick the node up and put it down somewhere else | Click `Carry` on the card (in the StageCam: push `R`), point where it goes and click. Turn the wheel to turn it. Right-click or `Esc` puts it back |
| Check that the player fits through a door or under a beam | Click `Measure` in the strip (in the StageCam: push `U`), then click both sides. The line reads `PASS`, `TIGHT` or `BLOCKED` (or `CLEAR` or `LOW` for headroom) |
| Move in small steps | In the StageCam: push the arrow keys, `PgUp` and `PgDn` |
| Turn in steps | In the StageCam: push `,` or `.` |
| Make a copy | Push `Ctrl+D`, or click `Dup` |
| Turn a thing to face the other way | Push `V`, or click `Flip 180` |

Push `Ctrl+Z` to undo a change. Push `Ctrl+Y` to do it again. `Revert` and `Revert Scene` put the node back
exactly as the game built it: its place, its turn and its size.

A short click on a handle does not move the node. Move the mouse more than 4 pixels to start a drag.

## 4. Add a prop (`+ Prop`) and use tags

1. Click `+ Prop` in the bar at the bottom. The shelf opens at the left.
2. Type a name in the filter to find an asset. Type `#` and a tag to filter by tag, for example `#tavern`.
3. Click a category or a tag pill to show fewer assets. Click `In Scene` to show only the props and lights that
   are in this room now. A new copy has the same size as the copies in the room.
4. Click an asset. A preview follows the pointer.
5. Push `Q` or `E` to turn the preview. Push `R` or `F` to change its height.
6. To put a prop on a wall, push `N` and point at the wall. The preview turns to the wall and touches it. For a
   wall lamp, a painting, a sign, a banner or a mirror, this mode is on at the start.
7. Click to put the prop in the game. Hold `Shift` and click to put it and keep the preview.
8. Click the right mouse button, or push `Esc`, to cancel.
9. Click `+#` on a shelf row to add a tag of your own to that asset.

A new prop is solid: the player cannot walk through it. To change that, lock the prop and click `Solid: On`
on its card. The button then shows `Solid: Off`. You can do this for a prop that the game built, too.

`+ Actor` adds a character. `Swap` on the card replaces a locked prop with a different asset.

## 5. Delete, hide and revert

Lock a node first.

| Button | Key | Result |
|---|---|---|
| `Delete` | `Del` or `Backspace` | The node is removed. Your agent can then remove it from the scene file. |
| `Hide` | none | The node is not shown. It stays in the scene. Click `Hide` again to show it. |
| `Revert` | none | The changes that you made to this node are removed. The node is as the game built it. |
| `Solid: On` / `Solid: Off` | none | The player can, or cannot, walk through the prop. |

- A deleted node is not shown, does not collide and cannot be clicked.
- You can delete one piece of a batch (one box of many that the game draws as one node). Only that piece goes.
- The strip at the top shows `Deleted (N)`. Click it to put all deleted nodes of the scene back.
- `Ctrl+Z` puts a deleted node back.
- `Revert Scene` in the bar removes all changes of the scene. Click it two times in 3 seconds.
- `Del` and `Backspace` do not delete a node while you type in a text box.

To stop the game's sound, click `Mute` in the strip at the top, or push `Ctrl+M`. The button shows `Muted`.
Click it again to hear the game.

## 6. Lights and flicker

1. Click `+ Light`. A light follows the pointer. Click to put it in the game.
2. Lock a light. The light drawer opens above the bar.
3. Move `Energy`, `Range` and `Atten` to set the light.
4. Click a color square, or click the picker, to set the color. Click `Shadow` to set the shadow on or off.
5. Move `Flicker` above 0 to make the light flicker. Move `Speed Hz` to set the speed.
6. Click `Candle`, `Torch` or `Lightning` to set the type of flicker.
7. Click `L Light` to show the range rings of all lights. Click `H Heat` to show the light on the floor.
8. Click `Copy` to keep the settings of this light. Lock a different light and click `Paste` to give it the same
   settings.
9. Drag a lamp prop. The light near the lamp moves with it. A cyan line shows which light. Hold `Alt` to move the
   lamp without the light.

The card shows the light at the place that you point at. A hover reading has no shadow test. Click to lock the
node and get the full reading.

## 7. Pins

1. Hold `Ctrl` and click a place in the game. A note box opens.
2. Type the note. Click a tag pill if it applies. Push `Enter`.
3. The pin shows as a numbered disc. Your agent reads the pin with `handwave.py pins --open`.
4. Click `Pins (N)` in the strip to open the list of pins. In the small bar, the button is `Review pins (N)`.
5. When your agent resolves a pin, the pin goes off the screen.
6. Click `Show Done` to show the resolved pins and the replies of your agent.
7. Click `Archive Done (M)` to move the resolved pins into `annotations_archive.json`.
8. Hold `Ctrl` and click the right mouse button on a disc to delete that pin.

`B Issue` saves a ticket with a picture and the camera position.

The small bar shows only your pins. If an agent made pins, the list has a `QA Agent (N)` button. Click it to
read them. Click one of them to show its disc in the game. Click `All` to show all discs.

To send your pins to the developer, click `Export playtest…` at the bottom of the list. The line next to it
gives the number of pins, pictures and scene changes. The game writes one `.zip` file on the Desktop and shows
its path.

### Walk back to a pin

In the demo, pin the floating crate, walk away, then choose **Review pins → Guide**. Close the bar with `F2`.
Turn away from the crate to see a gold arrow at the edge of the screen. Turn back to see a diamond above
the spot you clicked. The distance counts down as you walk. Open `F2` and click **Stop beacon** to clear it.

The same button works on a pending Todo step or an Ask reply that points to a pin or target in this 3D room.
A moment points back to where you stood. A named target follows the object as it moves.

### Follow a playtest

Press `F6`, click **Live Track**, then close Ask and keep playing. The strip shows your coordinates.
Run `handwave.py state` to see what the game shared. With the bar closed the game writes changes at most
once a second. Choose **F6 → Stop tracking** to clear the sample immediately. Every run starts with tracking off.

## 8. Overlap

1. Click `O Overlap`. Red shapes on the floor show props that cut into each other.
2. Lock a prop. The card shows how deep it cuts into the other prop.
3. Click `C Clear` to move the locked prop out of the other prop.
4. Click `Shift+C Part N Neighbours` to keep the locked prop and move the other props.
5. Magenta shapes show props that float above the surface below them, or that are below the floor. The pill shows
   the number: `O Overlap 2 · Float 3`.
6. Click `▶` or `◀` to go to each problem. Push `G` to drop a floating prop.

## 9. Matte

Matte shows the edge pixels of a sprite. Use it to find a bright or dark line around a sprite.

1. Click `M Matte`.
2. Move the pointer to the edge of a sprite. The card shows 9 x 9 pixels, their color and their alpha.
3. Pixels with a magenta ring are fringe pixels. They can show as a line around the sprite.
4. If the pointer is on a 3D mesh, the card shows: `Hover a 2D or 3D sprite to inspect edge pixels.` A mesh has no
   sprite edge. Move the pointer to a sprite.

## 10. Scrub (`F3`)

1. Push `F3`. The game stops on this frame. The Replay strip opens at the bottom.
2. Push `[` or `]` to go one frame back or forward. Hold `Shift` to go ten frames.
3. Push `,` or `.` to go to the frame before or after a change.
4. Push `Space` to play the frames.
5. Click or drag on the timeline to go to a frame.
6. Push `P` to pin this frame.
7. Push `F3` or `Esc` to go back to the live game.

## 11. Wire: zones, behavior and paths

Use Wire to tell the game what a place or a node does.

To learn Wire in two minutes, start the demo (`demo/`) and click `Try the lantern` on the bar at the top. The
bar tells you each step: walk into the amber zone, change its target, walk into it again, undo. Click `Skip` to
stop at any step.

1. Click `4 Wire` in the strip. The game shows each trigger zone, each point, each path and each wire.
2. Click `+ Zone` in the bar. Click `Box`, `Sphere` or `Point`. Click the place in the game.
3. Drag the arrows to move the zone. Drag a gold handle on a face of the zone to change its size.
4. The Behavior drawer opens above the bar. Its first line is the behavior as one sentence, for example
   `When the player enters -> Turn off -> Target Lantern`.
5. To make a light switch in one step, click `Switch a light when I enter` in the `Recipe` row. Move the pointer
   above a light. The game shows what a click will do: `When you enter this zone, it toggles HearthFire.` Click
   the light. The role, the action and the target are set together. `Ctrl+Z` removes all three.
6. Above a node that is not a light, the recipe shows the cause, for example `Table cannot toggle a light.` A
   click there changes nothing. Push `Esc` to cancel. If the `Recipe` pill is dim, no node of your game can take
   the action. Point at the pill to read what is missing.
7. To add a new light and wire it in one step, lock a trigger zone. Move the pointer above the floor. Push `L`.
   A new light appears 1.6 m above that place, and the zone toggles it. The drawer shows this key on the pill
   `Place wired light at cursor [L]`. `Ctrl+Z` removes the light and the wire together. Walk into the zone to
   see the light switch. If you click the pill, the light follows the pointer: click the place.
8. For a different behavior, click a `Start as` pill, for example `Door / Portal` or `Step Trigger`. This sets
   the role.
9. Click an `Action` pill, or type an action. Push `Enter`.
10. Click `Pick` (or push `K`). Click the node that the zone acts on. The game writes its name in `Target`.
11. Look at the wire and at the words after `Target`. A green `✓` shows that the game can do the action on that
    node. Amber `Metadata only` shows that the node is there, but the game has no code for this action on it.
    Red `missing target` shows that no node has that name: click `Choose replacement`, then click a node.
12. Click `▶ Try action`. The game does the action now and tells you the result, for example
    `Lantern turned off`. A pulse moves along the wire. On a `Metadata only` wire the button is `Show wire`: it
    shows the wire and the cause, and the game does nothing.
13. `Try action` does the action directly. To test the trigger itself, walk the player into the zone.
14. To move a wire, click `Change target`. The old wire stays on the screen while you point. Click the new
    node. Click `Undo target` (or push `Ctrl+Z`) to put the wire back on the old node.
15. Read the three rows below the sentence. `Fired by` shows each node that has a wire to this node. `Affects`
    shows the node that this node acts on. `Signals` shows the Godot signal connections of this node. You cannot
    change `Signals` here.
16. Click `Details` to set the `Id`, `Once` and `Note`. Type a name and a value, then click `+ Param`, to add a
    parameter.
17. To set the behavior of a prop or a character, lock it. In a different mode, click `Wire` on its card.
18. To make a path, click the `Patrol Route` pill or `+ Waypoints`. Click each place of the path in the game.
    Push `Esc` to stop.
19. Drag a numbered point to move it. Click `− Last` to remove the last point. Click `Clear` to remove the path.

Your agent writes the zones and the behavior into the scene file with `handwave.py promote "<scene>" --apply`.
Your agent reads each wire with `handwave.py wires`.

## 11a. Proposals from your agent

Your agent can show a change before it makes the change.

1. Keep Handwave open (`F2`). A gold ghost shows each thing that the agent proposes. A card shows the note.
2. Look at the ghosts. A red box is a node that the agent wants to delete. Dashes show where a node moves.
3. Click `Accept` to apply the proposal. Push `Ctrl+Z` to remove it again.
4. Click `Tweak` to apply the proposal and lock its first node. Drag the handles to complete the change.
5. Click `Dismiss` to reject the proposal. The game changes nothing.

## 12. Compare and review your changes

1. Hold `` ` `` (the backtick key). The game shows the scene without your changes. Release the key to see your
   changes again.
2. Click `Edits (N)` in the bar. A list shows each change of this scene.
3. Click `⌖` on a row to go to that node. Click `×` on a row to remove that change.

## 13. Give the changes to your agent

1. Tell your agent that the scene is ready.
2. Your agent runs `handwave.py promote "<scene>"`. It shows the changes as a diff of the scene file.
3. Your agent runs `handwave.py promote "<scene>" --apply`. It writes moved, added and deleted nodes into the
   scene file.
4. Your agent runs `handwave.py clear "<scene>"`. The patch is empty for that scene.

If you do not use an agent, do section 14.

## 14. Pure Godot workflow (no AI or CLI required)

You do this procedure in the Godot editor. You do not use an agent, Python or a terminal.

The tester does these steps:

1. Start a debug build of the game.
2. Push `F4` at each problem, or attach a pin to the thing (sections 1 and 7).
3. If you also change the level: push `F2`, click `Tools`, then move props, change lights, add props and zones,
   and connect zones to their targets (sections 3 to 11).
4. Push `F2`. Click `Review pins (N)`. Click `Export playtest…`.
5. Send the `.zip` file to the developer. Its path is in the message on the screen.

The developer does these steps:

1. Open the project in the Godot editor.
2. Click `Handwave` at the bottom of the editor. The `Pins` tab opens.
3. Click `Import playtest…`. Select the `.zip` file from the tester. Then click the `Scene Edits` tab.
4. Read the status line. It gives the number of pins and changes that the import added.
5. Click a change in the list. The panel shows the value before and the value after.
6. Click `Focus`. The editor opens the scene, selects the node and shows it in the 3D view.
   A change with the label `Runtime Patch (applies live on play)` is in a place that a script builds. No scene
   file holds it, and the game applies it each time you play. `Focus` opens the scene that the project names
   for the place, or the script line that builds the node. `Apply` does not write such a change.
7. To accept the change, click `Apply`. The editor writes the change into the open scene.
8. To accept all changes of the open scene, click `Apply All (This Scene)`.
9. To reject the change, click `Discard`. The scene file does not change.
10. Push `Ctrl+S` to save the scene.

Obey these rules:

- `Apply` removes the change from the patch. This is necessary: the game applies the patch on top of the scene.
- `Ctrl+Z` after `Apply` removes the change from the scene. It does not put the change back in the patch.
- `Discard` removes the change from the patch only.
- Before each `Apply`, `Discard` and import, the editor copies the patch into the `history` folder in the
  handwave folder. To get a change back, click `Import playtest…` and select a file from `history`.
- A dim row cannot be applied. Its `State` column gives the cause. Such a change stays in the patch.
- The `Pins` tab shows the notes from the tester. Click `Resolve` when a note is done.

The keys, the files and the commands in full: [README.md](../README.md) and [SKILL.md](../SKILL.md).
