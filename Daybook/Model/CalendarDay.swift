import Foundation

/// A calendar day with no time and no time zone: the `YYYY-MM-DD` of the data format.
///
/// All arithmetic here is integer maths on the Gregorian calendar. Daylight saving, the device's
/// time zone and the device's calendar (Buddhist, Japanese…) cannot affect it, which is the point.
struct CalendarDay: Hashable, Comparable, Sendable {
    let year: Int
    let month: Int
    let day: Int

    init?(year: Int, month: Int, day: Int) {
        guard (0...9999).contains(year), (1...12).contains(month) else { return nil }
        guard (1...CalendarDay.daysIn(month: month, year: year)).contains(day) else { return nil }
        self.year = year
        self.month = month
        self.day = day
    }

    /// Accepts exactly `YYYY-MM-DD` and rejects impossible dates such as `2026-02-30`.
    init?(string: String) {
        let bytes = Array(string.utf8)
        guard bytes.count == 10, bytes[4] == UInt8(ascii: "-"), bytes[7] == UInt8(ascii: "-"),
              let year = Self.number(bytes[0..<4]),
              let month = Self.number(bytes[5..<7]),
              let day = Self.number(bytes[8..<10])
        else { return nil }
        self.init(year: year, month: month, day: day)
    }

    /// Days since 1970-01-01 → day. Howard Hinnant's `civil_from_days`.
    init(dayNumber: Int) {
        let z = dayNumber + 719_468
        let era = (z >= 0 ? z : z - 146_096) / 146_097
        let doe = z - era * 146_097
        let yoe = (doe - doe / 1_460 + doe / 36_524 - doe / 146_096) / 365
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
        let mp = (5 * doy + 2) / 153
        day = doy - (153 * mp + 2) / 5 + 1
        month = mp < 10 ? mp + 3 : mp - 9
        year = yoe + era * 400 + (month <= 2 ? 1 : 0)
    }

    /// `YYYY-MM-DD`.
    var string: String {
        "\(Self.padded(year, to: 4))-\(Self.padded(month, to: 2))-\(Self.padded(day, to: 2))"
    }

    /// Day → days since 1970-01-01. Howard Hinnant's `days_from_civil`.
    var dayNumber: Int {
        let y = month <= 2 ? year - 1 : year
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = y - era * 400
        let mp = (month + 9) % 12
        let doy = (153 * mp + 2) / 5 + day - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146_097 + doe - 719_468
    }

    func adding(days: Int) -> CalendarDay {
        CalendarDay(dayNumber: dayNumber + days)
    }

    /// 1 is Sunday and 7 is Saturday, the same numbering `Calendar.firstWeekday` uses.
    var weekday: Int {
        let shifted = (dayNumber + 4) % 7 // 1970-01-01 was a Thursday.
        return (shifted < 0 ? shifted + 7 : shifted) + 1
    }

    var yearMonth: YearMonth { YearMonth(year: year, month: month) }

    static func < (lhs: CalendarDay, rhs: CalendarDay) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }

    /// The local calendar day containing an instant, always in Gregorian terms.
    static func containing(_ instant: Date, timeZone: TimeZone = .autoupdatingCurrent) -> CalendarDay {
        let parts = gregorian(timeZone).dateComponents([.year, .month, .day], from: instant)
        return CalendarDay(year: parts.year ?? 1970, month: parts.month ?? 1, day: parts.day ?? 1)
            ?? CalendarDay(dayNumber: 0)
    }

    /// Minutes after local midnight for an instant, always in Gregorian terms.
    static func minuteOfDay(_ instant: Date, timeZone: TimeZone = .autoupdatingCurrent) -> Int {
        let parts = gregorian(timeZone).dateComponents([.hour, .minute], from: instant)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }

    static func isLeap(year: Int) -> Bool {
        (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
    }

    static func daysIn(month: Int, year: Int) -> Int {
        switch month {
        case 2: isLeap(year: year) ? 29 : 28
        case 4, 6, 9, 11: 30
        default: 31
        }
    }

    static func gregorian(_ timeZone: TimeZone = .autoupdatingCurrent) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    /// The calendar a date picker shows: Gregorian like every data date, in the given time zone, but with the user's
    /// own week, so its month view starts on the same weekday as the app's grid. A bare Gregorian calendar has no
    /// locale and always starts on Sunday.
    static func pickerCalendar(_ timeZone: TimeZone, week user: Calendar) -> Calendar {
        var calendar = gregorian(timeZone)
        calendar.locale = user.locale
        calendar.firstWeekday = user.firstWeekday
        calendar.minimumDaysInFirstWeek = user.minimumDaysInFirstWeek
        return calendar
    }

    /// The days the app shows and its editors offer: every month the pager reaches. The file format takes any year
    /// from 0000 to 9999, so an imported date can lie outside this, and an editor then widens to take it in.
    static let editableRange = CalendarDay(year: 1900, month: 1, day: 1)!...CalendarDay(year: 2199, month: 12, day: 31)!

    fileprivate static func number(_ bytes: ArraySlice<UInt8>) -> Int? {
        var value = 0
        for byte in bytes {
            guard byte >= 0x30, byte <= 0x39 else { return nil }
            value = value * 10 + Int(byte - 0x30)
        }
        return value
    }

    fileprivate static func padded(_ value: Int, to width: Int) -> String {
        let digits = String(value)
        return String(repeating: "0", count: max(0, width - digits.count)) + digits
    }
}

extension CalendarDay: Codable {
    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let text = try container.decode(String.self)
        guard let day = CalendarDay(string: text) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not a valid day: \(text)")
        }
        self = day
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(string)
    }
}

/// One month of the Gregorian calendar. `index` makes months easy to page through.
struct YearMonth: Hashable, Comparable, Sendable {
    let year: Int
    let month: Int

    init(year: Int, month: Int) {
        self.year = year
        self.month = month
    }

    init(index: Int) {
        self.year = index / 12
        self.month = index % 12 + 1
    }

    var index: Int { year * 12 + month - 1 }

    var firstDay: CalendarDay { CalendarDay(year: year, month: month, day: 1) ?? CalendarDay(dayNumber: 0) }
    var dayCount: Int { CalendarDay.daysIn(month: month, year: year) }
    var name: String { Wording.monthNames[month - 1] }

    func contains(_ day: CalendarDay) -> Bool { day.year == year && day.month == month }
    func adding(months: Int) -> YearMonth { YearMonth(index: index + months) }

    static func < (lhs: YearMonth, rhs: YearMonth) -> Bool { lhs.index < rhs.index }
}

/// Converts between wall-clock values and the `Date` a `DatePicker` works with.
///
/// Event times have no time zone. To edit one with a `DatePicker`, the picker runs in UTC, where every
/// day has 24 hours, so 2:30 AM still exists on the night the clocks go forward. These `Date`s only ever
/// live inside the event editor. Nothing else may treat them as instants.
enum WallClock {
    /// The event editor's pickers: UTC, with the user's week. See `CalendarDay.pickerCalendar`.
    static func pickerCalendar(week user: Calendar) -> Calendar {
        CalendarDay.pickerCalendar(.gmt, week: user)
    }

    static func date(day: CalendarDay, minutes: Int) -> Date {
        Date(timeIntervalSince1970: Double(day.dayNumber) * 86_400 + Double(minutes) * 60)
    }

    static func parts(of date: Date) -> (day: CalendarDay, minutes: Int) {
        let totalMinutes = Int((date.timeIntervalSince1970 / 60).rounded(.down))
        let dayNumber = Int((Double(totalMinutes) / 1_440).rounded(.down))
        return (CalendarDay(dayNumber: dayNumber), totalMinutes - dayNumber * 1_440)
    }
}

/// The wire format of `assignedAt` and `completedAt`: ISO 8601 with or without fractional seconds.
///
/// Hand-written because Swift's stock `.iso8601` strategy rejects JavaScript's `.000Z`, and because this
/// way nothing here depends on a locale, a device calendar or a formatter's mood.
enum Timestamp {
    /// The instants the format can carry, the same ones the website accepts: 0001-01-01T00:00:00.000Z to
    /// 9998-12-31T23:59:59.999Z. The first and last years are left out on purpose. An offset can carry a time past
    /// the edge, and what got written back (`00-1-12-31…`, `10000-01-01…`) would never read again, so the next
    /// launch would set the whole store aside as damaged.
    static let earliest = Date(timeIntervalSince1970: Double(firstMillisecond) / 1_000)
    static let latest = Date(timeIntervalSince1970: Double(lastMillisecond) / 1_000)

    private static let firstMillisecond = CalendarDay(year: 1, month: 1, day: 1)!.dayNumber * 86_400_000
    private static let lastMillisecond = CalendarDay(year: 9_999, month: 1, day: 1)!.dayNumber * 86_400_000 - 1

    static func parse(_ text: String) -> Date? {
        let bytes = Array(text.utf8)
        guard bytes.count >= 20, bytes[10] == UInt8(ascii: "T"), bytes[13] == UInt8(ascii: ":"), bytes[16] == UInt8(ascii: ":"),
              let day = CalendarDay(string: String(decoding: bytes[0..<10], as: UTF8.self)),
              let hour = CalendarDay.number(bytes[11..<13]), let minute = CalendarDay.number(bytes[14..<16]),
              let second = CalendarDay.number(bytes[17..<19]),
              hour <= 23, minute <= 59, second <= 59
        else { return nil }

        var index = 19
        var milliseconds = 0
        if bytes[index] == UInt8(ascii: ".") {
            index += 1
            let start = index
            while index < bytes.count, bytes[index] >= 0x30, bytes[index] <= 0x39 { index += 1 }
            guard index > start else { return nil }
            let digits = bytes[start..<min(start + 3, index)]
            guard let leading = CalendarDay.number(digits) else { return nil }
            milliseconds = leading * [100, 10, 1][digits.count - 1]
        }

        guard index < bytes.count else { return nil }
        var offsetMinutes = 0
        switch bytes[index] {
        case UInt8(ascii: "Z"):
            index += 1
        case UInt8(ascii: "+"), UInt8(ascii: "-"):
            guard bytes.count == index + 6, bytes[index + 3] == UInt8(ascii: ":"),
                  let offsetHour = CalendarDay.number(bytes[(index + 1)..<(index + 3)]),
                  let offsetMinute = CalendarDay.number(bytes[(index + 4)..<(index + 6)]),
                  offsetHour <= 23, offsetMinute <= 59
            else { return nil }
            offsetMinutes = (offsetHour * 60 + offsetMinute) * (bytes[index] == UInt8(ascii: "-") ? -1 : 1)
            index += 6
        default:
            return nil
        }
        guard index == bytes.count else { return nil }

        let total = (day.dayNumber * 86_400 + hour * 3_600 + minute * 60 + second - offsetMinutes * 60) * 1_000 + milliseconds
        guard (firstMillisecond...lastMillisecond).contains(total) else { return nil }
        return Date(timeIntervalSince1970: Double(total) / 1_000)
    }

    /// Always UTC, always with three fractional digits: `2026-11-01T18:30:00.000Z`.
    static func format(_ date: Date) -> String {
        let total = wholeMilliseconds(date)
        let msPerDay = 86_400_000
        let dayNumber = Int((Double(total) / Double(msPerDay)).rounded(.down))
        let remainder = total - dayNumber * msPerDay
        let day = CalendarDay(dayNumber: dayNumber)
        let hour = remainder / 3_600_000
        let minute = remainder / 60_000 % 60
        let second = remainder / 1_000 % 60
        let ms = remainder % 1_000
        return "\(day.string)T\(CalendarDay.padded(hour, to: 2)):\(CalendarDay.padded(minute, to: 2)):\(CalendarDay.padded(second, to: 2)).\(CalendarDay.padded(ms, to: 3))Z"
    }

    /// An instant at the file format's precision, so it survives a save and load unchanged.
    static func rounded(_ date: Date) -> Date {
        Date(timeIntervalSince1970: Double(wholeMilliseconds(date)) / 1_000)
    }

    private static func wholeMilliseconds(_ date: Date) -> Int {
        Int((date.timeIntervalSince1970 * 1_000).rounded())
    }
}
