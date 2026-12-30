import Foundation

/// A notification from another app. It is only shown, never stored.
public struct Notice: Equatable, Identifiable, Sendable {
    public let id: UUID
    public var app: String
    public var title: String
    public var body: String

    public init(id: UUID = UUID(), app: String, title: String, body: String) {
        self.id = id
        self.app = app
        self.title = title
        self.body = body
    }
}
