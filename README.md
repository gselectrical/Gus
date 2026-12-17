# Hardlock

An iPhone app that blocks the apps you choose on a schedule, with no unblock button.

- Pick apps, categories and websites, the days, and a start and end time. Overnight blocks work.
- While a block is running there is no way in the app to stop it or delete its schedule, and no app on the phone (including Hardlock) can be deleted.
- The phone's date and time stay on automatic for as long as any schedule exists, so a block can't be dodged by moving the clock.
- Optional **hard lock**: the schedule can't be deleted until a date you pick, even between blocks.
- iOS starts and ends the blocks in the background, so the app doesn't need to be open.

## What you need

- **A Mac with Xcode.** iPhone apps can only be built on a Mac; a Linux or Windows server can't do it. The current Xcode in the Mac App Store (Xcode 27) needs macOS Tahoe 26.6 or later. On an older Mac, download an earlier Xcode (15 or later) from developer.apple.com that still supports your phone's iOS version.
- **A paid Apple Developer Program membership** (99 USD a year, about £79 in the UK). Apple does not offer the Screen Time capability this app depends on ("Family Controls") to free accounts. On a free account the build stops with *"Personal development teams do not support the Family Controls (Development) capability"*.
- **An iPhone on iOS 17 or later** and its cable. The phone needs a passcode, to be signed in to iCloud, and to be online when you allow Screen Time access.

## Install on your iPhone

1. Install Xcode and open it once. When it offers to install platforms, keep **iOS** ticked and let it finish. Then add your Apple Account under Xcode → Settings → Accounts.
2. Plug the iPhone into the Mac, unlock it and tap **Trust**. In Xcode open Window → Devices and Simulators (in Xcode 27: Xcode → Open Developer Tool → Device Hub), select the phone, and click **Pair** if it is shown.
3. On the iPhone turn on Settings → Privacy & Security → **Developer Mode**, restart when asked, then confirm with your passcode. The switch only appears once the phone has been paired in step 2.
4. In Terminal, in this folder, run the script with your Team ID (10 letters and numbers, shown at developer.apple.com/account under Membership details):

   ```
   ./scripts/install-on-iphone.sh ABCDE12345
   ```

   It generates the Xcode project, builds and signs the app, installs it on the phone, and prints the dates this copy stops blocking and stops opening. It needs [Homebrew](https://brew.sh) to fetch XcodeGen the first time. Later runs don't need the Team ID.
5. Open Hardlock on the phone, tap **Allow Screen Time access**, then **+** to add a schedule.

The script's signing and install steps have not yet been run against a real phone, because that needs your Apple account. If it stops, the same thing can be done by hand: run `xcodegen`, open `Hardlock.xcodeproj`, pick your team under Signing & Capabilities for **both** targets (Hardlock and HardlockMonitor), choose your iPhone at the top, and press Run.

**Start with a 15-minute block and no hard lock**, and check the apps really are blocked and then come back, before you set anything longer.

## Read this before you rely on it

**There are two ways out that the app cannot close.**

1. *Switching off its Screen Time access.* Any app using Screen Time this way can be switched off in Settings (Screen Time → Apps With Screen Time Access, and also under Settings → Apps → Hardlock). That removes every block. To close it, set a Screen Time passcode (Lock Screen Time Settings) and have someone you trust choose it and keep it from you:
   - From iOS 26.4 the Screen Time list asks for that passcode before access can be switched off. Earlier versions do not.
   - The second switch under Settings → Apps was reported to skip the passcode up to iOS 26.6. It is reported fixed in iOS 27, but Apple has not confirmed that. Check both switches on your phone.
   - One tester reports the passcode only protects these switches when Content & Privacy Restrictions is also on.
   - A forgotten Screen Time passcode can be reset with the Apple Account if recovery was set up, so whoever sets it should not use your account for recovery.
2. *Switching off Developer Mode.* A copy installed from Xcode only runs while Developer Mode is on. With it off, Hardlock can't start new blocks, and a block that is already running stays on (with app deletion still barred) until Developer Mode is turned back on and Hardlock is opened. Check on your phone whether your Screen Time passcode protects that switch. The only real fix is a TestFlight or App Store copy, which needs Apple's approval (see the end of this section).

**If Screen Time access is ever switched off and on again, the old schedules stop working.** iOS cancels the app choices they were made with, so they must be deleted and added again. Hardlock can only tell this has happened when it asks for access back and you answer **Don't Allow**; it then marks every earlier schedule as not working and lets you delete them, hard-locked ones included. If access was switched back on in Settings while Hardlock was not on screen, or you answered Continue when it asked, nothing is marked: the schedules look normal but block nothing, and a hard-locked one can't be deleted and keeps its phone-wide ban on deleting apps until its lock date. To clear that, switch access off once more, open Hardlock, answer Don't Allow, then turn it back on with the button and add the schedules again. Run a short test block afterwards.

**Hard lock is phone-wide.** Until the lock date you cannot delete *any* app on the phone. After the date the restriction lifts by itself, normally within half a day of ordinary phone use, or straight away when you open Hardlock.

**This copy lasts about a year.** A copy installed from Xcode stops opening roughly a year after the first install, and from then nothing could lift a block that was still on. So three days before that, Hardlock stops blocking and lets go of everything, and it won't hard-lock past that point. Both dates are shown at the bottom of the schedule list and printed by the install script.

- The letting go happens the first time the phone is used, or Hardlock is opened, on or after the stop-blocking date. Open Hardlock that day to be sure.
- Installing again before the copy has stopped opening changes nothing, because Xcode reuses the same expiry date. Run the install script after the date it gives, with the paid membership still active, to get another year. That leaves a few days each year with no blocking.
- If the date was missed and restrictions are still on after the copy has stopped opening, install again from the Mac and open Hardlock, or switch off Hardlock's Screen Time access in Settings.

**It can get stuck.** Other developers have reported iOS occasionally leaving these restrictions in place after an app is removed, with resetting the phone as the fix. Hardlock has no escape hatch by design, so a bug here or in iOS could leave apps blocked. That is the reason to start small.

**Not yet checked on a real phone.** The code compiles and archives on Xcode 16, 26 and 27 and its schedule arithmetic is tested, but nobody has run it on a device. In particular these need a real test: whether iOS honours the automatic date and time setting for this kind of app, how every-day overnight schedules behave, and whether long-standing schedules keep blocking (newer iOS versions can expire the app choices a schedule holds).

**This build is for your own phone.** Putting it on TestFlight or the App Store needs a separate approval from Apple for the Screen Time capability.

## Limits

- A block must last at least 15 minutes.
- iOS allows 18 schedule slots. An every-day schedule uses 1; any other uses 1 per chosen day.
- At most 50 individually chosen apps and 50 websites across all schedules together. Whole categories don't count towards that.
- Schedules can't be edited, only created and deleted (when not blocking or locked).

## For developers

| Path | What it is |
| --- | --- |
| `project.yml` | XcodeGen spec. The `.xcodeproj`, Info.plists and entitlements are generated from it and not committed. |
| `App/` | SwiftUI app: onboarding, schedule list, new-schedule form, registration with DeviceActivity. |
| `Monitor/` | DeviceActivityMonitor extension that iOS wakes at each start and end, and through two heartbeat activities whenever the phone is used in a new half of the day. |
| `Shared/` | Schedule model, App Group storage, build-expiry check, and `Shielding.reconcile`, which works out from the saved schedules and the clock what should be blocked and applies it. Both targets call it, so a late or repeated callback can't lift a block or leave one stuck. |
| `Tests/main.swift` | Stand-alone checks of the schedule arithmetic and of reading the copy's expiry date, run in CI. |
| `Signing.xcconfig` | Includes `Local.xcconfig` (not committed), which holds `DEVELOPMENT_TEAM`. |
| `.github/workflows/build.yml` | Tests, builds and archives unsigned on GitHub's hosted Macs. |

If the bundle ID is taken, replace `com.gselectrical.hardlock` everywhere in `project.yml` and `Shared/Models.swift`.
