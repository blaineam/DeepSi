import XCTest
@testable import Deepsi

final class CaptureDaysTests: XCTestCase {
    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(secondsFromGMT: 0)!
        return c
    }
    private func at(_ day: Int, _ hour: Int) -> Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))! }

    func testNewestDayFirstAndOrderKeptInsideADay() {
        let items: [(String, Date?)] = [("c", at(27, 9)), ("b", at(27, 8)), ("a", at(25, 23)), ("d", at(26, 0)), ("none", nil)]
        let days = CaptureDays.group(items, calendar: calendar) { $0.1 }
        XCTAssertEqual(days.map { $0.items.map(\.0) }, [["c", "b"], ["d"], ["a"], ["none"]])
        XCTAssertEqual(days[0].day, at(27, 0))
        XCTAssertNil(days.last?.day)
        XCTAssertEqual(Set(days.map(\.id)).count, days.count)
    }

    func testNoCaptures() { XCTAssertTrue(CaptureDays.group([Date](), calendar: calendar) { $0 }.isEmpty) }

    func testFilter() {
        XCTAssertTrue(CaptureFilter.all.includes(isVideo: true) && CaptureFilter.all.includes(isVideo: false))
        XCTAssertTrue(CaptureFilter.photos.includes(isVideo: false) && !CaptureFilter.photos.includes(isVideo: true))
        XCTAssertTrue(CaptureFilter.videos.includes(isVideo: true) && !CaptureFilter.videos.includes(isVideo: false))
    }

    func testClock() {
        XCTAssertEqual(CaptureDays.clock(7), "0:07")
        XCTAssertEqual(CaptureDays.clock(75.4), "1:15")
        XCTAssertEqual(CaptureDays.clock(-3), "0:00")
        XCTAssertEqual(CaptureDays.clock(.nan), "0:00")
    }
}
