import EventKit
import Foundation

public struct CalendarDTO: Codable, Equatable {
    public let id: String
    public let title: String
    public let color: String
    public let isWritable: Bool
    public let source: SourceDTO

    public init(calendar: EKCalendar) {
        self.id = calendar.calendarIdentifier
        self.title = calendar.title
        self.color = ColorHexFormatter.hexString(from: calendar.cgColor)
        self.isWritable = calendar.allowsContentModifications
        self.source = SourceDTO(source: calendar.source)
    }
}

enum ColorHexFormatter {
    static func hexString(from color: CGColor) -> String {
        guard let converted = color.converted(to: CGColorSpace(name: CGColorSpace.sRGB)!, intent: .defaultIntent, options: nil),
              let components = converted.components else {
            return "#000000"
        }

        let red: CGFloat
        let green: CGFloat
        let blue: CGFloat

        switch components.count {
        case 2:
            red = components[0]
            green = components[0]
            blue = components[0]
        default:
            red = components[0]
            green = components[1]
            blue = components[2]
        }

        return String(
            format: "#%02x%02x%02x",
            Int(red * 255),
            Int(green * 255),
            Int(blue * 255)
        )
    }
}
