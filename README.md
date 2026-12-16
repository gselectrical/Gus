# Hardlock

An iPhone app that blocks the apps you choose on a schedule, with no unblock button.

- Pick apps, categories and websites, the days, and a start/end time.
- While a block is running: no way to stop it, delete the schedule, delete apps (including Hardlock), or change the clock.
- Optional **hard lock**: the schedule can't be deleted until a date you pick, even between blocks.
- Enforced by an iOS background extension, so it works without the app being open.

## Install on your iPhone

You need a Mac with Xcode 15+, and a paid Apple Developer account (the Screen Time
"Family Controls" capability is not offered to free accounts). It must run on a real
iPhone (iOS 16+); Screen Time blocking does not work in the simulator.

1. `brew install xcodegen`
2. In this folder: `xcodegen` (creates `Hardlock.xcodeproj`), then open it.
3. Select the **Hardlock** target → Signing & Capabilities → choose your Team. Do the same for **HardlockMonitor**.
4. Plug in your iPhone, select it as the run destination, press Run.
5. In the app, tap **Allow Screen Time access**, then **+** to add a schedule.

If signing complains the bundle ID is taken, replace `com.gselectrical.hardlock`
everywhere in `project.yml` and `Shared/Models.swift`, then run `xcodegen` again.

## The one way out Apple leaves open

Apple does not let any app lock you out completely. Settings → Screen Time →
"Apps with Screen Time Access" → turn Hardlock off removes every block. To close that:

- Settings → Screen Time → **Lock Screen Time Settings**, and have someone you trust set
  the passcode and not tell you. Check afterwards that turning Hardlock off asks for that passcode.

## Limits

- Blocks must be at least 15 minutes.
- iOS allows about 20 schedule slots. An every-day schedule uses 1; otherwise 1 per selected day.
- Schedules can't be edited, only created and deleted (when not blocking or locked).
