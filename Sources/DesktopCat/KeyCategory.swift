import AppKit

/// What kind of key was pressed. This is the only thing the app ever learns
/// about your typing: the physical key's category, never the character.
enum KeyCategory: Equatable {
    case enter
    case delete
    case space
    case escape
    case tab
    case arrow(dx: CGFloat, dy: CGFloat)
    case regular(leftSide: Bool)

    // Virtual key codes (physical key positions, layout independent).
    private static let leftHandKeys: Set<UInt16> = [
        0, 1, 2, 3, 5,          // A S D F G
        6, 7, 8, 9, 11,         // Z X C V B
        12, 13, 14, 15, 17,     // Q W E R T
        18, 19, 20, 21, 23,     // 1 2 3 4 5
        50, 10,                 // ` and ISO §
        56, 59, 58, 55, 57, 63  // left modifiers, caps lock, fn
    ]

    static func from(keyCode: UInt16) -> KeyCategory {
        switch keyCode {
        case 36, 76: return .enter                // Return, keypad Enter
        case 51, 117: return .delete              // Delete, forward delete
        case 49: return .space
        case 53: return .escape
        case 48: return .tab
        case 123: return .arrow(dx: -1, dy: 0)
        case 124: return .arrow(dx: 1, dy: 0)
        case 125: return .arrow(dx: 0, dy: 1)
        case 126: return .arrow(dx: 0, dy: -1)
        default: return .regular(leftSide: leftHandKeys.contains(keyCode))
        }
    }
}
