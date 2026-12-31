# BlinkCursor

Native Swift macOS menu bar app: gaze moves the cursor, a long blink clicks. Read `docs/PLAN.md` for the design, the current step and the pass criteria.

## Layout

- `Sources/GazeCore/`: pure logic (calibration, filtering, blink detection, pointer control). No AVFoundation, Vision, AppKit or CoreGraphics event code here. Time is always passed in, never read from a clock, so tests are deterministic.
- `Sources/BlinkCursor/`: camera, Vision, UI and mouse output.
- `Tests/GazeCoreTests/`: tests with synthetic data.
- `scripts/bundle.sh`: builds and signs `dist/BlinkCursor.app`.

## Workflow

- Development happens on Windows with no Swift toolchain. GitHub Actions (`macos-26`) is the compiler and the test runner. Real tracking is tested by the owner on a MacBook Neo.
- Every change goes through a pull request into `main`. CI must pass.
- A `v*` tag publishes a signed zip to GitHub Releases. The version comes from the tag.
- Keep `docs/PLAN.md` current in the same pull request as the change.

## Rules

- No third-party packages without a reason written in `docs/PLAN.md`.
- Never save or transmit camera frames.
- Losing the face must never count as closed eyes, so it can never click.
- Never commit certificates, keys or passwords. Signing material lives in GitHub Secrets.
- Do not change the bundle identifier `io.github.jomosquito.blinkcursor` or the signing certificate. macOS ties the camera and Accessibility permissions to them.
