import Foundation

struct Message: Decodable, Identifiable, Equatable {
    let id: Int
    let sender_full_name: String
    let sender_id: Int
    let content: String
    let timestamp: Int
    let subject: String?   // topic name
    let avatar_url: String?
}
