import Foundation

public struct EventCreateInput: Decodable {
    public let title: String
    public let calendarId: String?
    public let calendarTitle: String?
    public let start: String
    public let end: String
    public let location: String?
    public let structuredLocation: StructuredLocationInput?
    public let notes: String?
    public let url: String?
    public let alarms: [AlarmInput]?
}

public struct EventUpdatePatch: Decodable {
    public let title: Patchable<String>?
    public let start: Patchable<String>?
    public let end: Patchable<String>?
    public let location: Patchable<String>?
    public let structuredLocation: Patchable<StructuredLocationInput>?
    public let notes: Patchable<String>?
    public let url: Patchable<String>?
    public let calendarId: Patchable<String>?
    public let calendarTitle: Patchable<String>?
    public let alarms: Patchable<[AlarmInput]>?

    private enum CodingKeys: String, CodingKey {
        case title
        case start
        case end
        case location
        case structuredLocation
        case notes
        case url
        case calendarId
        case calendarTitle
        case alarms
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.title = try container.decodePatchableIfPresent(String.self, forKey: .title)
        self.start = try container.decodePatchableIfPresent(String.self, forKey: .start)
        self.end = try container.decodePatchableIfPresent(String.self, forKey: .end)
        self.location = try container.decodePatchableIfPresent(String.self, forKey: .location)
        self.structuredLocation = try container.decodePatchableIfPresent(StructuredLocationInput.self, forKey: .structuredLocation)
        self.notes = try container.decodePatchableIfPresent(String.self, forKey: .notes)
        self.url = try container.decodePatchableIfPresent(String.self, forKey: .url)
        self.calendarId = try container.decodePatchableIfPresent(String.self, forKey: .calendarId)
        self.calendarTitle = try container.decodePatchableIfPresent(String.self, forKey: .calendarTitle)
        self.alarms = try container.decodePatchableIfPresent([AlarmInput].self, forKey: .alarms)
    }
}
