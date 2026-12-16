# Hardlock

An iPhone app that blocks the apps you choose on a schedule, with no unblock button.

- Pick apps, categories and websites, the days, and a start and end time. Overnight blocks work.
- While a block is running there is no way in the app to stop it or delete its schedule, and no app on the phone (including Hardlock) can be deleted.
- The phone's date and time stay on automatic for as long as any schedule exists, so a block can't be dodged by moving the clock.
- Optional **hard lock**: the schedule can't be deleted until a date you pick, even between blocks.
- iOS starts and ends the blocks in the background, so the app doesn't need to be open.

## What you need

- **A Mac with Xcode** (free from the Mac App Store). iPhone apps can only be built on a Mac; a Linux or Windows server can't do it.
- **A paid Apple Developer Program membership** (99 USD a year, about £79 in the UK). Apple does not offer the Screen Time capability this app depends on ("Family Controls") to free accounts. On a free account the build stops with *"Personal development teams do not support the Family Controls (Development) capability"*.
- **An iPhone on iOS 16 or later** and its cable. The phone needs a passcode, to be signed in to iCloud, and to be online the first time you allow Screen Time access.

## Install on your iPhone

1. Install Xcode, open it once, and add your Apple Account under Xcode → Settings → Accounts.
2. Plug the iPhone into the Mac, unlock it and tap **Trust**.
3. On the iPhone turn on Settings → Privacy & Security → **Developer Mode** and restart when asked. (If the switch isn't there yet, it appears after the first install attempt.)
4. In Terminal, in this folder, run the script with your Team ID (10 letters and numbers, shown at developer.apple.com/account under Membership details):

   ```
   ./scripts/install-on-iphone.sh ABCDE12345
   ```

   It installs XcodeGen if needed, generates the Xcode project, builds and signs the app, and installs it on the phone. Later runs don't need the Team ID.
5. Open Hardlock on the phone, tap **Allow Screen Time access**, then **+** to add a schedule.

The script's signing and install steps have not yet been run against a real phone, because that needs your Apple account. If it stops, the same thing can be done by hand: run `xcodegen`, open `Hardlock.xcodeproj`, pick your team under Signing & Capabilities for **both** targets (Hardlock and HardlockMonitor), choose your iPhone at the top, and press Run.

**Start with a 15-minute block and no hard lock**, and check the apps really are blocked and then come back, before you set anything longer.

## Read this before you rely on it

**Apple leaves one way out.** Any app using Screen Time this way can be switched off in Settings (Screen Time → Apps With Screen Time Access, and also under Settings → Apps → Hardlock). That removes every block. To close it, set a Screen Time passcode (Lock Screen Time Settings) and have someone you trust choose it and keep it from you:

- From iOS 26.4 the Screen Time list asks for that passcode before access can be switched off. Earlier versions do not.
- The second switch under Settings → Apps was reported to skip the passcode up to iOS 26.6. It is reported fixed in iOS 27, but Apple has not confirmed that. Check both switches on your phone.
- One tester reports the passcode only protects these switches when Content & Privacy Restrictions is also on.
- A forgotten Screen Time passcode can be reset with the Apple Account if recovery was set up, so whoever sets it should not use your account for recovery.

**Hard lock is phone-wide.** Until the lock date you cannot delete *any* app on the phone. After the date the restriction lifts by itself within about half a day, or straight away when you open Hardlock.

**Reinstall once a year.** A build installed this way stops opening after about a year, and needs the paid membership to still be active to reinstall. What happens to a block that is running at that moment is not documented, so reinstall before the year is up and don't hard-lock past it.

**It can get stuck.** Other developers have reported iOS occasionally leaving these restrictions in place after an app is removed, with resetting the phone as the fix. Hardlock has no escape hatch by design, so a bug here or in iOS could leave apps blocked. That is the reason to start small.

**Not yet checked on a real phone.** The code compiles and archives on Xcode 16, 26 and 27, but nobody has run it on a device. In particular: whether iOS honours the automatic date and time setting for this kind of app, and how every-day overnight schedules behave, need a real test.

**This build is for your own phone.** Putting it on TestFlight or the App Store needs a separate approval from Apple for the Screen Time capability.

## Limits

- A block must last at least 15 minutes.
- iOS allows 19 schedule slots. An every-day schedule uses 1; otherwise 1 per chosen day.
- At most 50 individually chosen apps and 50 websites per schedule. Whole categories don't count towards that.
- Schedules can't be edited, only created and deleted (when not blocking or locked).
- If Screen Time access is switched off and on again, existing schedules stop working and must be deleted and re-added. The app marks them.

## For developers

| Path | What it is |
| --- | --- |
| `project.yml` | XcodeGen spec. The `.xcodeproj`, Info.plists and entitlements are generated from it and not committed. |
| `App/` | SwiftUI app: onboarding, schedule list, new-schedule form, registration with DeviceActivity. |
| `Monitor/` | DeviceActivityMonitor extension that iOS wakes at each start and end. |
| `Shared/` | Schedule model, App Group storage, and `Shielding.reconcile`, which works out from the saved schedules and the clock what should be blocked and applies it. Both targets call it, so a late or repeated callback can't lift a block. |
| `Signing.xcconfig` | Includes `Local.xcconfig` (not committed), which holds `DEVELOPMENT_TEAM`. |
| `.github/workflows/build.yml` | Builds and archives unsigned on GitHub's hosted Macs. |

If the bundle ID is taken, replace `com.gselectrical.hardlock` everywhere in `project.yml` and `Shared/Models.swift`.
