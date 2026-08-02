import Foundation

/// A single file entry from the Drive v3 `files.list` response.
public struct DriveFile: Decodable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public let createdTime: Date

    public init(id: String, name: String, createdTime: Date) {
        self.id = id
        self.name = name
        self.createdTime = createdTime
    }
}
