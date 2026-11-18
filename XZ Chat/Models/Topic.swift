import Foundation

struct Topic: Decodable, Identifiable, Hashable {
    let name: String
    let max_id: Int
    var id: String { name }
}
