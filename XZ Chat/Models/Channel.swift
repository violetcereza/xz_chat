import Foundation

struct Channel: Decodable, Identifiable, Hashable {
    let stream_id: Int
    let name: String
    let color: String?
    var id: Int { stream_id }
}
