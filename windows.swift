// Prints Desk Cat's own windows: layer, place and size.
import CoreGraphics
import Foundation
for one in CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? [] where (one[kCGWindowOwnerName as String] as? String ?? "").hasPrefix("Desk") {
    print("  layer", one[kCGWindowLayer as String] ?? "", one[kCGWindowBounds as String] ?? "")
}
