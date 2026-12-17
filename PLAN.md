# Blocking roadmap

Use Blocking to answer three questions before moving gear around the apartment. Where can the tripod fit? What will the Canon R6 see through the 24–105 mm lens? Where should the Nanlite FS-300B and softbox go?

**Phase 8 is implemented.** [Cinematography](README.md#time-the-cast-and-focus) puts cast paths, focus pulls and camera moves on one timeline. [Studio Loft](README.md#play-with-the-studio-loft) shows modular seating, a lighting setup and the new room finishes. [On set](README.md#on-set) connects planned setups to a take log and continuity stills. [Shoot Plan](README.md#plan-the-shoot) organizes scenes and shots, previews a sequence and exports storyboards, setup sheets and movies. [Cinematic rendering](README.md#cinematic-rendering) adds global illumination, reflections and PNGs up to 4K. The [M5 Pro hardware review](Benchmarks/README.md#m5-pro-hardware-results) confirmed that Metal passed the moving preview checks on both sets. The [user guide](README.md) covers the current build.

## Rendering and lighting checkpoint

- [x] Measure orbit frames and sharp render times in the [example apartment](Examples/Apartment.json). The 928 px CPU preview met the 16.7 ms target in the development test. See the [timings and comparison method](Benchmarks/README.md).
- [x] Add a Metal moving preview with an automatic CPU fallback. Keep the stationary image, camera monitor and exports on the CPU.
- [x] Check the preview buffers, silhouettes and picking on the CPU. Compare the original studio, set lighting, Two-shot and Morgan frames. One channel of one Morgan pixel changed by 1 out of 255.
- [x] Light a seated subject with a wall TV and table lamp. Compare [four matched frames](Examples/Practical-lights.png) with the camera, key and daylight held fixed.
- [x] Confirm shader compilation, image agreement and orbit timings on the M5 Pro. All 539 object picks matched. Both sets passed the image checks and stayed within the 16.7 ms target at the 95th percentile.

## Recommended next steps

1. Try the [six-shot plan](Examples/Shoot-plan.json) on the filming Mac. Check the printed positions and equipment counts. Switch to **On set**, log two R6 clips and compare a frame grab with the plan.
2. Choose **File → Open Example → TV and Lamp** and recreate the lighting with the R6. Hold exposure and white balance fixed and compare the face with each source on and off. Adjust the relative output model using those observations.
3. Measure the FS-300B with the actual softbox at two distances. Enter the lux readings and check a third distance. Compare the direct-light estimate with the R6 and a real meter.

## Phase 1 — Build and dress the set

- [x] Switch between the floor plan and 3D room with drag-and-drop placement, keyboard shortcuts and trackpad controls.
- [x] Draw connected rooms with custom outlines, doors and adjustable windows.
- [x] Add furniture, appliances, decorations and props. Stack objects and customize colors and textures.
- [x] Pose multiple people, customize clothing and appearance, and choose who the camera and lights follow.
- [x] Import Wavefront OBJ geometry and embed it in saved projects.
- [x] Enter feet and inches, snap room corners to one inch, and [mount a TV on a wall](Examples/Wall-TV.png).

## Phase 2 — Preview the camera

- [x] Turn and tilt the R6 in either view. Save manual aim or follow the tracked subject.
- [x] Adjust tripod height in 3D or enter the lens height in feet and inches.

- [x] Adjust focal length and sensor crop in the R6 preview.

- [x] Add aperture, subject and manual focus, click-to-focus and a focus range in the floor plan. Compare [four seated portraits](Examples/Focus.png) at 35 mm and 85 mm. See [focus controls](README.md#set-focus-and-depth-of-field).
- [x] Simulate relative ISO, shutter speed, aperture and white balance. Keep a fixed-exposure mode for depth-of-field comparisons. Add a [live histogram](Examples/Exposure-monitor.png) and [four matched frames](Examples/Exposure.png). See [camera controls](README.md#compare-exposure-and-white-balance).
- [x] Frame seven aspect ratios, including [2.39:1](Examples/Scope-monitor.png) and [9:16](Examples/Vertical-monitor.png). Show thirds, center and safe areas. Export a native crop or a 16:9 PNG with black bars.
- [x] Move and resize a floating monitor while working on the set.
- [x] Place multiple cameras and switch between them with independent lens, exposure, framing and movement settings.
- [x] Keyframe tripod position, height, aim, zoom and focus. Scrub and play smooth or handheld moves. Try [the two-camera example](Examples/Camera-moves.json) or [watch the comparison](Examples/Camera-moves.gif).

## Phase 3 — Simulate lighting

Open **File → Open Example → Light Lab** for [six matched frames](Examples/Lighting-lab.png) and [the editable project](Examples/Lighting-lab.json). Existing projects keep relative output until you select a reference or measured profile.

- [x] Let lamps and TVs illuminate nearby people, furniture and walls.
- [x] Model one diffuse bounce, including color reflected from painted walls.
- [x] Fit FS-300B output to published bare-fixture measurements and user-entered two-point readings. Show direct lighting ratios and exposure estimates. The actual softbox still needs a field check.
- [x] Calculate sunlight from location, date, time and window orientation. Let curtains and blinds shape the light.
- [x] Add reflectors, diffusion and negative fill.
- [x] Aim each softbox independently in 3D, the floor plan and the rendered shot.
- [x] Add, duplicate and remove FS-300B lights. Store each fixture’s settings in saved shots. Support scenes without key lights.
- [x] Add RGB fixtures with adjustable color.
- [x] Add fog and atmospheric lighting.

## Phase 4 — Improve rendering

- [x] Add automatic preview resolution, a CPU override and a measured comparison with a Metal moving preview.
- [x] Skip superseded orbit positions, interrupt still renders and adapt the preview size to the current room.
- [x] Review both sets on the M5 Pro. Keep Metal for moving previews. The sharp view, camera monitor and exports remain on the CPU.
- [x] Trace two diffuse bounces for high-quality camera stills and keep the fast preview during edits and playback.
- [x] Keep single-bounce mirror reflections live in Standard, including the filming camera and tripod. Reserve indirect light, glossy surfaces and repeated reflections for Cinematic.
- [x] Show the [active camera mode](README.md#camera-render-modes) and explain the performance and battery default. Use Standard on battery, allow a manual override and restore saved settings when power returns.
- [x] Trace off-camera reflections. Choose automatic, matte, satin, gloss, metal or mirror response for props, floors and walls.
- [x] Add per-camera Cinematic mode and cancellable HD, Full HD, QHD and 4K PNG exports. Compare [three matched pairs](Examples/Cinematic.png) in the [editable study](Examples/Cinematic.json).

## Phase 5 — Plan the shoot

Open **View → Shoot Plan** (⌘3) or try **File → Open Example → Shoot Plan**. See [how to plan a shoot](README.md#plan-the-shoot).

- [x] Organize shots by scene, drag to reorder and switch between a shot list and storyboard. Save notes, timing and filmed status.
- [x] Overlay embedded references in the camera monitors and preview timed sequences with animated camera moves.
- [x] Generate measured lighting diagrams and [printable setup sheets](Examples/Setup-sheets.pdf).
- [x] Track available equipment and show shortages per shot and across the selected scenes.
- [x] Export a [storyboard PDF](Examples/Storyboard.pdf) or a silent QuickTime movie.

## Phase 6 — On set

Use the **On set** tab (⌘4) or **Show on Set** on a storyboard card. See the [on-set workflow](README.md#on-set).

- [x] Share the current queue and filmed status with Shoot plan. Advance to the next unfinished shot in the selected scope.
- [x] Show setup marks, equipment shortages and changes from the previous shot’s last frame to the next opening frame.
- [x] Keep per-shot take numbers, timestamps, clip names, ratings, notes and a snapshot of the planned starting settings. Export the selected queue as CSV.
- [x] Attach a continuity still to a take and drag a divider to compare it with the planned frame. Keep the creative reference separate.

## Phase 7 — Build and decorate

Open **File → Open Example → Studio Loft** and [try the new Build shelf](README.md#play-with-the-studio-loft).

- [x] Add 17 modeled pieces and a searchable, paginated catalog with local favorites.
- [x] [Shape the set](README.md#draw-rooms) with six starting outlines, custom drawing, draggable walls and corners, and exact measurements.
- [x] Preview colors and rotation, repeat placement and show alignment, support and overlap cues in both editors.
- [x] Preview shelf drags directly in the set and keep moving models clear of walls, including rotated and stacked pieces.
- [x] Snap furniture to walls and extend sectional sofas with matching heights and fabrics. Keep dimensions editable in feet and inches.
- [x] Align sinks with adjacent counters and extend rows of height-adjustable wall cabinets in both views.
- [x] Add custom sRGB colors, three patterns and four room looks. Reuse the existing surface reflection controls.
- [x] Add door styles, open passages, window grids and a slatted room divider.
- [x] Seat the tracked person from a furniture selection, carry seated people with seats and add gestures, glasses and hairstyles.

## Phase 8 — Cinematography

Open **File → Open Example → Cinematography** and press **Play**. Compare the [three frames](Examples/Cinematography.png) or open the [editable project](Examples/Cinematography.json).

- [x] Give each person timed position and facing marks. Show the paths in both editors and carry the timing through Shoot Plan, On set and setup sheets.
- [x] Preview independent focus pulls with moving actors and tripods. Play and export shots with a stationary camera.
- [x] Add push, pull, slide and dolly zoom presets. Reuse camera moves from saved shots at a new starting position.
- [x] [Preview anamorphic framing and color](README.md#anamorphic-framing-and-color) with native and cropped output, portable 3D LUTs and a per-camera strength control.

## Real-world checks

- [ ] On the filming Mac, rehearse **Find Jules** with both monitors open. Try the timed marks against the setup sheet, import an sRGB LUT and compare the movie and PNG with the monitor.

- [ ] Try building a sectional and repeating stools in both editors on the filming Mac. Check the new materials during Metal orbit and compare the camera view with the actual set.

- [ ] On the filming Mac, log two R6 takes, circle one, compare a real frame grab, reopen the saved project and match the exported CSV to the files on the card.

- [ ] Test dragging cards between scenes, comparing a reference in both monitors, cancelling an export and playing the result in QuickTime Player on the filming Mac.

These can run alongside any phase.

- [ ] Unplug the filming Mac with a Cinematic shot open. Check the Standard notice and green leaf, try the temporary override, then reconnect power and confirm the saved mode returns. Compare energy use while editing the same shot in both modes.

- [ ] Check floating monitor resizing and reopening, switching cameras during editing, and playback in a larger project on the filming Mac. The development session supports offscreen layout checks and timed playback tests. It has no interactive desktop.

- [ ] Test the [iPhone LiDAR companion](README.md#scan-with-your-iphone) in a real room. Compare the imported walls, windows and furniture with tape measurements. The current importer handles one room at a time.
- [ ] Repeat the [exposure study](Examples/Exposure.json) on the R6 with the lights locked. Compare how the face and lamp respond to one-stop changes and two white balance settings.
- [ ] Repeat the focus study on the R6 using an aperture available at both focal lengths. Compare detail in the eyes and background.
- [ ] Recreate a saved shot with the R6 at the same height, focal length and subject distance. Compare frame edges.
- [ ] Lock exposure and white balance. Photograph the FS-300B at two distances with the same dimmer setting and compare shadow direction, softness and relative brightness with the preview.
