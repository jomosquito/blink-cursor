# BlinkCursor: control a Mac with eyes and blinks

## Context

A macOS app where the eyes move the cursor and a blink clicks. There is no code yet.

Your choices:

- **Test Mac:** MacBook Neo (A18 Pro, 8 GB memory, 1080p camera, 13-inch screen).
- **Cursor:** eyes jump it to an area, small head movements fine-tune it.
- **Click:** hold both eyes shut for about 0.4 seconds. Natural blinks do nothing.
- **Repo:** public, under `jomosquito`.

This PC runs Windows, so code is written here, GitHub builds the app on its Macs, and you test the download on the Neo. You do not need Xcode.

**Done means:** after calibration, you can open an app, hit a normal-size button and close a window without touching the trackpad, and natural blinks do not click.

## How it works

| Step | What happens | Built with |
|---|---|---|
| 1. See | Read camera frames, keep only the newest | AVFoundation |
| 2. Find | Locate pupils, eye outlines, nose, head angle | Apple Vision |
| 3. Map | Turn eye and head position into a screen point | Calibration: 9 dots, ridge regression |
| 4. Steady | Remove jitter, then choose eye jump or head nudge | One Euro filter plus a small state machine |
| 5. Act | Move the cursor and click | CGEvent |

**Stack:** native Swift menu bar app, Swift Package Manager, macOS 26 or newer, no third-party packages. All video stays on the Mac and is never saved.

**Behavior rules**

- **Eye jump:** happens only when gaze settles outside a radius around the cursor. Inside it, only head movement moves the cursor.
- **Click:** the cursor freezes when the eyes start closing, so the click lands where you were looking. A sound plays at 0.4 seconds and the click fires when you reopen. Closures over 1.5 seconds count as resting.
- **Lost face:** never counts as closed eyes. Tracking stops until the face returns.
- **Safety:** the app starts paused. A global shortcut pauses it, and touching the trackpad takes over immediately.

## Repo layout


- `Package.swift`
- `Sources/GazeCore/`: pure logic with no camera or screen (`Calibration`, `OneEuroFilter`, `PointerController`, `BlinkDetector`)
- `Sources/BlinkCursor/`: the app (`CameraCapture`, `FaceTracker`, `MouseOutput`, `CalibrationView`, menu bar, permissions)
- `Tests/GazeCoreTests/`: tests with synthetic eye data
- `scripts/bundle.sh`: builds and signs `BlinkCursor.app`
- `.github/workflows/ci.yml`: tests, builds and signs; on a version tag it also publishes the release
- `CLAUDE.md`, `README.md`, `docs/PLAN.md`

## Steps

1. **Repo and project link.** Create the public repo, clone it to the folder above, move this Claude session there, and add `CLAUDE.md`. Commits use your GitHub no-reply address so your email stays out of the public history. After the first commit, all work goes through pull requests.
2. **CI/CD.**
   - Each pull request builds and runs tests on a `macos-26` runner.
   - Each version tag publishes a zipped app under GitHub Releases.
   - Releases are signed with one self-signed certificate, stored in GitHub Secrets and never in the repo. Without a stable signature, macOS can forget the Accessibility permission after every update.
3. **Tracking test (decision point).** Ship a small build showing camera view, pupil dots, eye openness, frame rate and calibration error. It does not move the cursor. You run it on the Neo and send me the numbers.
   - **Pass:** at least 20 frames per second, typical error under 2.5 cm, and long blinks clearly separate from open eyes.
   - **Fail:** keep the rest of the design and replace step 2 (Find) with a stronger Core ML eye model.
4. **Cursor.** Add eye jump, head nudge, pause shortcut and trackpad takeover.
5. **Blink click.** Add the long-blink click, sound and cursor freeze.
6. **Tune and release v0.1.** Add sliders for blink time, smoothing and head speed. Save calibration, and write the install guide.

Each step from 2 onward is its own pull request. Steps 3 to 5 each need about 10 minutes of your testing on the Neo.

**Left out of v0.1:** right-click, drag, scrolling, multiple screens, App Store, and Apple notarization (needs the paid Apple Developer Program).

## Risks

- **Pupil accuracy is unproven.** I found no published accuracy for Apple Vision pupils. Step 3 tests this before the rest is built.
- **First launch is blocked.** The app is not notarized, so you must choose Open Anyway in System Settings > Privacy & Security.
- **Lighting, glasses and posture** affect accuracy. Recalibration must take under 30 seconds.

## Verification

- **Automated, every pull request:**
  - A 0.15 s blink does not click, a 0.5 s blink clicks once, and a 2 s closure does not click.
  - A lost face never clicks.
  - Calibration recovers a known mapping from noisy data.
  - Head nudges do not trigger an eye jump.
- **Signing:** `codesign -d -r-` shows the same requirement across two releases, and the Accessibility permission survives an update.
- **On the Neo:**
  - Hit 10 on-screen targets; at least 8 succeed on the first try.
  - Read normally for 2 minutes with zero accidental clicks.
  - Confirm that the pause shortcut and trackpad takeover work.

## Progress

- 2026-12-31: Step 1 done. Repo created.
- 2026-12-31: Step 2. CI builds, tests, signs and starts the app. Tags with a suffix (`v0.1.0-test.1`) publish a prerelease.
- 2026-12-31: Step 3 built: tracking test app. Waiting for results from the MacBook Neo.
- 2026-12-31: The app updates itself from GitHub Releases, accepting only builds with its own signature, and sends results through a prefilled GitHub issue.
