# Stopping MotionTracker (Terminal / VS Code)

## Do

- **Cmd+Q** in the MotionTracker window, or
- VS Code **Terminal: Terminate Task** (trash icon on the task) — sends **SIGTERM**, which stops the camera and quits cleanly.

## Avoid

- **Ctrl+Z** in the integrated terminal — this sends **SIGTSTP** (suspend), not exit. macOS can leave `AVCaptureSession` stuck and the next run may hang until you `kill` the suspended job (`fg` then trash icon, or `kill %1`).

MotionTracker handles SIGINT/SIGTERM/SIGTSTP by stopping capture on the session queue and exiting. Ctrl+Z still prints a warning and exits after cleanup (it will not leave the process suspended with the camera open).

## VS Code

See [.vscode/tasks.json](../.vscode/tasks.json) — use the **MotionTracker (release)** task and stop it with the task terminate control, not Ctrl+Z in that shell.