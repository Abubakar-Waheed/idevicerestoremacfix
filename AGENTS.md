# Agent Context

This fork exists to investigate Apple Silicon Mac restore handoff failures seen
in `libimobiledevice/idevicerestore` issue discussions such as `#746` and
`#769`.

## Problem Summary

- A restore can reach `RestoreKernelCache`, then fail with:
  `Device failed to enter restore mode.`
- Some affected machines bounce through `05ac:1281` and then back to
  `05ac:1227`.
- Reports in issue `#769` suggest there can also be an intermediate Apple
  Silicon restore stage like `05ac:1903` before `com.apple.mobile.restored`
  becomes ready.

## Fork Hypothesis

- Upstream restore-mode handoff is mostly event-driven.
- On Apple Silicon Macs, the device may appear on usbmux before the restored
  service is actually ready to answer.
- If that add event is missed or arrives too early, idevicerestore can time out
  even though the device was briefly in the right path.
- Some DFU to recovery transitions also appear slower than the historical
  10 second reconnect budget.

## Fork Changes

- `src/idevicerestore.c`
  adds polling during the restore-mode wait so the tool can discover a restore
  device that becomes ready slightly after the add event.
- `src/dfu.c`
  raises the macOS reconnect timeout to 60 seconds by default and supports
  `IDEVICERESTORE_DFU_RECONNECT_TIMEOUT_MS` for easy tuning.
- `scripts/build-prefix.sh`
  builds an isolated source stack for testing.
- `scripts/build-container.sh`
  builds a clean container image using this repo's idevicerestore source.
- `scripts/run-hostmux-restore.sh`
  runs the container with the host usbmuxd socket mounted, which is useful when
  direct in-container device discovery is flaky.

## Known Limits

- This fork is focused on the early restore handoff failure class.
- It does not yet claim to fix later restore stalls such as protected
  filesystem creation.
- If the device still falls from recovery back to DFU after the patch, the
  failure may still be personalization or a later iBEC/restore-chain problem.

## Testing Notes

- Prefer capturing USB PID transitions when debugging.
- Old failure signature:
  `RestoreKernelCache` completes, then restore wait times out and the device
  falls back to DFU.
- Desired improvement:
  the device reaches `com.apple.mobile.restored` and proceeds into later
  restore stages.
