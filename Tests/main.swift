// Stand-alone checks for the parts that don't need an iPhone. Run in CI with:
//   swiftc -o checks Shared/ScheduleMath.swift Shared/BuildExpiry.swift Tests/main.swift && ./checks
import Foundation

var calendar = Calendar(identifier: .gregorian)
calendar.timeZone = TimeZone(identifier: "Europe/London")!

/// A date in the week of Monday 14 December 2026. weekday: 1 = Sunday ... 7 = Saturday.
func at(_ weekday: Int, _ hour: Int, _ minute: Int) -> Date {
    let dayOfMonth = [1: 20, 2: 14, 3: 15, 4: 16, 5: 17, 6: 18, 7: 19][weekday]!
    let date = calendar.date(from: DateComponents(year: 2026, month: 12, day: dayOfMonth, hour: hour, minute: minute))!
    precondition(calendar.component(.weekday, from: date) == weekday, "test calendar is wrong")
    return date
}

var failures = 0
func expect(_ got: Bool, _ want: Bool, _ what: String) {
    if got != want {
        failures += 1
        print("FAIL: \(what): got \(got), want \(want)")
    }
}
func active(_ days: Set<Int>, _ start: Int, _ end: Int, _ date: Date) -> Bool {
    ScheduleMath.isActive(weekdays: days, start: start, end: end, at: date, calendar: calendar)
}

let weekdays: Set<Int> = [2, 3, 4, 5, 6]
let nine = 9 * 60, five = 17 * 60, ten = 22 * 60, seven = 7 * 60

// Daytime block on weekdays.
expect(active(weekdays, nine, five, at(2, 8, 59)), false, "Mon 08:59 before start")
expect(active(weekdays, nine, five, at(2, 9, 0)), true, "Mon 09:00 start is inclusive")
expect(active(weekdays, nine, five, at(2, 16, 59)), true, "Mon 16:59 last minute")
expect(active(weekdays, nine, five, at(2, 17, 0)), false, "Mon 17:00 end is exclusive")
expect(active(weekdays, nine, five, at(6, 12, 0)), true, "Fri midday")
expect(active(weekdays, nine, five, at(7, 12, 0)), false, "Sat midday not chosen")
expect(active(weekdays, nine, five, at(1, 12, 0)), false, "Sun midday not chosen")

// Overnight block that starts on Monday only.
expect(active([2], ten, seven, at(2, 21, 59)), false, "Mon 21:59 before overnight start")
expect(active([2], ten, seven, at(2, 22, 0)), true, "Mon 22:00 overnight start")
expect(active([2], ten, seven, at(2, 23, 59)), true, "Mon 23:59")
expect(active([2], ten, seven, at(3, 0, 0)), true, "Tue 00:00 carries over")
expect(active([2], ten, seven, at(3, 6, 59)), true, "Tue 06:59 last minute")
expect(active([2], ten, seven, at(3, 7, 0)), false, "Tue 07:00 end is exclusive")
expect(active([2], ten, seven, at(3, 22, 30)), false, "Tue 22:30: Tuesday not chosen")
expect(active([2], ten, seven, at(2, 6, 0)), false, "Mon 06:00: Sunday not chosen")

// Overnight block across the week boundary.
expect(active([7], 23 * 60, 60, at(1, 0, 30)), true, "Sat 23:00 block still on at Sun 00:30")
expect(active([1], 23 * 60, 60, at(2, 0, 30)), true, "Sun 23:00 block still on at Mon 00:30")
expect(active([1], 23 * 60, 60, at(1, 0, 30)), false, "Sun 00:30: Saturday not chosen")

// Every day overnight.
let everyDay: Set<Int> = [1, 2, 3, 4, 5, 6, 7]
for day in 1...7 {
    expect(active(everyDay, ten, seven, at(day, 23, 0)), true, "every day 23:00 (weekday \(day))")
    expect(active(everyDay, ten, seven, at(day, 3, 0)), true, "every day 03:00 (weekday \(day))")
    expect(active(everyDay, ten, seven, at(day, 12, 0)), false, "every day 12:00 (weekday \(day))")
}

// Durations.
expect(ScheduleMath.durationMinutes(start: nine, end: five) == 480, true, "09:00-17:00 is 8 hours")
expect(ScheduleMath.durationMinutes(start: ten, end: seven) == 540, true, "22:00-07:00 is 9 hours")
expect(ScheduleMath.durationMinutes(start: nine, end: nine) == 0, true, "same start and end is zero")
expect(ScheduleMath.durationMinutes(start: nine, end: nine + 14) < 15, true, "14 minutes is under the minimum")

// Reading the expiry date out of a provisioning profile: a signed binary wrapper around a property list.
func writeProfile(_ plist: String) -> URL {
    var data = Data([0x30, 0x82, 0x1f, 0x4a, 0x06, 0x09, 0x2a, 0x86, 0x48, 0x00, 0xff, 0xfe])
    data.append(Data(plist.utf8))
    data.append(Data([0xa0, 0x82, 0x0d, 0x00, 0x30, 0x82, 0x03, 0xff, 0x00]))
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mobileprovision")
    try! data.write(to: url)
    return url
}
let header = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">\n<plist version=\"1.0\">\n<dict>\n"
let goodProfile = writeProfile(header + "<key>AppIDName</key><string>Example</string>\n<key>CreationDate</key><date>2026-12-17T00:41:00Z</date>\n<key>ExpirationDate</key><date>2027-12-17T00:41:00Z</date>\n<key>TimeToLive</key><integer>365</integer>\n</dict>\n</plist>\n")
let wantExpiry = Date(timeIntervalSince1970: 1_829_004_060)
expect(BuildExpiry.expiry(of: goodProfile) == wantExpiry, true, "expiry read from a profile (got \(String(describing: BuildExpiry.expiry(of: goodProfile))))")
let noDate = writeProfile(header + "<key>AppIDName</key><string>Example</string>\n</dict>\n</plist>\n")
expect(BuildExpiry.expiry(of: noDate) == nil, true, "profile without an expiry gives nothing")
let garbage = writeProfile("not a property list at all")
expect(BuildExpiry.expiry(of: garbage) == nil, true, "unreadable profile gives nothing")
expect(BuildExpiry.expiry(of: URL(fileURLWithPath: "/nonexistent/embedded.mobileprovision")) == nil, true, "missing profile gives nothing")
expect(BuildExpiry.retireMargin == 3 * 24 * 60 * 60, true, "retire margin matches the install script's MARGIN")

if failures > 0 {
    print("\(failures) check(s) failed")
    exit(1)
}
print("All checks passed")
