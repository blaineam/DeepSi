//
//  CaptureDays.swift
//  Deepsi
//
//  How the gallery is laid out: newest day first, filtered by kind. Pure.
//

import Foundation

enum CaptureFilter: String, CaseIterable, Identifiable {
    case all, photos, videos
    var id: String { rawValue }

    func includes(isVideo: Bool) -> Bool {
        switch self {
        case .all: true
        case .photos: !isVideo
        case .videos: isVideo
        }
    }
}

struct CaptureDay<Item>: Identifiable {
    /// Start of the day; nil for captures without a date, which come last.
    let day: Date?
    let items: [Item]
    var id: TimeInterval { day?.timeIntervalSinceReferenceDate ?? -.greatestFiniteMagnitude }
}

enum CaptureDays {
    /// Groups captures by calendar day. The order inside a day is the order given (newest first).
    static func group<Item>(_ items: [Item], calendar: Calendar = .current, date: (Item) -> Date?) -> [CaptureDay<Item>] {
        var days: [Date?] = []
        var byDay: [Date?: [Item]] = [:]
        for item in items {
            let day = date(item).map { calendar.startOfDay(for: $0) }
            if byDay[day] == nil { days.append(day) }
            byDay[day, default: []].append(item)
        }
        return days
            .sorted { a, b in
                guard let a else { return false }
                guard let b else { return true }
                return a > b
            }
            .map { CaptureDay(day: $0, items: byDay[$0] ?? []) }
    }

    /// 7 -> "0:07", 75 -> "1:15".
    static func clock(_ seconds: TimeInterval) -> String {
        let whole = seconds.isFinite ? max(0, Int(seconds.rounded())) : 0
        return String(format: "%d:%02d", whole / 60, whole % 60)
    }
}
