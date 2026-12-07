import Foundation
import SwiftUI

typealias TimelineID = TimelineRow.ID

struct TimelineRow: Identifiable {
    let message: Message
    var summarizedMessages: [Message]
    nonisolated enum ID: Hashable, Sendable {
        case message(Int)
        case summary(Int)
        case bottom
    }

    var id: ID { isSummary ? .summary(message.id) : .message(message.id) }
    var isSummary: Bool { !summarizedMessages.isEmpty }

    var topics: [String] {
        var seen: Set<String> = []
        return summarizedMessages.compactMap { message in
            let topic = message.subject ?? ""
            return seen.insert(topic).inserted ? topic : nil
        }
    }

    var participants: [Message] {
        var seen: Set<Int> = []
        return summarizedMessages.filter { seen.insert($0.sender_id).inserted }
    }
}

func timelineRows(messages: [Message], topic: String?) -> [TimelineRow] {
    var rows: [TimelineRow] = []
    for message in messages {
        if let topic, message.subject != topic {
            if let last = rows.last, last.isSummary {
                rows[rows.count - 1].summarizedMessages.append(message)
            } else {
                rows.append(TimelineRow(message: message, summarizedMessages: [message]))
            }
        } else {
            rows.append(TimelineRow(message: message, summarizedMessages: []))
        }
    }
    return rows
}

struct TimelineSnapshot: Equatable {
    var messages: [Message]
    var topic: String?
}

struct TimelineRecord: Identifiable {
    var message: Message
    var isActive = true
    var id: TimelineID { .message(message.id) }
}

/// Retains identity across filtering; incoming membership remains authoritative.
struct TimelineRecords {
    var records: [TimelineRecord] = []

    mutating func merge(_ snapshot: TimelineSnapshot) {
        var byID = Dictionary(uniqueKeysWithValues: records.map { ($0.id, $0) })
        for id in Array(byID.keys) { byID[id]?.isActive = false }
        for message in snapshot.messages {
            let id = TimelineID.message(message.id)
            if var existing = byID[id] {
                existing.message = message
                existing.isActive = true
                byID[id] = existing
            } else {
                byID[id] = TimelineRecord(message: message)
            }
        }
        records = byID.values.sorted {
            ($0.message.timestamp, $0.message.id) < ($1.message.timestamp, $1.message.id)
        }
    }

    func presentations(topic: String?) -> [TimelineID: TimelinePresentation] {
        let rows = timelineRows(
            messages: records.filter(\.isActive).map(\.message), topic: topic
        )
        var result: [TimelineID: TimelinePresentation] = [:]
        for (index, row) in rows.enumerated() {
            let previous = index > 0 ? rows[index - 1] : nil
            let next = index + 1 < rows.count ? rows[index + 1] : nil
            let joinsPrevious = previous?.isSummary == false
                && previous?.message.sender_id == row.message.sender_id
                && previous?.message.subject == row.message.subject
            let joinsNext = next?.isSummary == false
                && next?.message.sender_id == row.message.sender_id
                && next?.message.subject == row.message.subject
            result[.message(row.message.id)] = TimelinePresentation(
                row: row,
                header: topic == nil && (previous == nil || previous?.message.subject != row.message.subject)
                    ? row.message.subject : nil,
                joinsPrevious: joinsPrevious, joinsNext: joinsNext,
                topSpacing: previous?.isSummary == true ? 0 : joinsPrevious ? 2 : 12,
                navigationAnchorID: row.isSummary
                    ? (next ?? previous).map { .message($0.message.id) }
                    : .message(row.message.id)
            )
        }
        return result
    }
}

struct TimelinePresentation {
    let row: TimelineRow
    let header: String?
    let joinsPrevious: Bool
    let joinsNext: Bool
    let topSpacing: CGFloat
    var navigationAnchorID: TimelineID? = nil
}
