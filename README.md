<img src="Resources/Blocking.png" alt="" width="112" align="right">

# Blocking

Plan a film shoot on your Apple Silicon Mac. Draw your apartment, place the cast and lights, then check the frame through a virtual Canon R6 before moving your gear. Blocking stores projects and renders previews locally.

**[Blocking for Mac on GitHub Releases](https://github.com/calebcav/Blocking/releases)** · [Install and update](#download-and-install-on-macos) · [Development app](#run-development-and-production-side-by-side) · [First set](#build-your-first-set) · [Shortcuts](#keyboard-shortcuts) · [Roadmap](PLAN.md)

![Blocking’s 3D room with Studio Loft, a 50 mm camera preview, the room inspector and the Build shelf](Examples/Workspace.png)

*Studio Loft with the key light moved and the lens set to 50 mm. These previews use Blocking’s SwiftUI views rendered offscreen. Some macOS controls appear in simplified form.*

## Download and install on macOS

On an **Apple Silicon Mac running macOS 26 or later**, you can install Blocking from a disk image without developer tools.

1. Open the [latest GitHub release](https://github.com/calebcav/Blocking/releases/latest). Under **Assets**, download **Blocking-X.Y.Z-macOS.dmg**.
2. Open the disk image and drag the yellow **Blocking** app onto the **Applications** folder in the same Finder window.
3. Wait for the copy to finish, eject the disk image, then open **Blocking** from Applications.

Blocking is ad hoc signed and has no Apple Developer ID or notarization. If macOS blocks the downloaded app, or the release only has a ZIP, you can build it locally.

### Install from the source ZIP

1. Download **Blocking-X.Y.Z-macOS.zip** from the same release and unzip it in Finder.
2. If you need Apple's [Command Line Tools for Xcode](https://developer.apple.com/documentation/xcode/installing-the-command-line-tools/), run `xcode-select --install` in Terminal and wait for installation to finish.
3. Double-click **Install or Update Blocking.command** in the extracted folder. Allow a minute or two for the build. Check the version and destination, then drag **Blocking** onto **Applications** in the installer or click the install button. Quit the yellow Blocking app when prompted. Blocking Dev can stay open.

Both actions use the Applications folder shown in the installer, including your personal Applications folder when appropriate. The installer verifies the replacement before swapping the apps and moves the previous copy to the Trash. Your saved workspace stays in place. Choose **Blocking → About Blocking** to see the installed version.

You can also run `bash "Install or Update Blocking.command"` in Terminal from the extracted folder. To check either download, save its matching `.sha256` file beside it and run `shasum -a 256 -c Blocking-X.Y.Z-macOS.dmg.sha256` there. Substitute the release version and use `.zip.sha256` for the source ZIP.

### Update Blocking

Choose **Blocking → Check for Updates…** and select **Prepare Update**. Blocking checks GitHub only on request. It verifies the source ZIP against GitHub’s SHA-256 digest and builds the release in a temporary folder. In-app updates require Apple’s Command Line Tools even if you installed from the DMG. Keep working while it builds, or choose **Cancel**.

When the update is ready, finish any exports, pause playback and choose **Install and Restart** in the workspace. Blocking saves the workspace, verifies the replacement and swaps the app you opened in place. It moves the old copy to the Trash after the new one opens. If the new copy fails to launch, Blocking tries to restore the previous one. **Discard** removes the prepared update.

If your current version still offers **Download Update**, use the ZIP installer above once to get the in-app updater. Manual installation also works if GitHub has no verifiable package or the app can’t write to its folder.

The optional iPhone scanner has its own [Xcode project](Phone/BlockingScan.xcodeproj).

## Run development and production side by side

Keep the yellow **Blocking.app** in Applications for everyday work. Clone the repository or [download the current main branch](https://github.com/calebcav/Blocking/archive/refs/heads/main.zip). Double-click **Launch Blocking Dev.command** in that checkout to build and open **Blocking Dev.app**. Its aqua Dock icon and **DEV** badge distinguish it from production. You can run both apps at once.

| | Production | Development |
| --- | --- | --- |
| App | `Blocking.app` | `Blocking Dev.app` |
| Build from the checkout | `./build.sh release` | `./build.sh` or `./build.sh dev` |
| Launcher | `Launch Blocking.command` | `Launch Blocking Dev.command` |
| Rebuild behavior | Updates when you choose Install and Restart | Reopens after a rebuild when the editor is idle |

Each app has its own autosaved workspace, favorites and renderer settings. Your existing workspace stays with production. Dev starts fresh. To try a production project in Dev, use **File → Save Project As…** in Blocking, then **File → Import Scan or Project…** in Blocking Dev. Keep a separate copy when testing changes to project files.

The Dev launcher rebuilds when source files or resources change. The production launcher builds on first use. Both build commands use the current checkout and leave Applications alone. Before the first GitHub release, you can install from a checkout by running **Install or Update Blocking.command** there. This includes any local edits.

## Build your first set

Open **Blocking.app** and choose **File → Open Example → Studio Loft** to try the room pictured above. Choose **File → New Empty Room** (⌘N) to start with your own measurements.

Choose **View → Appearance → Light** for a light workspace, **Dark** for the default look, or **System** to follow macOS. You can also change this in **Settings** (⌘,). Blocking remembers your choice. Camera images and exports keep their original colors.

The gold tab at the top shows which workspace you're in. **Floor plan** and **3D room** edit the same set, so you can switch views without losing a placement.

| Workspace | Shortcut | What to try |
| --- | --- | --- |
| [Floor plan](#explore-the-apartment) | ⌘1 | Draw walls, position furniture and check the camera’s field of view from above. |
| [3D room](#play-with-the-studio-loft) | ⌘2 | Orbit the set, raise the tripod and preview the lighting. |
| [Shoot plan](#plan-the-shoot) | ⌘3 | Arrange saved shots into scenes, play the storyboard and check your equipment. |
| [On set](#on-set) | ⌘4 | Follow the shot queue, log takes and compare a still with the planned frame. |

### From a floor plan to a shot

1. **Shape the room.** Open [Room shape](#draw-rooms) at the upper left (⌘L). Pick a preset or draw the walls, then choose **Apply layout**. Click the house under the monitor or choose **Scene → Room Settings** to change finishes or find a hidden object.
2. **Furnish the set.** In **Build** at the bottom, pick a category or use **Find a prop**. Drag a piece into the room. A red **Can’t place here** badge marks a blocked drop. The gold handle turns a placed piece. **Snap** uses 3-inch steps and 15° turns. Choose **Free** for finer placement.
3. **Frame the subject.** Use the person icon under the monitor to set the pose. Select the camera icon to change the tripod height and zoom. The R6 starts at 40 mm on a 24–105 mm lens. Drag the tripod to change the shot. Drag empty space to orbit the room while keeping the camera still.
4. **Light the scene.** Choose the sun icon to adjust the FS-300B. Under **Place key**, try **Front → Left** and **Side → Right**. Turn on **Set lighting** to see shadows in 3D. Compare **All lights**, **Windows only** and **No daylight** under the monitor without altering the saved lighting.
5. **Save a comparison.** Click **Save shot** (⌘D), move the key and save a second shot. Open **Shots** on the bottom shelf to switch between them. **Moves** opens the [camera, focus and cast timeline](#time-the-cast-and-focus). Use **File → Save Project As…** (⌘S) for a portable backup of the whole workspace.

**Reading the monitor.** Click the diagonal arrows above the camera image to enlarge it. Click in the image to focus. Use **Standard** or **Cinematic** beside **Save shot** to [choose the render mode and output size](#render-and-export). **Export** saves a clean PNG with the actual lights. The default is 1280 × 720.

**Entering measurements.** Type `12 6`, `12' 6"` or `150"` for 12′ 6″. A single number without a unit is feet. Decimal feet and fractional inches such as `12' 6 1/2"` also work. Press Return or Tab to commit an edit, or Escape to cancel.

**Keeping shots organized.** Each saved shot includes the room, cast, lights and every camera’s settings and keyframes. To name a shot as you save it, open **Shots**, enter a name and choose **Capture setup**. Right-click a thumbnail to **Show in Shoot Plan** or **Remove saved shot**.

**Opening a saved project.** Use **File → Import Scan or Project…** (⌘O) and try [Three-looks.json](Examples/Three-looks.json). Importing merges saved rooms and shots into your workspace. Blocking autosaves locally and keeps an unsaved setup when you restore a shot.

### Save and reopen a room

In **Floor plan** or **3D room**, click **Saved rooms** beside **Room shape**. In a narrow window, look for the bookmark icon. You can also choose **File → Saved Rooms…** (⇧⌘S).

1. Enter a name and click **Save room**. The saved copy includes the entire layout, connected rooms, finishes, furnishings, cast, cameras, lights and keyframes. It stays separate from the shot list.
2. Click **Open** beside a preview to return to that set. If the current setup has unsaved changes, Blocking asks before switching. Press ⌘Z in the editor to go back.
3. Edit the set freely. To replace a saved copy, choose **… → Update from current room…** beside its name. Use the same menu to rename or delete a copy.

**File → Save Project As…** (⌘S) includes all saved rooms in the JSON backup. Importing a different room with an existing name keeps both copies and adds a number to the incoming name.

## Play with the Studio Loft

Choose **File → Open Example → Studio Loft** for a [furnished 21-by-15-foot set](Examples/Studio-loft.json). It opens in **3D room** with the Build shelf and room finishes visible. As with other examples, Blocking keeps your saved shots.

[See the full room without the editor controls](Examples/Studio-loft.png).

- **Change the mood.** In the home panel, click Dune, Grove, Loft or Dusk to change the wall and floor finishes together. Use ⌘Z to undo. Click the color well beside any palette for a custom color. Try Parquet on the floor or Gingham on the ottoman.
- **Build a sectional.** Search for “sofa” and choose a piece with the mint link icon. Click an open spot, then use **Extend sofa** to add a seat, corner or chaise on either side. Each addition inherits the height and material. If the space is occupied or outside the room, that side is disabled. Select a corner to switch its arm. Use **Match fabric across sofa** to style sections that touch along the same back edge. Pull one away to separate it.
- **Dress the room.** Pick **Stool**, click **Repeat** and set a row of stools beside the island. Use **90°** or ⌘R before placing, and click the palette to paint the next pieces. Press Escape or click × when finished. The floor plan uses the same placement tools.
- **Block a performance.** Select an armchair and click **Seat Riley**. Move the chair and Riley follows. Select Riley to try **Waving**, **Explaining** or **On a call**, then compare the camera monitor.

## Plan the shoot

From either editor, choose **File → Open Example → Shoot Plan** to load [two scenes and six shots](Examples/Shoot-plan.json). The 18-second sequence opens in **Shoot plan**. If you’re working with your own shots, click the **Shoot plan** tab (⌘3). Examples merge into your workspace, so earlier scenes may also appear.

![Shoot plan with All scenes selected and six storyboard cards grouped into two scenes](Examples/Storyboard.png)

1. **Organize the shots.** Choose **New scene**, name it, then select it in the sidebar. Click **Capture setup** to add the current setup to that scene. For an existing shot, open **All shots** and drag its card onto the scene in the sidebar. You can also use the **Scene** picker on the right. Older shots and automatic backups start in **Unassigned**.
2. **Put the sequence in order.** Drag a card before another shot or use the left and right arrows in the details panel. Right-click a scene to change its order or name. Removing a scene returns its shots to **Unassigned**. Right-click a shot to duplicate or remove it. Undo and redo are available in the toolbar.
3. **Choose what to review.** **All shots** includes unassigned takes. **All scenes** plays the scenes in order and leaves out unassigned takes. Select a single scene to focus on it. The shot numbers, total duration, equipment counts, playback and exports follow this selection.
4. **Plan the take.** Switch between **Storyboard** and **Shot list**. Click a shot to edit the title, notes, duration and filmed status. A still starts at three seconds. A move uses its saved duration. Changing the duration retimes the preview and movie while keeping the original keyframes intact.
5. **Refine a shot.** Double-click a card or choose **Open in editor**. Adjust the set, then use **Shots → Update shot** to keep its name, notes, scene and reference. **Save shot** creates a separate shot in the same scene with an empty take log. Press ⌘3 to return to the plan.

### Compare a reference

Select a shot and use **Reference overlay → Add image…**. Adjust opacity, then open the shot in the editor. The photo button on either camera monitor toggles the overlay. The project embeds an oriented JPEG copy up to 1280 pixels on its long edge. The original file can stay on another device. Reference images are visible in the saved project, so remove any private references before sharing the JSON. The reference stays out of PNGs, PDFs and movies.

### Check the gear

**Equipment** compares your available counts with the largest simultaneous requirement for each item across the selected shots. A single camera used in six shots counts once. Two tripods in the same setup count twice, even if one camera is inactive. Each camera uses a body, lens and tripod. Each FS-300B uses a stand and softbox. RGB fixtures use a stand. Flags, diffusion and reflectors count individually.

The starting kit includes one Canon R6, 24–105 mm lens, tripod, FS-300B, light stand and softbox. Adjust the counts for your kit. The bag icon on a shot marks missing gear. Counts travel with the project. Importing into a workspace with customized counts keeps those local counts.

### Play and export

Choose **Play** to preview the sequence. Space pauses or resumes. Scrub the timeline or step between shots. Use **Reference** to compare any attached images during playback. Escape returns to the plan.

The **Export** menu offers three outputs. All use Standard preview rendering, with clean frames and the active camera’s aspect ratio. Use the editor’s **Export** button for a full-quality Cinematic still.

- **Storyboard PDF** groups up to six frames on a US Letter page, with scene and shot names, camera, lens, duration and a short note. [View the example storyboard](Examples/Storyboard.pdf).
- **Setup sheets PDF** gives each shot a frame and measured lighting plan. Moving shots show the first frame, paths and timed marks for the selected shot duration. The grid is one foot. X goes right and Y goes down from the upper-left corner of the plan bounds. Heights are measured from the floor. Yaw is zero toward the bottom of the plan and positive toward the right. Dashed lines run to the subject’s eyes. The tables include camera, light, clearance and missing gear details. [View the example setup sheets](Examples/Setup-sheets.pdf).
- **QuickTime movie** creates a silent 960 × 540 Motion JPEG file. Moves render at 24 frames per second. Stills hold for the chosen time. A portrait or wide frame fits inside the 16:9 movie without stretching.

Use **File → Save Project As…** (⌘S) for an editable JSON copy of the whole plan.

## On set

Select a shot in **Shoot plan** and click **On set** (⌘4). You can also right-click a card and choose **Show on Set**. Both workspaces share the scene filter, selected shot and filmed checkmarks. If the project has no shots, **Save current setup** starts the queue.

![On set showing shot 02, a split comparison of the planned and recorded outfits, and the circled third take](Examples/On-set.png)

*Example take log for “Morgan listens.” Drag the gold divider to compare the planned orange sweater on the left with the green one in the sample still. The three takes illustrate the workflow and aren’t included in the project.*

1. **Set your marks.** Check the camera, tripod height, cast positions, lights and any missing equipment under **Setup**. Measure X to the right and Y down from the upper-left corner of the plan. H is height from the floor. **Changes from 01** compares the end of shot 01 with the start of shot 02 in queue order. For a move, click **Start frame** to see the final mark. Scroll down to **Timed marks** for the camera positions, focus pulls and cast positions in seconds.
2. **Record on the R6.** Click **Log take** for each recording. Enter the clip name and notes. Choose **Circled** for a keeper or **Rejected** for a missed take. The info button shows the planned starting settings at logging time, even after the shot changes. Blocking does not connect to the camera or read its settings.
3. **Check continuity.** Select a take and click **Attach still** to load a photo or frame grab. Drag the gold divider across the image or click **Plan** or **Take** to view either side in full. Each still is a separate, oriented JPEG copy up to 1280 pixels on the long edge. Replacing or removing it leaves your source file and the shot’s artistic reference untouched.
4. **Move on.** Click **Mark filmed & next** when you have coverage. This skips completed shots and wraps to the first unfinished shot in the queue. Click **Filmed** to reopen a shot. Logging a take alone leaves the filmed flag unchanged.
5. **Keep a copy.** **Export log** saves the current queue as CSV with one row per take, UTC timestamps, notes, ratings, planned starting settings and a still indicator. Use **File → Save Project As…** (⌘S) to include the actual stills in a project backup. Check notes and images for private material before sharing. Removing a shot removes its log. Duplicating a shot starts a fresh log.

## Camera render modes

**Standard** is the default for responsive editing and lower power use. It shows one mirror reflection in the live camera monitor, playback and PNGs. **Cinematic** adds light bouncing between objects, glossy and metallic reflections, and a second reflection when one mirror sees another. It refines the frame when you stop moving things.

**On battery**, Blocking starts in Standard and switches to it when you unplug. A green leaf appears on the mode button and a brief message explains the change. You can still select Cinematic for the current camera with **⇧⌘R**. This choice lasts for the current battery session. Reconnecting power restores each camera’s saved mode. The main and floating monitors and new PNG exports use the mode shown in the toolbar. An export already in progress keeps its starting mode. Battery changes leave your project, saved shots and undo history alone.

## Cinematic rendering

Open **File → Open Example → Cinematic Rendering**. On external power, compare the [six setups](Examples/Cinematic.json) in pairs from **Shots**. On battery, switch the camera to Cinematic manually for shots 02–06. The camera stays fixed within each pair.

![Matched camera views showing light bounced onto a face, a softbox reflected in a mirror, and the effects of gloss and metal on still life props](Examples/Cinematic.png)

1. Compare **01** and **02**. Look at the unlit cheek, under the chin and behind the plant. Cinematic traces light that has bounced off the room and props up to twice. **Light Lab → Room → Wall bounce** still controls how much the walls contribute.
2. Compare **03** and **04**. The mirror reveals the window, the back of the subject and a softbox outside the frame. Move the key to see whether you can hide the reflection without losing the light on the subject.
3. Compare **05** and **06**. The glossy table reflects the cup and vase, and the metal vase picks up the cup’s color. Both shots focus on the tabletop.

### Place a mirror

Drag **Mirror** from **Build → Decor** or **Structure** into either view. It starts on a stand facing the active camera. Rotate it with the gold handle or choose **Wall** in the inspector to hang it on the nearest wall that fits. Drag it up or down in 3D to adjust the height. The frame color and texture leave the glass reflective.

Watch the camera monitor while you rotate the mirror. The reflection updates as you move, including the active camera, tripod, lights and anything else in view. The 3D editor keeps the blue glass marker so you can orbit the room smoothly. Placing a mirror keeps the current render mode.

### Choose a material

Select a prop or partition and open **Reflection** in the inspector. The home icon under the monitor opens independent floor and wall settings. **Automatic** uses the object and texture. Try **Matte** for diffuse surfaces, **Satin** for broad highlights, **Gloss** for clearer reflections, **Metal** for reflections tinted by the finish, or **Mirror** for a sharp reflection. The **Mirror** finish works in both modes. Pick **Preview in Cinematic** to see other surface reflections in the current camera.

### Render and export

Click **Standard** or **Cinematic** beside **Export** to choose the camera mode and PNG size. Use **Scene → Cinematic Rendering** (⇧⌘R) to switch modes. The enlarged monitor has the same controls under the photo, leaf or sparkles icon.

The camera uses a fast preview during edits and playback. Pause and wait for **REFINING** to change to **CINEMATIC**. The moving and stationary 3D editor keeps its usual lighting so orbiting stays responsive. Camera quality and PNG size follow the selected tripod and stay in saved shots. Older projects without render settings open in Standard at HD.

| PNG size | 16:9 | 9:16 |
| --- | --- | --- |
| HD | 1280 × 720 | 720 × 1280 |
| Full HD | 1920 × 1080 | 1080 × 1920 |
| QHD | 2560 × 1440 | 1440 × 2560 |
| 4K | 3840 × 2160 | 2160 × 3840 |

The selected size sets the long edge for any crop. **Add bars to fit 16:9** puts the picture inside a landscape canvas. Export uses all lights, the current frame of any paused camera move and a fresh render with more samples. Monitor guides stay out of the file. Click **×** beside the progress bar to cancel before the PNG is written.

## Light Lab

Choose **File → Open Example → Light Lab**. The [project](Examples/Lighting-lab.json) loads six shots with the same 50 mm framing. It opens on the blinds. Switch between **04** and **05** to see the pattern on the face. Compare **01**, **02** and **03** to see how the shadow cheek responds to wall paint. Switch to **06** for a warm key and a blue rim.

![Six camera frames showing wall bounce, sunlight, blinds, haze and a blue rim](Examples/Lighting-lab.png)

Click **Light Lab** above either editor. The monitor follows the scene. Enable **Light 3D room** to see the effects in the dollhouse too. **Save shot** stores these settings with the set. Switching between shots of the same floor plan preserves your orbit.

### Shape the light

- In **Room**, raise **Wall bounce** and try cream or teal paint. Ordinary walls and painted partitions return some of the incident light. **Ambient fill** controls a separate source of soft fill. Lower it to see bounce more clearly.
- Drag a **Reflector** from **Build → Lighting** to the shadow side. Turn it toward the subject and adjust reflectance and finish. A **Diffusion** panel spreads light from the opposite side. Put one between the softbox and the subject and adjust transmission. Both panels work from either side.
- A **Black flag** cuts direct light. Its **Negative fill** slider also darkens nearby fill and reflected light. At zero it still casts a shadow.
- Choose **Room → + RGB** to add a color fixture. Pick a swatch or adjust hue and saturation. To change an existing key, choose **RGB** in its inspector. Choose **Relative** before converting a measured light. That clears its calibration.
- Raise **Haze** a little to see light through the air. Try it with a side window and blinds. Scattering depends on distance and which lights reach points along the viewing ray.

### Plan a window shot

Select a window to adjust **Daylight**. New windows, scans and older windows with no saved value start at 55%. An explicit 0% stays off.

1. In **Light Lab → Sun**, enable **Sunlight**. Chicago is an example location. Choose a city or enter latitude, longitude and a time zone. South and west are negative. The saved project includes the coordinates you enter. Approximate city coordinates are usually enough.
2. Set the date and local time or drag the time slider under the sun-height curve. Editing either turns on **Sunlight**. The height and azimuth use [NOAA’s solar position equations](https://www.gml.noaa.gov/grad/solcalc/solareqns.PDF#page=1). Bearings run clockwise from true north.
3. Enter the compass bearing of the **top of the plan**. Use 0° if the plan points north or 90° if it points east. Select a window to check its outward bearing. Gold bands in the plan show the potential sun path. Check the monitor for actual shadows from walls and objects.
4. In the window inspector choose **Open**, **Curtains**, **Blinds** or **Sheer**. Curtains close from the sides. Blinds split the direct beam into stripes. Sheers pass diffuse sky light. **Daylight limit** sets the maximum window output. Direct sun, diffuse sky light and window glow fade to zero when the sun drops below the horizon. Your window settings return at sunrise.
5. Select **Windows only** in the monitor to check the light at night. **All lights** includes indoor fixtures and ambient fill. Enable **Set lighting** to see the same time of day in 3D. For constant manual window light, turn **Sunlight** off and adjust **Daylight** on each window.

### Meter the FS-300B

Select the light and open **Output** in its inspector.

- **Relative** keeps the original render response. For a rough meter estimate, Blocking assumes one stop of modifier loss on a bi-color key. Unmeasured RGB fixtures have no lux estimate.
- **FS-300B reference** applies the [published light-only readings](https://www.marcotec-shop.de/media/download/FS-300B_Specifications.pdf#page=2) at 1, 2 and 3 metres. Blocking interpolates between the four listed color temperatures, fits distance falloff on either side of 2 m and scales output linearly with the dimmer. Set **Modifier loss** to zero for the bare fixture. The initial one-stop softbox setting is an estimate.
- **Enter lux readings…** fits your own power curve. Lock color, modifier and dimmer. Aim an incident meter at the light on its centerline, first near and then farther away. Measure from the diffuser face. Subtract the light-off reading at each position, then enter both distances, both net lux values and the measured dimmer percentage. Use distances near your shooting range. Recheck after changing the softbox or color. A measured profile replaces reference loss.

Open **Light Lab → Meter** to see direct contributions at the tracked subject’s eye position. A 2-to-1 ratio means the strongest source gives twice the illuminance of the listed source, a one-stop difference. The calculation accounts for aim and obstructions. It estimates a separate reading facing each fixture, then adds them for a rough exposure. It excludes window light, practicals, bounced and diffused light, haze and unmeasured RGB. Preview-only mute switches leave this meter unchanged.

The suggested f-number uses the [incident exposure equation](https://en.wikipedia.org/wiki/Light_meter#Exposure_equations) with a flat-receptor constant of 250 and your camera’s saved ISO and shutter speed. A positive stop offset means the current aperture admits more light than the estimate calls for. Switch the camera to manual exposure to see aperture, shutter and ISO changes in the monitor. Verify on the R6 before shooting.

## Frame and preview camera moves

Choose **File → Open Example → Camera Moves** and hit **Play** in the **Moves** tab. The first camera pushes in on the sofa. Select **Cam B** from the menu above the monitor and press Play again to see the handheld portrait.

![The two cameras playing their five-second moves side by side](Examples/Camera-moves.gif)

### Choose the frame

Click the aspect ratio beside **Cam A**. Choose 16:9, 2.39:1, 1.85:1, 4:3, 1:1, 4:5 or 9:16. Blocking crops the center of a horizontal 16:9 view. Wider formats trim the top and bottom. Portrait formats trim the sides. The floor-plan cone and **Find angles** use the resulting horizontal coverage. The frame width readout measures across the subject’s position.

Toggle **Rule of thirds**, **Center mark** and **Safe areas** separately for each camera. The solid and dashed rectangles mark 90% and 80% of the picture. Black bars show the unused part of the monitor. Click-to-focus only responds inside the picture.

- Open the floating monitor with **View → Camera Monitor** (⇧⌘M) or the diagonal arrows. Drag its edges or corners to resize it while editing the set. The sliders button hides the lower controls. A narrow or short window automatically collapses them. See the [widescreen](Examples/Scope-monitor.png) and [portrait](Examples/Vertical-monitor.png) layouts.
- **Export** uses the selected crop and [PNG size](#render-and-export). The default HD size gives 1280 × 536 for 2.39:1 and 720 × 1280 for 9:16. At HD, **Export with bars in 16:9** uses a 1280 × 720 canvas. Guides, the timeline and the histogram stay out of the PNG.

### Anamorphic framing and color

Open the aspect ratio menu above either monitor. From 16:9, choose **Anamorphic → 1.33×**, **1.5×** or **2×** to see the whole desqueezed image. The extra ratio button shows the matching full frame, approximately 2.36:1, 2.67:1 or 3.56:1. Choose **2.39:1** to compare lenses at the same delivery size. A narrower center crop can remove the additional width. The simulator models coverage and keeps the circular aperture. Lens-specific flares, distortion and oval bokeh are outside the simulation.

Under **Color LUT**, choose **Import .cube…** and try [Amber](Examples/Amber.cube). Use a display-referred sRGB 3D LUT with a grid size from 2 to 65, UTF-8 text and a file size up to 16 MB. Blocking applies the look after exposure, white balance and tone mapping. A LUT that expects camera log footage will give different colors.

Drag the strength slider or uncheck the LUT name to compare at the same paused frame. The enabled look appears in the monitors, histogram, saved shot images, PNGs, PDFs and movies. The 3D room and reference overlays retain their original colors. Each camera stores the LUT in the project, so you can reopen it without the source file.

### Place and switch cameras

Use **Scene → Add Camera** or **Cam A → Add camera** to find a nearby angle, or drag **R6 tripod** from **Build → Lighting** to a specific spot. Click a tripod in either editor or use the camera menu to switch. A new camera starts with the active lens and exposure, points toward the tracked person and starts with empty camera and focus tracks. Cast paths are shared.

The original R6 4K preset uses 94% of a 35.9 mm sensor width. Digital stabilization and lens distortion can change framing.

The tripods share the same room, cast and lighting. Each keeps its own aim, height, zoom, focus, exposure, crop, guides and moves. Other tripods can appear in the shot. If **Face camera** is enabled, the stand-in turns toward the active camera. Turn it off for a fixed eyeline across angles. Use **Remove camera** or Delete to remove a selected tripod. The final camera stays in the scene.

### Record a move

1. Choose **Moves**, position the tripod, set the lens and click **Add keyframe**. The first key at the start advances the playhead to the end.
2. Move or turn the tripod, change its height, zoom or set another focus distance. Click **Add keyframe** again. Select **Smooth** or **Handheld**, adjust the duration from 1 to 30 seconds and press Play.
3. Drag along the timeline to preview. The gold path shows the recorded positions and the turquoise marker follows the preview. Click the time below Play to enter an exact second. **Live** returns to the original set.
4. To edit a position, scrub to it and choose **Edit frame**. Adjust the camera, then choose **Update key** at a diamond or **Add keyframe** between diamonds. The trash button removes the key at the playhead. Duration changes retime the whole move.

Smooth motion eases into each recorded position. Handheld adds repeatable movement between keys. Follow mode keeps aiming at the tracked person. Manual pans follow the shorter rotation. For a focus pull, set manual distances at both ends. Exposure, aperture and framing stay constant through the move. Check the route for obstacles before attempting it on set.

The playhead previews the move without recording edits into the project. **Save shot** and **Export** can capture a preview frame. The project and saved shots retain the keyframes. The editor exports a still PNG. Use [Shoot plan → Export](#play-and-export) for a movie.

### Time the cast and focus

Choose **File → Open Example → Cinematography** and press **Play**. In **Find Jules**, focus starts on Ren in the foreground and shifts to Jules as she approaches. Open **Shots → Follow Jules**, then **Moves → Play**, to see the same path with the tripod in place. Both shots are in [the editable example](Examples/Cinematography.json).

![Find Jules at zero, three and six seconds above the camera, focus and Jules tracks](Examples/Cinematography.png)

1. **Place a person.** In **Moves**, click a person on the set or choose their name on the green row. At the start, click **Add mark**. Move or turn the person and add a second mark at the end. The green path shows their route. Each person keeps a separate track. **Face camera** turns them toward the active camera.
2. **Set the timing.** Click a row to select a track and scrub to a time. If you see **Preview**, choose **Edit frame** to put the camera and cast at that instant. Make the adjustment, then add or update a mark on the selected row. Use the trash button to remove the selected diamond. A track starts playing with two marks and holds its endpoints outside their times.
3. **Pull focus.** Select the blue **Focus** row. Click a surface in the monitor and choose **Add focus**. At another time, click another surface or choose **Edit frame → Subject** in the focus controls to finish on the moving eyes. Record that second mark. Two focus marks take priority over the focus values in camera keyframes. **All sharp** bypasses focus pulls.
4. **Rehearse the shot.** Press Play or drag any row to see all tracks together. The monitor shows elapsed time, focal length and focus. Changing **Duration** retimes every track for the active camera. A duration override in **Shoot plan** also retimes the movie, setup sheets and **On set → Timed marks**.

The stand-ins keep their pose and gesture as they move. Add intermediate marks to turn corners or two marks at the same position to hold still. Check the route for walls, furniture and other people before shooting.

### Reuse a camera move

Position the live tripod and open **Moves → Presets**. Choose **Push in**, **Pull back**, **Slide left**, **Slide right** or **Dolly zoom**. Built-in moves can shorten near a wall and keep any independent focus marks. The dolly zoom moves closer and widens the lens to hold the subject’s approximate size. Start above 24 mm to leave room to zoom out.

Save a shot with at least two camera keys to make its move available under **Presets → From saved shot**. The first key starts at the live tripod’s position and height. The remaining keys keep their original offsets, aim, focal lengths, focus and timing. If the route crosses a wall or leaves the available space, try another starting position. Applying a preset leaves cast paths in place.

## Set focus and depth of field

Choose **File → Open Example → Focus Study**. The four shots keep the tripod, lighting and seated subject in place. Compare the edges of the wall art at 35 mm and 85 mm. Stay at 85 mm and switch between f/4 and f/11, then click the art to pull focus away from the eyes.

![Four seated portraits comparing zoom, aperture and focus on the eyes or the art](Examples/Focus.png)

Click the aperture readout on the left under the monitor or select the R6 and scroll to **Depth of field**. Use the diagonal arrows above the image to enlarge the monitor and adjust zoom, aperture and focus together.

- **Subject** (AF) follows the nearer eye of the tracked person as they move or change pose. Choose **Track this subject** on another person to switch the target. The default scene starts at f/4 with Subject selected.
- **Manual** (MF) locks the current distance. Click either monitor to focus on the first visible surface. The marker shows the distance in feet and inches. Drag the focus slider or type a distance between 1 and 160 feet. Focusing leaves the camera and lights pointed where they were.
- **All sharp** removes lens blur. Older projects and shots open this way. Choose **Subject** or click the image to try depth of field.

Lower f-numbers give a shallower depth of field. **In focus** estimates the near and far limits using a 0.03 mm circle of confusion scaled to the sensor crop. Select the R6 in **Floor plan** to see the dashed green focus line and the band around it. This is a projection of the center row of the frame. Focus distance is measured along the lens axis. The tripod distance measures across the floor to the subject’s head.

The monitor and PNG export simulate a thin lens with a round aperture. Exposure starts in **Fixed** mode. The f/1.4 to f/22 choices cover a range of lenses. Choose a stop your 24–105 mm supports at the current zoom. The simulator keeps framing constant during focus changes and does not model lens-specific close-focus limits. If the subject is behind the camera or outside the focus range, the monitor shows an all-sharp view until a usable focus distance is set.

## Compare exposure and white balance

Choose **File → Open Example → Exposure Study**. Enlarge the monitor with the diagonal arrows. The four shots show the same 50 mm portrait lit by a key, window, TV and table lamp. Watch the face and lampshade as you change settings.

![Exposure study comparing sensitivity, shutter time and white balance](Examples/Exposure.png)

Click **±** under the small monitor to adjust exposure while another object is selected. The same controls are in the R6 inspector and [enlarged monitor](Examples/Exposure-monitor.png). **Manual** under **Focus** sets distance. **Manual** under **Exposure** changes brightness.

- **Fixed** keeps camera gain constant when changing the aperture. It remembers your manual ISO and shutter speed. Changing the lights still changes the image. Earlier projects open in this mode.
- **Manual** links brightness to ISO, shutter time and aperture. The readout measures stops from f/4, ISO 800 and 1/50 s. Going from ISO 800 to 1600 adds one stop. Changing from 1/50 s to 1/100 s takes it back out. At the same ISO and shutter speed, going from f/4 to f/8 removes two stops.
- **White balance** works in either mode. Lower Kelvin values cool the image and higher values warm it. The small exposure panel has 3200, 4300, 5600 and 6500 K shortcuts. The camera setting affects every light in the image. The Nanlite’s Kelvin slider changes only that light.
- **Histogram** shows the displayed tones from shadows on the left to highlights on the right. **Clipped** is the share of monitor pixels where any color channel has reached 255. Check where the highlights fall in the picture before reducing the exposure. The graph stays out of PNG exports.
- The **reset arrow** restores f/4, ISO 800, 1/50 s and 5600 K while keeping your focus distance and modes. Saved shots, thumbnails and PNG exports use the selected camera settings. The 3D room keeps its own viewing light.

The simulation applies ISO, shutter time, aperture area and camera color correction before tone mapping. The reference settings reproduce the original monitor look. Use [Light Lab](#light-lab) for a direct-light estimate and confirm exposure on your R6. Shutter speed changes brightness in these still frames. Motion blur, sensor noise and the camera’s picture profiles are outside this model.

## Move the tripod and work with key lights

Select the R6 in **3D room** and drag the turquoise height badge up or down. The lens moves while the tripod feet stay put. Drag the tripod itself to move across the floor. In either view, use **Tripod height** at the top of the camera panel or press **⌥↑ / ⌥↓** for one-inch changes. The lens follows the subject by default. In **Manual** mode it holds the direction you set.

![Two FS-300B lights, the Lighting shelf and the selected R6 with turquoise height and gold rotation handles](Examples/Key-lights.png)

### Aim the camera or a softbox

1. Select the R6 or a key in the 3D room or floor plan. Drag the **gold circular arrow** to turn it. With Snap on, the handle turns in 15° steps. Click the handle or press **⌘R** for a quarter turn.
2. Use **Pan** and **Tilt** in the inspector for one-degree adjustments. Positive tilt points up. Turning a head or moving either slider switches that device to **Manual**. You can also click **Manual** to hold the current direction before moving the stand.
3. Choose **Follow subject** on that device to resume tracking. The camera remembers its tracking offsets. **Recenter on subject** clears them. The camera and each light save their own aim in every shot.

[Camera aim in the floor plan](Examples/Camera-aim.png) · [Manual key light in 3D](Examples/Key-aim.png)

### Manage key lights

- Drag **Build → Lighting → Key light** into either view to place a new FS-300B. **Scene → Add Key Light** tries a clear angle. If the set is crowded, check the placement warnings.
- Click the sun icon or a light stand. Choose **Add key** for a second light. Select a numbered key from the inspector menu or click its marker in the floor plan. Change dimmer, temperature, softbox size, stand height and position independently. New keys start aimed at the tracked face. Ambient fill applies to the whole room.
- Select a key and use the trash button or **Delete** to remove it. You can remove the last one. The **+ Key** shortcut brings a light back. To keep a stand in the room with its light off, set its dimmer to zero.
- Opening a version 1 project transfers the original key settings for each shot. New saves use version 2 and need this build or newer.

## Explore the apartment

Choose **File → Open Example → Apartment**. The current setup is kept in Shots when you switch. Compare **Two-shot** with **Morgan**. Both use the same two rooms and seated subjects. Try moving the key or changing the window sill and watch the light on both faces.

Switch to **Floor plan** (⌘1) and choose **Build → Structure**. The turquoise cone shows the camera’s view. The amber cone shows where the key points. Move the tripod and watch the two-shot change in the monitor.

![Apartment floor plan showing the two seated subjects, camera and key-light cones, Room inspector and Structure shelf](Examples/Floor-plan.png)

[Apartment project](Examples/Apartment.json) · [3D room](Examples/Apartment.png) · [Camera frame](Examples/Two-shot.png)

### Compare TV and lamp light

Choose **File → Open Example → TV and Lamp**. The [example project](Examples/Practical-lights.json) adds four setups to **Shots**. Switch from **Key + window** to **TV on** to see the cool light on the left cheek. Compare **Lamp on** and **TV + lamp** for the warm light on the right. All four use the same 50 mm framing, key and daylight.

![Four matched camera frames of a seated subject lit by a TV and lamp](Examples/Practical-lights.png)

- Select a lamp, TV or wall TV. Use **Lamp light** or **TV light**, change **Brightness** and choose a color. New props start lit. Props from older projects keep their decorative glow until you enable lighting.
- Place a lamp on a side table to raise its light. Aim the front of the TV at the subject. A flag or furniture can block either source. Brightness is relative and the TV uses a uniform color.
- Click the bulb above either camera monitor to temporarily mute the lamps and TVs. **Windows only** also mutes them. Saved shots, exports and **Set lighting** in 3D use the actual switch settings.

### Draw rooms

Open **Room shape** (⌘L) at the upper left of **Floor plan** or **3D room**. You can also choose **Edit shape** in the Room inspector. Set **Grid size** to fit your whole apartment, up to 80′ × 80′. The grid bounds your drawing. The colored areas show the actual floor.

![Room shape editor with an L-shaped room, a selected six-foot wall and the A and B end handles](Examples/Room-shape.png)

- **Start with a shape.** Choose Rectangle, L shape, T shape, U shape, Bay or Octagon. Try **L shape** and use **Flip X** or **Flip Y** to place the recess in the corner that matches your apartment.
- **Draw a custom room.** Choose **Draw** to replace the selected outline. Click each corner in order, including any recesses or diagonal walls. Click the first point again or choose **Close room**. **Discard** restores the previous outline.
- **Extend or shorten a wall.** Click the line to highlight it in blue. Drag **A** or **B** along the wall, or choose which end moves under **Move end** and type the **Length**. For example, enter `8 6` for 8′ 6″. The opposite end stays fixed and the adjoining wall follows. To change the angle freely, click a corner first and then drag it.
- **Move a wall.** Drag the middle of the line to slide both ends together. A finished room can stretch the grid on any side up to 80′ × 80′. While drawing, stay within the grid or enlarge it under **Grid size**.
- **Add a point to an existing wall.** Hold ⌘ and move the pointer along the wall to preview the **+**. ⌘-click to insert the point. Drag the new point or enter its distances **From left** and **From top**. Each grid square is one foot and you can snap to 1″, 3″, 6″ or 1′.
- **Delete a point.** Click a gold dot and press **Delete** (⌫), or right-click it and choose **Delete Point**. Its neighbors reconnect automatically. While drawing, **Delete** removes the last point if none is selected. A closed room needs at least three points. Press ⌘Z to restore a deleted point.
- **Connect rooms.** After shaping your first room, choose **+ Room** to draw in the remaining space. Rooms can share all or part of a wall. Select a room in the list to rename or reshape it. Removing the last outline restores a rectangular floor.

Use the undo and redo arrows to revise the draft. **Cancel** leaves your set untouched. **Apply layout** updates both views and remounts artwork, windows and doors on the new walls. Check for items left outside the floor or hanging over a new edge. Move them in **Floor plan** or press ⌘Z to undo the layout.

Each room supports 3–64 corners, with up to 24 rooms and 192 corners in total. Use straight wall segments. Crossing walls, overlapping floors and holes within a single room are unsupported.

From **Structure**, place a **Door** on a wall. Set its size and swing in the inspector. Doors cut openings in shared walls, perimeter walls and manually placed wall sections. Choose Panelled, Flush or Fluted, or use Open passage to keep the trim and remove the swinging leaf. The leaf affects the camera, clearance and shadow rays. A window is a luminous panel with width, height, sill and daylight controls. Choose Classic, Picture, Studio grid or Casement for the visible frame. Light transmission still uses the window opening and covering. Use the wall toggle to see into a room hidden behind a partition.

### Dress the set

- Choose **Seating**, **Tables**, **Decor**, **Lighting**, **Kitchen** or **Structure**. Use the arrows to page through longer rows. **Find a prop** searches across categories. Hover over an item and click its heart to save a favorite on this Mac. The heart beside Structure shows your favorites.
- Drag a miniature from the shelf with the closed hand. **Floor plan** previews its footprint at the correct scale and **3D room** shows the model in the set. A red dashed outline and **Can’t place here** badge appear when the model is outside the floor or cannot fit. Move it back to a valid spot and release to place it. Press Escape or release over a blocked spot to cancel. You can also click a miniature, then click to place it.
- Dragging a model stops it at walls and lets it slide along them. A model can pass through an opening if it fits. **Snap** also aligns nearby furniture to straight walls and matches the backs of adjoining sofa sections or cabinets. **Free** keeps wall constraints and skips alignment. Amber overlap messages still let you position furniture over other furniture.
- In **Kitchen**, drag **Sink** beside **Counter** with **Snap** on. The moving unit matches the depth and worktop height of its neighbor. To fix an older set, select a sink beside a counter and choose **Align to counter**. The sink’s **Worktop height** excludes the faucet.
- Drag **Kitchen → Wall cabinet** onto a wall in either view. In the floor plan it starts 4′ 6″ above the floor, leaving 18″ above a standard counter. Each cabinet starts 30″ wide, 30″ tall and 12″ deep. Drag vertically in **3D room** or set **Bottom from floor**. Use **Add left** or **Add right** to extend a row with matching cabinets. An occupied spot or the end of a wall disables that side.
- Select a **TV** and choose **Wall** to mount it on the nearest wall that fits. Or drag **Wall TV** from Decor or Structure onto a visible wall. Drag along the wall or up and down in 3D. Set **Bottom from floor** to enter a precise height. In the floor plan the small triangle points toward the viewer side of the screen. Choose **Stand** to put the TV back on furniture or the floor.
- Drop a small prop on a table, cabinet, TV console, island, counter, bench, box, fridge, stack of books or imported model. The **On** menu also lets you pick a support or return to the floor. Moving or rotating a support carries the stack. Removing it drops its contents to floor level. Placement uses the object's center and a flat top at the support's bounding height. Check uneven models visually.
- In the inspector, combine a palette color with **Grain**, **Linen**, **Stone**, **Tiles**, **Gingham**, **Stripes** or **Parquet**. The home panel sets the floor and walls for the entire layout.
- Choose **File → Import 3D Model…** (⌘I) or the **OBJ** button to add a Y-up Wavefront mesh. Try the [sample gem](Examples/Gem.obj). The longest side starts at 3 ft. Set the actual width, depth and height in the inspector. The importer reads vertices and faces, including negative indices, and embeds the geometry in saved shots. Use triangles or convex faces. UVs, material files, rigs and animations are ignored. Use up to 10 MB and 20,000 triangles per file, 60,000 imported triangles per setup and 180 total objects including the gear.

### Cast a scene

Drag **Person** from Seating to add another subject. Select any person to name them, set their height, pose and facing, and choose skin tone, glasses, hairstyle, outfit and colors. Select **Track this subject** on another person to change the tracking target. Devices in Manual mode keep their direction. Camera tracking offsets remain in effect. The tracked person stays in the scene. To remove them, track someone else first.

## Pose the subject

Choose the person icon under the monitor and select **Standing**, **Sitting**, **Prone** (face down), or **On back**. The subject can sit on a chair, bench, stool, ottoman, sectional, sofa, bed or floor and lie on a sofa, bed or floor. Use **Place subject on…** for automatic alignment, or drag the body center over the surface. Drag off it to return to the floor. Height follows the surface under the center. Seated people move with their seats. Drag the person off the seat to leave it. Standing and sitting support arm gestures. Lying poses keep the arms at rest.

Select a person and drag the gold handle in either view, or use **Rotation** in the inspector. Click the handle or press **⌘R** for a quarter turn. The small pointer in the floor plan shows which way a standing or seated person faces.

Turning a standing or seated person switches off **Face camera** for that person. Turn it back on to follow the lens again. The camera and all keys keep their target. For a lying subject, body rotation and **Turn head toward camera** are independent. The dot in the plan marks the head. Check limb clearance in 3D, particularly on small furniture.

## Keyboard shortcuts

| Keys | Action |
| --- | --- |
| ⌘, | Open Settings for appearance, the 3D renderer and benchmark results |
| ⌘N | Start a new empty room |
| ⇧⌘S | Save, open or manage rooms |
| ⌘1 / ⌘2 | Floor plan / 3D room |
| ⌘3 | Open or close the shoot plan |
| ⌘4 | Open or close On set |
| ⇧⌘M | Open or close the floating camera monitor |
| ⇧⌘R | Switch between Standard and Cinematic |
| ⌘L / ⌘I | Edit room shape / import OBJ |
| Arrows | Nudge along the plan axes by 3 inches with Snap or 1 inch in Free mode |
| Shift + arrows | Nudge 1 ft |
| ⌥↑ / ⌥↓ | Raise or lower the selected tripod or light stand by one inch. Add Shift for a foot. |
| ⌘R / ⇧⌘D | Rotate a preview or selection a quarter turn / duplicate an eligible object |
| Delete / Esc | Remove a removable selection / cancel placement |
| ⌘= / ⌘− / ⌘0 | Zoom in / zoom out / reset the 3D view |
| ⌘Z / ⇧⌘Z | Undo / redo |
| ⌘D / ⌘S / ⌘O | Save a shot / save a project / import a scan or project |
| ⇧⌘E | Export the current camera frame as a PNG |

## Navigate

Use the [four workspace tabs](#build-your-first-set) at the top of the window. The planner remembers your scene, selected shot and view as you switch tabs. Press the active planning tab’s shortcut again or Escape to return to the previous editor. Use the diagonal arrows on the room to hide or restore the monitor and controls.

- Drag empty space to orbit, or Option-drag over an object. Shift-drag pans the view. On the trackpad, scroll with two fingers to pan, twist to orbit and pinch or Option-scroll to zoom. A mouse wheel also zooms. The curved arrows orbit 45° at a time. The viewfinder resets navigation.
- Near walls and attached art cut away automatically. The layers button hides perimeter walls. Use the home panel to select hidden objects.
- **Find angles** samples every 5° at the requested frame width. Click a green dot to move the R6 and recenter it on the tracked person. Each key keeps its aim mode. Turn off **Face camera** to hold the actor's orientation.
- The editor starts with even lighting for visibility. The camera monitor always shows the simulated shot. Navigation and the 3D lighting toggle do not change the saved camera or light settings.

## Tune the moving 3D preview

Open **Blocking → Settings…** (⌘,) to choose a 3D room renderer and see frame timings. Changes apply immediately and persist across launches. **Automatic** times the example apartment on this Mac in the background. When the faster preview is available, Automatic adapts the long edge between 464 and 928 pixels as the render time changes. Selecting a specific renderer fixes its size limit. Metal becomes available after the image, picking and timing tests finish successfully. Use **Copy results** for the device, frame timings, comparison statistics and automatic choice. You can choose either CPU size or run the comparison again. If a particularly large set feels slow, choose **CPU · 464 px**.

**Last room update** shows how quickly the most recent moving frame and the sharp still became available. Blocking waits 145 ms after the last moving image before refining the still. If you move again, the still render stops and the newest orbit position takes priority. The camera monitor, stationary image and exports always use the CPU. See the [benchmark notes](Benchmarks/README.md) for details.

## Scan with your iPhone

Open [BlockingScan.xcodeproj](Phone/BlockingScan.xcodeproj) in Xcode. Select the BlockingScan target and choose your own team under Signing & Capabilities. If necessary change the bundle identifier to one available to your account. Select your connected LiDAR iPhone running iOS 17 or later and press Run. Approve camera access on the phone.

Use **Start scan**, walk around one room, then **Finish scan → Share room**. AirDrop the JSON to your Mac. Open it with **File → Import Scan or Project…**. Review placements before shooting. The import aligns to the longest wall and estimates a rectangular footprint from wall bounds. It includes walls, window markers and supported furniture. It omits door openings, multi-room connectivity and fine detail. For irregular rooms, check corners and remove or resize wall segments as needed. The Mac reads this companion's JSON, not arbitrary USDZ files.

## What to trust

Use the preview for composition, light direction, relative softness and shadow placement. The plan cone is a direction guide. Softboxes are round diffuse emitters. Their stands and housings are simplified. Fixture calibration estimates on-axis illuminance. Dimmer response, spectral color, weather, outdoor obstructions and exact camera response can differ on location.

Standard and the 3D room approximate one diffuse bounce using up to twelve of the strongest wall surfaces. Cinematic replaces this approximation with two diffuse bounces through the scene. It samples indirect light on a coarser grid, filters it across similar surfaces and traces reflections separately. Fine edges, glossy highlights and haze can show grain or softened detail. Reflected views have a limited bounce depth. The active camera and tripod appear in mirror reflections. Add a person to stand in for the operator and verify the shot on location.

The dollhouse uses a short viewing distance for haze, while the camera uses actual ray lengths. Placement warnings use approximate footprints and bounding boxes.

For a reality check, measure lens-to-subject distance, mark the floor, and frame the same shot with the actual camera at the same height and focal length. Lock exposure and white balance. Compare the left and right frame edges, nose shadow, and shadow on the back wall. Try the key at two distances with the dimmer unchanged. Use the real camera to choose exposure.

## Publish a production release

Each push to `main` starts the [Release Blocking workflow](.github/workflows/release.yml). If the commits since the last stable tag warrant a version bump, the workflow tests a clean install and upgrade from the source ZIP. It packages that same production app in a DMG, mounts it and verifies a copy in a temporary Applications folder. It then publishes the tag, release notes, DMG, source ZIP and both SHA-256 checksums on [GitHub Releases](https://github.com/calebcav/Blocking/releases). Use [Conventional Commits](https://www.conventionalcommits.org/en/v1.0.0/) for commit titles, including squash commits.

| Commits since the last stable tag | Example | Result from `v0.2.0` |
| --- | --- | --- |
| Breaking change with `!`, a `BREAKING CHANGE:` footer or a `BREAKING-CHANGE:` footer | `feat(project)!: change file format` | Major → `1.0.0` |
| Feature | `feat(camera): add a lens` | Minor → `0.3.0` |
| Fix, performance improvement or revert | `fix: restore the last shot`, `perf: speed up previews`, `revert: restore controls` | Patch → `0.2.1` |
| Other commits alone | `docs:`, `test:`, `chore:`, `refactor:`, `ci:` | No release |

The largest change wins once per release. The baseline is the highest reachable stable `vX.Y.Z` tag, or `0.1.0` for the original untagged app. The existing features make the first release `0.2.0`. Builds stamp a copy of `Info.plist` with the version and Git commit count. The installer ZIP carries those values so it works without Git history.

To preview a release before pushing, run `git fetch --tags` in a full clone, then `./version.sh next`. Empty output means there is nothing to release. Run `./version.sh` to see the app version. To rehearse locally, run `./test.sh` and `./Tools/package.sh`. Find the DMG, source ZIP and checksums under `.build/releases/`.

[DiskImage.swift](Tools/DiskImage.swift) sets the Finder window size and icon positions and draws the installation instructions at 1× and 2×. Packaging uses the system Python to install [dmgbuild](https://dmgbuild.readthedocs.io/) and its pinned dependencies in a temporary directory. Only release packaging needs access to PyPI. Installing Blocking and building from the source ZIP don't use these tools.

To retry a release, open **Actions → Release Blocking → Run workflow** and select **main**. You can also push the exact tag calculated for a commit on `main`. Reserve stable version tags for releases. After publication, choose **Blocking → Check for Updates…** in an older production copy.

## Build and verify

Run `./build.sh` for Blocking Dev or `./build.sh release` for Blocking. Both bundles are locally signed and verified before publication. Run `./test.sh` for projection, geometry, placement, save/load, synthetic room import, rendering, history, daylight, focus picking, depth of field, relative exposure, white balance, histograms, camera switching, aspect ratios, keyframes and PNG regression checks. Cinematography tests cover moving cast, independent focus pulls, presets, anamorphic coverage, LUT processing and actor-only movie export. Lighting tests cover published output, fitted falloff, direct metering, solar direction, window coverings, bounce, modifiers, RGB and haze. Rendering checks include isolated two-bounce color transfer, off-camera reflections in both modes, battery transitions, material response, cancellation and high-resolution output. Tests also cover room triangulation, doorway sightlines, parent chains, multiple subjects, OBJ picking, TV and lamp light, preview buffers and renderer selection. Run `./benchmark.sh` to compare the CPU and Metal previews. They generate `.build/shot.png`, `.build/Apartment.png` and `.build/Two-shot.png`. The companion needs a real supported device to capture a scan.

[Canon EOS R6 specifications](https://www.usa.canon.com/support/p/eos-r6?subtab=downloads-firmware) · [Nanlite FS-300B specifications](https://nanliteus.com/products/fs-300b-ac-powered-bi-color-led-monolight)
