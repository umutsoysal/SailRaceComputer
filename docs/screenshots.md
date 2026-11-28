# Retaking the screenshots

The images in [`screenshots/`](../screenshots) are captured from a real build
running on an iOS Simulator, driven by the simulated boat so no GPS fix, boat,
or Lake Michigan is required.

The harness is [`lib/dev/screenshot_main.dart`](../lib/dev/screenshot_main.dart).
It mounts the production `AppShell` with a `SimulatedPositionSource`, on the
Chicago beer-can course, with the boat approaching the start line from the south
at 6.2 knots. Nothing in `lib/dev/` ships in the release app.

## iOS Simulator

Boot [Race Mate's dedicated simulator](../README.md#dedicated-ios-simulator)
and set `RACE_MATE_SIMULATOR_ID` to its UDID in the current shell. Use this
UDID for every command so other simulators can stay booted.

Give the screenshots a clean status bar:

```bash
xcrun simctl status_bar "$RACE_MATE_SIMULATOR_ID" override \
  --time "9:41" --batteryState charged --batteryLevel 100 \
  --cellularMode active --cellularBars 4 --wifiMode active --wifiBars 3
```

Run the harness:

```bash
make screenshots SIMULATOR="$RACE_MATE_SIMULATOR_ID"
```

`make screenshots` defaults to the device named `Race Mate iPhone 17 Pro`.

Drive the app to the screen you want, then write the PNG:

```bash
xcrun simctl io "$RACE_MATE_SIMULATOR_ID" screenshot --type=png screenshots/race.png
```

The **Race** shot is taken a couple of minutes after tapping *Start race*, so
the clock is running, VMG is positive, and auto-advance has stepped to the
second mark.

Downscale the images to a maximum dimension of 1398 pixels to keep the
repository small:

```bash
sips -Z 1398 screenshots/*.png
```

## Web (quick look, no simulator)

```bash
./tool/flutterw.sh run -t lib/dev/screenshot_main.dart -d chrome
```

On web the starting tab comes from a query parameter — `?tab=0` courses,
`1` map, `2` race, `3` recordings, `4` settings — which makes each screen
reachable from a stable URL.
