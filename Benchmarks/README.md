# Moving the 3D room

The test asks whether Blocking can double the long edge during an orbit while keeping the 95th percentile render time within 16.7 ms. The sharper preview has about four times as many pixels. These timings cover frame generation. Display refresh and SwiftUI presentation add time.

## M5 Pro hardware results

**Automatic selected Metal at 928 px for both sets.** The [December 14, 2026 run](M5-Pro-2026-12-14.txt) used an Apple M5 Pro on AC power. Each renderer and size had two warmup frames and 24 measured orbit angles alternating between studio and set lighting.

| Set at 928 px | CPU median | Metal median | Median speedup | CPU 95th percentile | Metal 95th percentile |
| --- | ---: | ---: | ---: | ---: | ---: |
| Example apartment | 4.24 ms | 1.80 ms | 2.36× | 8.66 ms | 2.87 ms |
| Eight rooms, 97 items, four key lights | 6.56 ms | 2.93 ms | 2.24× | 14.04 ms | 5.30 ms |

On the larger set, Metal saved 8.74 ms at the 95th percentile. Both renderers met the 16.7 ms target. This run measured moving previews only for the GPU. The sharp still view, camera monitor and exports continue to use the CPU. Battery performance remains untested.

Each set passed seven reference views at 464 × 310. All 140 apartment picks and 399 larger-set picks matched the CPU. Both sets reported 0.000% silhouette mismatch. The worst view in each set had 0.001% of pixels differing by more than 16 levels in a color channel, within the 0.6% limit. The largest individual differences were 38 and 101 levels, respectively.

## Check GPU hardware

Double-click [Review GPU.command](../Review%20GPU.command) in Finder on the Mac running Blocking. It runs the same comparison as **Blocking → Settings…** on the example apartment, then on a larger eight-room set built from four copies of the apartment. It uses the project shader, reports if the installed shader differs and leaves the app and saved work untouched.

The report includes the power source, detected devices, image and picking checks, timing for both preview sizes and the recommended mode for each set. The larger set's recommendation is for comparison only. Automatic in Blocking uses the original apartment. Keep the Mac on the same power source and avoid running a second benchmark during the test.

The command saves the latest hardware results locally in `.build/gpu-review/on-mac.txt`. If no device is visible it writes `.build/gpu-review/cpu-only.txt` separately. A CPU-only run leaves Metal verification open. A device name confirms detection. Look for **Metal pipeline ready** to confirm shader compilation and **Metal 928 px** for the measured result. If either is missing, check the error or image comparison in the report. The launcher runs the executable and shader in a fresh temporary folder so files in the results folder cannot shadow Metal headers.

## Reproduce the comparison

1. Run `./test.sh` for the preview buffer, lighting, picking and renderer selection checks.
2. Run `./benchmark.sh` from the project folder. It builds optimized Swift and C++ code and assembles the same shader bundled with the app. It writes CPU reference frames to `.build/benchmark/` and prints their SHA-256 hashes and render times. With Metal available it checks the GPU output against the CPU before collecting GPU timings. A missing device is reported separately from a failed compilation or comparison.
3. Open **Blocking → Settings…** (⌘,) to see the results for this Mac. Choose **File → Open Example → Apartment**, orbit in both lighting modes and check **Last room update**. This measures the last completed update from the start of the render task through the first preview, the 145 ms pause and the sharp image assignment. It includes time waiting for an in-flight render. It excludes display presentation.

## CPU results from the development session

The [apartment](../Examples/Apartment.json) uses a 960 × 640 viewport, a 36° elevation and 24 evenly spaced orbit angles. The reference pass has no selection. The moving image is 464 × 309 with one sample and the stationary frame is 1350 × 900 at the editor's 12-sample setting. Each sharp render is a single measurement at 36° yaw. Results vary with hardware and concurrent work.

| CPU reference | Median | 95th percentile | Sharp render |
| --- | ---: | ---: | ---: |
| Original studio | 1.23 ms | 2.33 ms | 92.8 ms |
| Updated studio | 0.97 ms | 1.83 ms | 76.6 ms |
| Original set lighting | 2.03 ms | 3.23 ms | 154.4 ms |
| Updated set lighting | 1.49 ms | 2.80 ms | 128.5 ms |

The in-app trial selects the subject, warms up twice and times another 24 views per renderer and size, alternating between studio and set lighting. Each timing includes scene preparation, image creation and, for Metal, upload and readback.

| Moving preview | Median | 95th percentile |
| --- | ---: | ---: |
| CPU at 464 px | 1.31 ms | 2.85 ms |
| CPU at 928 px | 4.45 ms | 9.78 ms |

The CPU at 928 px met the target here. Both studio and lit reference views matched the original pixels in moving and stationary frames. The 800 × 450 Two-shot matched exactly. In Morgan one channel of one pixel changed by 1 out of 255.

After enabling multiple key lights, the moving and stationary room references matched the previous single-key build exactly. Two-shot and Morgan each differed in one pixel by a single channel step.

## Metal acceptance checks

The CPU upload test separately checks seven input buffers, including the softbox array. On the example apartment, the shared CPU code produced identical silhouettes and 140 matching interior object picks across seven views. The largest channel difference was 1 out of 255.

On a Mac with Metal, Blocking compiles the shader at runtime. The comparison covers three studio views with different wall cutaways, two lit views, one with two keys, a TV and a lamp, and a seventh with calibrated output, bounce, a reflector, blinds, sun and haze. Each frame must have selectable objects. Each sampled object ID must agree with the CPU picking ray. Per view the average absolute RGB channel difference must be below one byte value, the alpha silhouette mismatch below 0.2%, and fewer than 0.6% of pixels may differ by more than 16 in any RGB channel. These are engineering tolerances for the preview.

Automatic mode chooses the 928 px Metal preview when it passes these checks, meets the time target and beats the sharper CPU median or rescues a missed CPU target. Otherwise it uses the sharper CPU preview if that meets the target, then the original 464 px preview. A failed GPU frame returns the editor to CPU rendering. Keep the sharp stationary render, monitor and exports on the CPU until there is evidence to expand GPU use.

## Resuming an orbit

The motion test in `./benchmark.sh` exercises the same scheduler as the 3D room. It sends 72 positions at 120 Hz, waits for refinement to begin and then requests movement again. It also submits a burst of 50 updates, verifies that only the last position renders and compares the resulting sharp image to a fresh CPU render. Stopping the view must prevent any late image from appearing.

The development test used the apartment at 960 × 640 with the CPU preview fixed at 928 px. Each figure below is the median of four restarts about 12 ms into the sharp pass. The original run reproduced the previous serial renderer's cancellation policy. The new run used the live scheduler. These are small samples of CPU image delivery time, excluding macOS event handling, display refresh and compositing.

| Lighting | Original restart | Updated restart |
| --- | ---: | ---: |
| Studio | 40.2 ms | 5.9 ms |
| Set lighting | 56.2 ms | 9.0 ms |

The updated run delivered all 72 requested previews in each mode. When a frame takes longer than the interval between requests, the editor finishes the active moving image and draws the latest pending position next. A sharp frame can stop between rows. The renderer reuses geometry while the set and visible walls stay the same. The existing six reference images matched the previous multi-key build pixel for pixel.

With a 928 px maximum, Automatic reduces the long edge in steps of 116 pixels after two consecutive renders over 13 ms, down to 464 pixels. Eight consecutive frames below 6 ms increase it by one step. Manually selected sizes stay fixed. The final sharp view uses the same quality as before.


## Light Lab

The optimized CPU test rotates the [Light Lab](../Examples/Lighting-lab.json) shots with haze through 48 positions after four warm-up frames. It uses the same adaptive size budget and geometry cache as the moving preview. Times include scene preparation and rendering. They exclude SwiftUI and display refresh.

| Shot | Adaptive long edge | Median | 95th percentile |
| --- | ---: | ---: | ---: |
| 05 · Blinds + haze | 696–812 px | 8.74 ms | 11.99 ms |
| 06 · Blue rim | 696–812 px | 9.74 ms | 13.05 ms |

Compared with the Phase 2 CPU references, studio preview, sharp studio, lit preview and Two-shot matched exactly. Three pixels in the sharp lit frame and one in Morgan changed by a maximum of one channel value out of 255. The original apartment scheduler test delivered 72 of 72 previews in both modes.

## Cinematic stills

Run `./benchmark.sh` to render the [cinematic study](../Examples/Cinematic.json) at the enlarged monitor’s 800-pixel setting. The six files in `.build/benchmark/` are named `Cinema-1.png` through `Cinema-6.png`. Each timing below measures a single CPU render. The monitor also waits for edits to settle before starting refinement.

| Camera view | First shot | Second shot |
| --- | ---: | ---: |
| Portrait, Standard / Cinematic | 160 ms | 161 ms |
| Matte partition / mirror | 197 ms | 200 ms |
| Matte tabletop / gloss and metal | 312 ms | 377 ms |

Separate PNG checks rendered and decoded the mirror at 3840 × 2160 in 9.3 seconds, the tabletop in a 1080 × 1920 crop in 5.7 seconds and the portrait with scope bars at 2560 × 1440 in 2.7 seconds. Camera settings, focus, area lights, haze and scene complexity affect these times.

The six original apartment reference images matched the Phase 3 images pixel for pixel. The 928 px CPU moving preview took 4.51 ms at the median and 9.45 ms at the 95th percentile. The scheduler delivered all 72 positions in both lighting modes. See the [M5 Pro hardware results](#m5-pro-hardware-results) for the separate GPU comparison.
