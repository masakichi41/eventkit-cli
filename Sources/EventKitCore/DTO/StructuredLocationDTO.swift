import EventKit
import Foundation

public struct StructuredLocationDTO: Codable, Equatable {
    public let title: String?
    public let latitude: Double?
    public let longitude: Double?
    public let radius: Double?
    public let proximity: String?

    public init(location: EKStructuredLocation, proximity: EKAlarmProximity? = nil) {
        self.title = location.title
        self.latitude = location.geoLocation?.coordinate.latitude
        self.longitude = location.geoLocation?.coordinate.longitude
        self.radius = location.radius > 0 ? location.radius : nil
        self.proximity = proximity.flatMap(StructuredLocationDTO.proximityString(from:))
    }

    private static func proximityString(from proximity: EKAlarmProximity) -> String? {
        switch proximity {
        case .enter: return "enter"
        case .leave: return "leave"
        case .none: return nil
        @unknown default: return nil
        }
    }
}
