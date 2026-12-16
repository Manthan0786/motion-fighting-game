# Motion-Controlled 3D Fighting Game

**Project status:** Prototype specification\
**Target hardware:** Apple Silicon MacBook M4, iPhone camera, MacBook
built-in camera\
**Primary developer workflow:** Cursor\
**Initial cost target:** \$0 in model subscriptions and paid services\
**Game scope:** Single-player, local 3D fighting prototype (Player vs
CPU)

------------------------------------------------------------------------

## 1. Mission

Build a playable, simple 3D fighting game in which a human player
controls a rigged in-game character using their real full-body movements
captured by either:

1.  An iPhone camera connected to the Mac, or
2.  The MacBook's built-in camera.

The player must be able to choose the active camera source. The selected
camera supplies live video to a local motion-tracking application. The
application estimates the player's body pose, converts it into a stable
stream of body-joint data, and sends that data to the game. The game
uses the data to animate and control the player character in real time.

A CPU opponent fights the player using deterministic, predefined game
logic and authored animations. The CPU does not need a generative AI
model.

The first goal is a reliable, measurable prototype---not a
commercial-quality fighting game. The phrase **full-body control** means
that the major body landmarks available from the tracking system influence
the game character. It does not promise studio-grade motion capture,
individual finger tracking, perfect joint rotations, or exact 1:1
reconstruction of every movement in physical space.

## 2. Product vision and guiding principles

### Product vision

A person stands in front of a camera, sees a 3D character respond to
their real movements, and can fight a CPU opponent in a small 3D arena.

### Guiding principles

-   **Motion first:** Prove camera capture, pose estimation, data
    transport and character response before building combat content.
-   **Responsive, not falsely promised as lag-free:** Measure end-to-end
    latency and optimize it. Never claim zero latency.
-   **Local-first:** Run capture, pose estimation and game logic locally
    on the Mac wherever supported. No cloud AI, subscription or account
    should be required for the prototype.
-   **Simple visuals, sound engineering:** Use placeholder or simple
    low-poly assets initially. Prioritize stable tracking and playable
    mechanics over visual polish.
-   **Modular architecture:** Keep camera capture, pose estimation,
    motion interpretation, networking and game logic separate.
-   **Observable behaviour:** Provide debug views, connection status,
    tracking-validity indicators, any available confidence values, frame
    rates and latency measurements.
-   **Graceful failure:** If tracking is lost or the pose is invalid, the
    character should return safely to a neutral/idle state rather than
    jump unpredictably.
-   **Evidence before assumptions:** Verify actual API availability,
    camera discovery, pose quality and latency on the target Mac before
    committing to the full implementation.

## 3. Target user and primary user story

### Primary user

A developer/tester using an Apple Silicon Mac (initially an M4 MacBook)
and either an iPhone camera or the MacBook's built-in camera.

### Primary user story

> As a player, I want to select my iPhone or MacBook camera, stand where
> my full body is visible, and have my real full-body movements control
> a 3D game character with minimal noticeable delay, so I can fight a
> CPU opponent using my own movements.

### Supporting user stories

1.  As a player, I want to see whether the camera is connected and
    whether my full body is visible before starting.
2.  As a player, I want a calibration step so the system can establish
    my neutral standing pose and camera-relative movement range.
3.  As a player, I want the character to follow my torso, arms, legs and
    body posture rather than only trigger canned punch buttons.
4.  As a player, I want the game to recognize basic combat
    actions---punch, kick, block, crouch and dodge---when those actions
    can be inferred reliably.
5.  As a player, I want a CPU opponent that can approach, attack,
    defend, recover and react to hits.
6.  As a player, I want to pause, recalibrate, change camera source and
    return to the menu.
7.  As a developer, I want a tracking debug screen showing detected
    joints, tracking validity, any confidence values exposed by the active
    API, incoming data rate and latency.
8.  As a developer, I want to run the motion-tracking component
    independently of the game to diagnose camera or pose-estimation
    problems.

## 4. Explicit prototype scope

### In scope

-   macOS application running on Apple Silicon.
-   Camera source selection: iPhone camera or built-in Mac camera.
-   Only one camera source is active at a time in the first prototype.
-   Camera preview and camera permission handling.
-   Primary tracking path: Apple's Vision 3D body-pose request,
    `VNDetectHumanBodyPose3DRequest`, subject to the feasibility test.
-   Optional 2D pose fallback for diagnostics or reduced-functionality
    mode; 2D data must never be labelled or treated as equivalent to 3D.
-   Body-joint normalization and coordinate conversion.
-   Local communication between tracker and game.
-   Simple 3D arena.
-   One rigged player character.
-   One CPU opponent.
-   Approximate full-body pose replication for the major landmarks
    Vision supplies (head, torso/spine, shoulders, elbows, wrists, hips,
    knees and ankles), mapped onto a simple humanoid rig.
-   Separate game-space locomotion controls derived from body movement;
    do not assume the sparse pose landmarks alone provide perfect
    foot-planting or exact physical-world translation.
-   Basic combat actions: punches, kicks, guard/block, crouch and
    lateral/torso dodge where reliably detectable.
-   Health bars, round state, hit feedback, pause and reset.
-   Debug mode and latency/performance measurements.
-   A keyboard fallback for testing game mechanics without the camera.

### Out of scope for the first prototype

-   Online multiplayer, matchmaking, accounts or leaderboards.
-   Cloud processing or paid AI APIs.
-   Training a custom neural network.
-   Multiple players or multiple tracked people.
-   Simultaneous multi-camera fusion.
-   Full motion-capture fidelity or guaranteed 1:1 world-space movement.
-   Complex cinematic story, progression, inventory or monetization.
-   Commercial-quality character models, environments, sound or visual
    effects.
-   Automatic learning of new fighting moves.
-   Shipping to iPhone as a standalone game.
-   Production anti-cheat or competitive balancing.

## 5. Recommended technology stack

### Game

-   **Godot 4.x, stable release:** 3D rendering, scene management,
    character rigs, animation, physics, collision, UI and CPU behaviour.
-   **GDScript:** Initial game implementation. Prefer GDScript over
    adding C# complexity unless a measured technical need emerges.
-   **Godot Skeleton3D / AnimationTree:** Apply pose data to the player
    rig and blend tracking with procedural stabilization. Use custom or
    supported IK only after verifying the selected Godot stable version;
    do not base the design on deprecated `SkeletonIK3D`.
-   **Godot physics and collision shapes:** Combat hitboxes, hurtboxes,
    ground checks and movement constraints.

### Camera and motion-tracking companion app

- **Swift:** Native macOS motion-tracker application.
- **AVFoundation:** Enumerate, select and capture from supported cameras.
- **Apple Vision:** Use `VNDetectHumanBodyPose3DRequest` as the primary
  candidate. The API is available starting with macOS 14 and returns 17
  body-joint landmarks in 3D space. The request can run without depth
  data; available depth data can improve accuracy.
- **2D fallback:** `VNDetectHumanBodyPoseRequest` may be used for a
  degraded fallback or diagnostics only. The application must clearly
  identify whether the current stream is 3D or 2D.
- **CoreVideo / CVPixelBuffer:** Efficient camera-frame handling.
- **SwiftUI or AppKit:** Camera selection, preview, calibration and
  diagnostics UI.

Important Vision constraints that must shape the design:

1. The 3D request returns 17 defined landmarks, not a complete
   motion-capture skeleton. It does not provide finger joints, toes, a
   full neck chain or every bone needed by a detailed game rig.
2. The 3D positions are expressed relative to the body's root/hip
   reference; Vision also provides camera-relative position helpers.
   The tracker must understand and explicitly convert these coordinate
   spaces rather than treating every value as a world-space position.
3. The 3D request processes the most prominent person in the frame and
   produces one body observation. The prototype therefore supports one
   visible player only.
4. The request does not require a depth stream, but depth can improve
   accuracy. Do not assume either the MacBook camera or an iPhone used
   through Continuity Camera supplies a usable depth stream to the Mac
   capture session. Detect and report depth availability; test both
   cameras independently.
5. A 3D pose estimate from a single RGB camera is still an estimate.
   Fast motion, occlusion, poor lighting, camera angle and turning away
   from the camera can reduce reliability.
6. Do not assume a meaningful measured player height is available from
   these camera streams. Use calibration and body-relative scale for the
   game unless the API explicitly reports a valid height estimate.

Verify the deployment target and SDK availability by compiling a small
sample on the actual Mac. If the 3D request fails or proves too unstable,
report the evidence and propose a reduced 2D prototype; do not silently
pretend 2D tracking provides full 3D movement.

### Game skeleton and animation

- Use Godot `Skeleton3D` and `AnimationTree`/`AnimationPlayer` for the
  character rig and animation blending.
- Use a simple humanoid rig with clearly documented bone names and
  mapping.
- Use a small custom two-bone IK implementation or an IK modifier that
  exists in the selected stable Godot version where needed.
- Do not select deprecated `SkeletonIK3D` as the default architecture.
- The sparse Vision landmarks must be converted into stable bone
  directions/rotations and procedural constraints; do not assume a
  Vision landmark maps one-to-one to every rig bone.

### Communication

-   **UDP over localhost:** Initial low-overhead transport from the
    Swift tracker process to Godot on the same Mac. Bind to loopback
    (`127.0.0.1`) only; this is not a network multiplayer feature.
-   Use a versioned, compact packet format. JSON is acceptable for the
    first debug spike; prefer a compact binary format or carefully
    optimized JSON only after profiling.
-   Include protocol version, sequence number, monotonic capture
    timestamp, send timestamp, active camera identifier, pose mode
    (`vision_3d` or `vision_2d_fallback`), tracking state, joint
    positions and validity information. Include confidence only when
    the selected Vision result exposes a real confidence value.
-   Keep packets small and self-contained. Use JSON for the first
    protocol spike if it simplifies debugging; profile packet size and
    parsing before considering a binary format.
-   Use a heartbeat or timeout so Godot can detect a stopped tracker.
-   Do not use a cloud server or internet connection for local gameplay.

### Development and quality

-   **Cursor:** Code editor and AI-assisted implementation. Cursor is
    not a runtime dependency.
-   **Git:** Version control from the first commit.
-   **Godot built-in debugger and profiler.**
-   **Xcode / Swift toolchain:** Build and debug the native tracker.
-   Automated tests for coordinate transforms, packet parsing, movement
    classification and CPU state transitions.

### Cost

The prototype should be possible without a paid AI-model subscription.
Apple Vision is an on-device system framework that uses Apple's
provided machine-learning capability; the project does not need to
subscribe to a separate AI model or call a cloud AI API. Godot and the
Apple developer tools needed for local development are available
without a paid game-engine subscription. Do not purchase assets or
services without asking first. Cursor is the developer's coding tool,
not a runtime dependency.

## 6. High-level architecture

The project contains two local applications/processes during the
prototype. It is acceptable to launch the Swift tracker and Godot game
separately at first; automatic launch/orchestration can be added only
after both programs work independently.

### A. Motion Tracker (Swift/macOS)

Responsibilities:

1.  Discover available camera devices.
2.  Let the user select iPhone camera or MacBook camera.
3.  Request camera permission using the macOS permission flow and show a
    live preview. Include the correct camera usage description in the
    app's Info.plist.
4.  Capture frames using AVFoundation.
5.  Run body-pose estimation using Apple Vision on a background queue.
6.  Assume one player in frame. Do not build multi-person selection or
    persistent identity tracking for this prototype.
7.  Convert Vision output into a documented, normalized coordinate
    system.
8.  Attach timestamps and per-joint confidence only where the selected
    Vision result actually exposes it. Otherwise report observation and
    joint validity without inventing confidence values.
9.  Apply only light filtering needed to reduce jitter; avoid filters
    that add excessive delay. Configure capture so slow processing does
    not build an unbounded queue of stale frames; prefer dropping late
    frames to increasing latency.
10. Perform calibration and emit normalized pose packets.
11. Send packets to the local Godot game over UDP.
12. Expose tracking status, dropped frames, processing time and camera
    details.

### B. Game (Godot)

Responsibilities:

1.  Start the arena and player/CPU characters.
2.  Receive and validate pose packets.
3.  Reject stale, malformed or out-of-order packets.
4.  Convert normalized pose data to the game's coordinate system.
5.  Drive the player character rig using joint targets, inverse
    kinematics or a hybrid animation approach.
6.  Apply safe movement constraints so noisy pose estimates do not
    teleport or destabilize the character.
7.  Recognize combat actions from pose history and movement velocity.
8.  Run CPU finite-state-machine behaviour.
9.  Handle collision, hit detection, health, rounds and UI.
10. Display diagnostics when debug mode is enabled.

### Data flow

`Selected Camera → AVFoundation → Apple Vision → Pose Normalization / Filtering → UDP → Godot Pose Receiver → Character Rig / Combat Recognition → Player vs CPU`

## 7. Camera requirements

### Camera source selection

-   User can select **iPhone Camera** or **MacBook Camera** from a setup
    screen. These are alternative inputs; do not fuse them in the first
    prototype.
-   Enumerate devices through AVFoundation and identify the iPhone using
    the device metadata exposed by macOS. Apple's Continuity Camera
    sample discovers compatible iPhone cameras as external capture
    devices (including `.externalUnknown` discovery).
-   The app must clearly show which camera is active, its reported model
    or device name, resolution, frame rate and whether depth data is
    actually available.
-   Only one source is active at a time for the initial version.
-   Switching cameras must stop the old capture session cleanly and
    start the new one.
-   If an iPhone is not available, the Mac camera must remain usable.
-   If a camera disconnects, show a clear error and offer retry or
    switch source.

### iPhone camera connection

-   Investigate Apple's Continuity Camera support through AVFoundation.
-   Test a wired USB connection first where supported, then test
    wireless Continuity Camera if available.
-   Do not assume a USB connection automatically guarantees lower
    latency or that either connection supplies depth data; measure both
    behaviours.
-   Document required macOS/iOS versions and user settings.
-   Do not build a separate iPhone app unless the native macOS
    camera-device approach proves insufficient.

### Camera framing and environment

-   The player should stand far enough away for the entire body,
    including feet and hands, to remain visible.
-   The initial setup should guide the player to place the camera
    steadily at approximately waist-to-chest height, facing the player.
-   Use even lighting and a reasonably uncluttered background.
-   The system should warn when important joints are out of frame or
    confidence is too low.
-   Initial prototype assumes one person, full body visible, facing the
    camera or slightly angled toward it. Turning fully sideways or away
    from the camera is not a guaranteed supported pose.
-   The camera remains stationary during a round.
-   Keep the player inside a clearly marked physical play area with a
    clear floor and enough room to move safely.

## 8. Motion tracking and coordinate requirements

### Pose data

For the primary 3D path, use only the joint names actually exposed by
`VNDetectHumanBodyPose3DRequest.supportedJointNames`. Apple's documented 3D
body pose representation contains 17 landmarks covering:

- Left and right shoulders, elbows and wrists.
- Left and right hips, knees and ankles.
- Head landmarks (including top/center head points).
- Spine, root/hip center and shoulder center.

The exact enum names and available points must be read from the installed
SDK at runtime/development time; do not hard-code guessed names. Do not
claim that Vision provides neck joints, fingers, toes, facial landmarks
or every game-skeleton bone unless a separate verified API supplies
them. Derived landmarks must be labelled as derived and must not be
presented as detected data.

The Vision 3D request returns one observation for the most prominent
person. Apple's documented request returns the 17-point set as a whole,
not an arbitrary partial subset. Treat no observation or a failed point
lookup as tracking unavailable/degraded. Keep the 2D fallback schema
distinct from the 3D schema.

### Coordinate conventions

Create one canonical internal coordinate convention and document it.
For the 3D Vision path, document the difference between the coordinate
values returned for a recognized joint: the joint position is relative
to the body's root joint; `localPosition` is relative to that joint's
parent; and `cameraRelativePosition(_:)` returns a camera-relative
position. Apple's 3D positions are in meters, but they are not
automatically Godot world coordinates.

For the game's normalized representation, use:

- X: player's left/right relative to the camera/player calibration.
- Y: vertical.
- Z: toward/away from the camera only when the 3D estimate is valid.
- Body-relative scale and neutral-pose offsets from calibration.
- A separate root/body-center estimate for bounded game-space
  locomotion.

Do not infer reliable forward/backward travel from 2D screen scale alone
and do not represent missing depth as a real Z value.

The implementation must explicitly handle:

- Vision image-origin and axis conventions.
- Camera mirroring and left/right joint identity.
- Camera orientation, aspect ratio, crop and image rotation.
- Root-relative versus camera-relative 3D values.
- Whether input is 2D or 3D.
- Conversion from Vision coordinates to the game's and rig's
  coordinate systems.
- Unit conversion and scale normalization.

Never assume raw Vision coordinates can be applied directly to a Godot
skeleton.

### Calibration

Provide a short calibration flow:

1.  Ask the player to stand upright, facing the camera, with feet
    visible and arms relaxed.
2.  Capture a short stable sample.
3.  Estimate body center, body scale and neutral joint positions.
4.  Ask the user to make a small left/right shift and a small forward/back
    lean to check axis direction and depth responsiveness. Do not require
    unsafe or exaggerated movement.
5.  Store calibration for the current session.
6.  Allow recalibration at any time.
7.  Reject calibration if key joints are missing or pose quality is poor.

### Smoothing and prediction

-   Use a low-latency filter, not heavy temporal smoothing.
-   Track and expose filter delay.
-   Do not add speculative movement prediction until baseline tracking
    is measured.
-   If prediction is introduced, keep it bounded and make it easy to
    disable.
-   Preserve raw pose values in debug mode so smoothing effects can be
    compared.

### Tracking-loss behaviour

-   If the pose observation is missing, required landmarks cannot be
    read, or any available confidence value falls below a configurable
    threshold, mark the pose as degraded.
-   Briefly tolerate small gaps only if safe.
-   If tracking is lost beyond a short timeout, blend the character
    toward a safe neutral/idle pose.
-   Never let stale packets continue driving the character indefinitely.

## 9. Player character requirements

### Character asset and rig

-   Use a simple, low-poly or placeholder 3D humanoid character.
-   The character must have a usable humanoid skeleton with documented
    bone mapping for head, torso/spine, shoulders, upper/lower arms,
    hips, upper/lower legs and feet.
-   Prefer a rig that can be controlled through Godot Skeleton3D,
    AnimationTree and custom or supported IK.
-   A simple stylized/low-poly rig is preferred over a detailed rig with
    many bones that cannot be driven by the sparse tracking landmarks.
-   Use an openly licensed or self-created asset; record its license.
-   Avoid spending time on custom high-detail art during the prototype.

### Movement replication

The target is full-body response, not merely button-triggered canned
animations.

-   Head and torso should respond to tracked pose.
-   Shoulder, elbow and wrist positions should influence arm pose.
-   Hip, knee and ankle positions should influence leg pose.
-   Character movement must remain grounded and physically plausible.
-   Use a hybrid retargeting approach: calculate bone directions or
    rotations from tracked landmark pairs, then use IK/constraints to
    preserve limb lengths and joint limits.
-   Do not move every bone directly to a camera-space point. The game
    rig has its own bind pose, bone axes and hierarchy; build and test
    an explicit retargeting map.
-   Do not force direct camera-space world translation onto the
    character. First map body-relative pose and use deliberate
    game-space movement rules.
-   Separate upper-body pose replication from locomotion so the
    character does not drift uncontrollably.
-   Treat this as approximate live pose retargeting from 17 sparse
    landmarks, not full optical motion capture or exact 1:1 body
    reconstruction.

### Full-body movement interpretation

For the first playable version, support these goals in order:

1. Neutral standing and stable full-body idle pose.
2. Left/right arm movement and torso lean.
3. Knee bend/crouch and leg lift.
4. Forward arm extension/punch candidate.
5. Guard/block pose candidate.
6. Kick candidate.
7. Lateral dodge/lean.
8. Bounded forward/backward and lateral game-space locomotion, only if
   the camera-relative 3D estimate proves stable enough.

The system should still render the live body pose when an action is not
classified as a combat move. Do not make a hit depend on action
classification alone; validate contact and attack state in the game.

### Combat action recognition

Use deterministic geometry, joint angles, velocities and thresholds
initially. Do not use an LLM.

Each recognized action should have:

- Entry conditions and exit conditions.
- Minimum pose-quality requirements.
- Cooldown or debounce.
- A debug label and action score derived by our own classifier.
- A safe fallback to neutral.

Avoid classifying a punch from a single frame. Use motion over time,
such as wrist velocity and extension relative to shoulder/elbow, while
accounting for the player's body scale.

### Locomotion versus body pose

The player needs two related but separate control paths:

- **Body pose:** Retarget the tracked upper/lower limb and torso
  landmarks onto the player character.
- **Game-space locomotion:** Convert calibrated body-center shifts and
  reliable camera-relative depth changes into bounded in-arena movement.

A single camera cannot guarantee exact reconstruction of all physical
translation, foot contact or depth, especially when body parts are
occluded. The game must constrain movement to the arena, keep the feet
on the floor when appropriate, and use procedural locomotion/foot-lock
correction where necessary. The first prototype does not require the
character to travel the same distance as the player's real-world steps.

## 10. CPU opponent requirements

The CPU is a game opponent, not a generative AI assistant.

Implement a deterministic finite-state machine with states such as:

-   Idle / Observe
-   Approach
-   Maintain distance
-   Attack
-   Defend / Block
-   Dodge
-   Recover
-   Stunned / Hit reaction
-   Defeated

The CPU should:

- Face the player and maintain a configurable combat distance.
- Select from a small set of original or properly licensed attacks and
  animations.
- Use telegraphed attacks with readable wind-up and recovery.
- React to valid hits.
- Have configurable difficulty through reaction delay, attack frequency,
  damage and defence probability.
- Avoid impossible instantaneous reactions.
- Never depend on an online model or network service.

The first version can use simple rule-based behaviour and a small number
of animations.

## 11. Combat and game requirements

-   One small 3D arena with a clearly defined floor and boundaries.
-   One player character and one CPU character.
-   Health bars for both characters.
-   Basic round start, pause, reset and end states.
-   Basic hitboxes and hurtboxes for attacks.
-   Attack cooldowns and recovery windows.
-   Hit reaction and brief stun.
-   Basic damage and win/loss conditions.
-   Camera framing that keeps both characters visible.
-   Keyboard controls for movement/actions as a fallback and for
    testing.
-   No complex combo system in the first playable version.

Combat should be implemented only after motion data can reliably animate
the player rig.

## 12. Performance and latency requirements

The goal is low perceived latency. Zero latency is physically
impossible.

Measure each stage of the pipeline separately:

- Camera frame acquisition callback.
- Pose-estimation processing.
- Pose normalization and filtering.
- Packet transmission and reception.
- Game update and skeleton application.
- Render/display scheduling where measurable.

### Initial targets (engineering goals, not guarantees)

-   Aim for a stable 30 FPS or better pose update rate where the
    selected camera and Vision request allow it.
-   Aim for 60 FPS game rendering on the M4 at the simple prototype
    quality level.
-   Use below 100 ms median capture-callback-to-character-update time as
    an aspirational engineering target, not a guaranteed product claim.
-   Also report 95th-percentile capture-callback-to-character-update
    time. Clearly label this as an internal pipeline measurement, not a
    true camera-exposure-to-photon measurement.
-   Track 95th-percentile latency and dropped frames; do not report only
    best-case latency.
-   If these targets cannot be met, profile and document the bottleneck
    before changing architecture.
-   Do not claim a target has been achieved without measured evidence.

Use monotonic timestamps and sequence numbers from the same Mac clock
domain to measure delays. Separate capture callback, Vision processing,
packet send/receive and game pose-application timings. Ensure the game
does not block its main/render thread while waiting for network packets
or tracking updates. Drop stale frames rather than allowing a processing
queue to grow and create ever-increasing lag. If a true glass-to-glass
measurement is later required, design a separate external measurement
experiment; do not label internal timings as display latency.

## 13. User interface requirements

### Setup screen

-   Camera selector: iPhone / MacBook.
-   Camera preview.
-   Camera permission and connection status.
-   Framing guidance.
-   Calibration button.
-   Tracking readiness indicator.
-   Start game button disabled until camera and calibration are valid,
    with an option to start keyboard-only mode.

### In-game HUD

-   Player health.
-   CPU health.
-   Round status.
-   Pause/restart.
-   Tracking status indicator.
-   Optional debug overlay toggle.

### Debug overlay

Show:

- Camera name and capture resolution/frame rate.
- Whether the current pose mode is 3D or 2D fallback.
- Whether depth data is actually available.
- Pose-estimation processing time and pose update rate.
- Packet receive rate and packet age.
- Estimated pipeline latency, with its measurement definition.
- Per-joint confidence only when provided by the active API; otherwise
  show joint/observation validity.
- Tracking lost/degraded status and recognized action label.
- Raw and filtered skeleton visualizations where possible.

## 14. Non-functional requirements

-   Local-first; no cloud dependency for gameplay.
-   No paid API or subscription requirement.
-   Stable operation on Apple Silicon M4.
-   Clear separation of Swift and Godot modules.
-   Reproducible setup instructions.
-   Meaningful logs and actionable error messages.
-   No unnecessary dependencies.
-   No hard-coded machine-specific absolute paths.
-   Configurable thresholds rather than scattered magic numbers.
-   Type-safe and documented packet schema.
-   Basic automated tests for critical transformations and game logic.
-   Respect camera permission and privacy. Do not record or save video
    by default.
-   Do not transmit camera footage outside the machine.
-   Provide a clear camera stop/quit action.

## 15. Suggested repository structure

Use a single repository with two applications and shared protocol
documentation:

``` text
motion-fighting-game/
├── PROJECT_SPEC.md
├── README.md
├── docs/
│   ├── ARCHITECTURE.md
│   ├── POSE_COORDINATES.md
│   ├── UDP_PROTOCOL.md
│   ├── CAMERA_SETUP.md
│   ├── LATENCY_TESTING.md
│   └── DECISIONS.md
├── motion-tracker/
│   ├── MotionTracker.xcodeproj
│   ├── Sources/
│   │   ├── App/
│   │   ├── Camera/
│   │   ├── PoseEstimation/
│   │   ├── Calibration/
│   │   ├── PoseProcessing/
│   │   ├── Networking/
│   │   └── Diagnostics/
│   └── Tests/
├── game/
│   ├── project.godot
│   ├── scenes/
│   │   ├── menus/
│   │   ├── arena/
│   │   └── characters/
│   ├── scripts/
│   │   ├── networking/
│   │   ├── pose/
│   │   ├── player/
│   │   ├── cpu/
│   │   ├── combat/
│   │   └── ui/
│   ├── assets/
│   └── tests/
└── tools/
    └── protocol-test/
```

Adjust this structure if the actual Godot or Xcode project conventions
require it, but preserve the architectural separation.

## 16. Milestones and acceptance criteria

### Milestone 0 --- Technical feasibility spike

Build the smallest possible Swift test app. Do not build the game yet.

Acceptance criteria:

- Enumerate the built-in Mac camera through AVFoundation.
- Enumerate the iPhone as a Continuity Camera source if it is available;
  record the actual device type/name exposed by AVFoundation.
- Capture and preview frames from each camera separately.
- Test wired iPhone connection first where possible; optionally compare
  wireless connection if supported.
- Run `VNDetectHumanBodyPose3DRequest` on frames from both cameras.
- Confirm whether the 3D request returns the expected 17 landmarks and
  understand the output coordinate reference.
- Test whether usable depth data is attached to either video stream;
  do not assume it is present.
- Run `VNDetectHumanBodyPoseRequest` only as a comparison/fallback and
  label its output as 2D.
- Display a skeleton overlay on the camera preview.
- Test neutral standing, arms raised, squat, leg lift, slow punch and
  slow kick with the full body in frame.
- Measure camera frame rate, Vision processing time, pose update rate,
  dropped frames and internal capture-callback-to-pose-result time.
- Test both cameras in the same room and document any meaningful
  differences in framing, stability, performance or pose quality.
- Write findings, screenshots if useful, and limitations to
  `docs/FEASIBILITY_REPORT.md`.

**Stop and reassess here** if the iPhone source is not discoverable, the
3D request is unavailable, or pose quality/latency is not adequate. A 2D
fallback may support a reduced prototype, but Cursor must explain which
full-body 3D requirements would be lost and must not silently redefine
2D as 3D.

### Milestone 1 --- Stable camera and pose tracker

Acceptance criteria:

- User can switch between iPhone and MacBook camera.
- Live preview works.
- The 3D request returns its supported landmarks in a normal indoor
  setup; any 2D fallback is clearly identified.
- Joints are labelled consistently left/right and coordinate spaces are
  documented.
- Tracking loss is detected.
- Calibration can be completed and repeated.
- A debug skeleton is visible.
- Processing time and update rate are recorded.

### Milestone 2 --- Pose data protocol

Acceptance criteria:

- Swift tracker sends versioned pose packets over localhost UDP.
- Godot receives and parses packets.
- Packets include sequence number, monotonic timestamp, tracking state,
  pose mode and joint coordinates; confidence is included only if
  available from the source API.
- Stale and malformed packets are safely rejected.
- A test tool can send synthetic pose packets to Godot without a camera.

### Milestone 3 --- 3D rig response

Acceptance criteria:

- A placeholder humanoid rig appears in Godot.
- Synthetic pose packets move the rig.
- Live camera pose data moves the rig.
- Torso, arms and legs respond through the documented sparse-landmark
  retargeting map.
- The character remains grounded and does not visibly stretch, invert
  limbs or jump because of noisy input.
- Calibration and tracking-loss fallback work.
- No combat is required yet.

### Milestone 4 --- Basic playable arena

Acceptance criteria:

- Player and CPU appear in a simple arena.
- CPU has idle, approach, attack, defend and recovery states.
- Health and round state work.
- Keyboard fallback can complete a round.
- Basic collision and hit detection work.

### Milestone 5 --- Motion-controlled combat

Acceptance criteria:

- At least one punch and one kick can be detected with documented
  thresholds.
- Guard/block and crouch are implemented if reliably detectable.
- Recognized actions trigger appropriate game combat behaviour.
- False positives and missed actions are measured during repeatable
  tests.
- Player retains full-body pose response while combat actions are
  classified.

### Milestone 6 --- Performance and usability

Acceptance criteria:

- Latency measurements include median and 95th percentile, with the
  measurement start/end points stated.
- Tracking update rate and game FPS are reported.
- Camera selection, calibration, pause and restart are usable.
- The system recovers from camera disconnect and temporary tracking
  loss.
- README setup instructions work from a clean checkout.

## 17. Testing strategy

Test incrementally with repeatable scenarios:

1.  Stand still facing the camera for 30 seconds.
2.  Raise and lower each arm independently.
3.  Rotate torso left and right.
4.  Crouch and stand.
5.  Lift each knee.
6.  Perform slow punches.
7.  Perform faster punches.
8.  Perform slow kicks while keeping balance.
9.  Step laterally while remaining in frame.
10. Partially occlude one limb.
11. Move briefly out of frame and return.
12. Disconnect the iPhone camera during tracking.
13. Switch between iPhone and MacBook cameras.
14. Run the game for at least 10 minutes and monitor performance.

Record:

- Whether expected landmarks were available.
- Confidence values only where the active API provides them.
- Action-recognition success/failure and false-positive actions.
- Pose-processing time and update rate.
- Internal pipeline latency and its measurement definition.
- Dropped frames and packet loss.

## 18. Risks and mitigations

  -----------------------------------------------------------------------
  Risk                                Mitigation
  ----------------------------------- -----------------------------------
  Single-camera depth ambiguity       Use body-relative coordinates;
                                      constrain game movement; document
                                      limits

  Occluded limbs                      Confidence-aware fallback and
                                      simple camera placement guidance

  Fast movement blur                  Test camera frame rate/exposure;
                                      avoid promising accurate tracking
                                      until measured

  Vision API availability differences Verify in Milestone 0 on the actual
                                      Mac and OS

  iPhone camera connection quirks     Validate Continuity Camera through
                                      AVFoundation; keep Mac camera
                                      fallback

  Skeleton does not match game rig    Use explicit bone mapping and IK;
                                      test with synthetic poses

  Noisy pose causes jitter            Low-latency filtering and
                                      confidence thresholds

  CPU scope expands                   Start with finite-state machine and
                                      a few authored moves

  Latency too high                    Profile each stage before
                                      considering alternate capture or
                                      tracking methods
  -----------------------------------------------------------------------

## 19. Cursor / AI coding agent working rules

Cursor must follow these rules throughout development:

1.  Read this entire `PROJECT_SPEC.md` before making changes.
2.  Do not attempt to implement all milestones in one pass.
3.  Start with Milestone 0 and report feasibility findings before
    building the full application.
4.  Before coding each milestone, state the goal, files to
    create/change, assumptions and acceptance criteria.
5.  Keep Swift motion tracking and Godot gameplay as separate modules.
6.  Do not introduce cloud AI, paid APIs, accounts, analytics or
    external services.
7.  Do not add dependencies unless there is a clear need; explain the
    trade-off first.
8.  Do not fabricate Apple API capabilities. Verify framework
    availability and signatures against installed SDK documentation and
    compile a minimal test.
9.  Do not assume Vision provides perfect full-body motion capture.
    Expose confidence and missing-joint states.
10. Do not silently substitute 2D estimates for 3D data. Clearly label
    the source and coordinate semantics.
11. Do not claim real-time or low-latency performance without
    measurements.
12. Do not use placeholder implementations while claiming an acceptance
    criterion is complete.
13. Add tests for coordinate conversions, packet parsing, calibration
    math and CPU state transitions.
14. Keep code modular, readable and documented. Prefer small focused
    files and clear names.
15. Avoid premature abstractions, over-engineering and unnecessary
    design patterns.
16. Keep a `DECISIONS.md` log for material technical decisions and
    trade-offs.
17. Update the README with exact build/run instructions after each
    milestone.
18. If a requirement is impossible or unsupported, stop, explain why,
    propose the smallest viable alternative and wait for approval before
    materially changing scope.
19. Do not overwrite user work or remove existing files without
    explaining the change.
20. At the end of each milestone, report what works, how it was tested,
    known limitations and what remains.

## 20. First task for Cursor

**Do not build the complete game yet.**

Begin with Milestone 0 only.

1.  Inspect the local macOS version, Xcode/Swift toolchain and available
    Godot installation. Do not change system settings.
2.  Create a minimal Swift macOS application that enumerates available
    cameras.
3.  Verify whether the iPhone is exposed as a camera source through
    Continuity Camera and AVFoundation.
4.  Capture a live frame from the MacBook camera and, if available, from
    the iPhone camera.
5.  Compile and run a minimal `VNDetectHumanBodyPose3DRequest` test
    against the target macOS deployment and installed SDK.
6.  Display the 3D skeleton overlay and inspect the returned landmarks
    and coordinate reference. Do not invent per-joint confidence if the
    3D API does not expose it.
7.  Test `VNDetectHumanBodyPoseRequest` separately as a 2D comparison
    and label that output accurately.
8.  Measure camera frame rate, pose update rate and pose-estimation
    processing time.
9.  Write findings to `docs/FEASIBILITY_REPORT.md`.
10. Summarize whether the proposed architecture is viable, what needs
    adjustment, and the next recommended step.

Do not proceed to Milestone 1 until the feasibility report is complete
and the developer has reviewed it.

------------------------------------------------------------------------

## 21. Verified platform references

Use these official documents as the source of truth when implementing
Apple APIs. Re-check availability in the installed SDK rather than
copying sample code blindly.

- [Apple: Identifying 3D human body poses in images](https://developer.apple.com/documentation/vision/identifying-3d-human-body-poses-in-images)
  — 17 landmarks, 3D coordinate handling, depth-data behaviour and
  single-person observation behaviour.
- [Apple: VNDetectHumanBodyPose3DRequest](https://developer.apple.com/documentation/vision/vndetecthumanbodypose3drequest)
  — request API and supported joints.
- [Apple: Supporting Continuity Camera in your macOS app](https://developer.apple.com/documentation/avfoundation/supporting-continuity-camera-in-your-macos-app)
  — AVFoundation discovery and selection of an iPhone camera as an
  external capture device.
- [Godot: SkeletonModifier3D](https://docs.godotengine.org/en/stable/classes/class_skeletonmodifier3d.html)
  — skeleton modification extension point.
- [Godot: AnimationTree](https://docs.godotengine.org/en/stable/classes/class_animationtree.html)
  — animation blending and transitions.

Do not use a deprecated Godot API simply because an older tutorial uses
it. Confirm all engine classes against the stable Godot documentation
for the version actually installed.

## Definition of success for the first prototype

A successful first prototype is not judged by graphics quality.

It succeeds when a player can stand in front of either supported camera,
calibrate, and see a simple 3D humanoid character respond to the major
tracked body landmarks with measured, acceptable latency. The player can
then use the character to fight a basic CPU opponent in a playable local
match. Success does not imply studio-grade motion capture, finger/toe
tracking, guaranteed exact 1:1 physical movement, or zero latency.
