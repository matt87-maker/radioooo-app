import UIKit

/// Draws a simple square tile for a station, used in CarPlay, the lock screen and the app.
/// The lock screen and Now Playing round the corners themselves, so they get a full square.
enum StationArtwork {
    private static var cache: [String: UIImage] = [:]

    static func image(for station: Station, size: CGFloat = 512, rounded: Bool = true) -> UIImage {
        let key = "\(station.id)-\(size)-\(rounded)"
        if let cached = cache[key] { return cached }

        let rect = CGRect(x: 0, y: 0, width: size, height: size)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: rect.size, format: format).image { context in
            if rounded { UIBezierPath(roundedRect: rect, cornerRadius: size * 0.22).addClip() }
            let colors = [station.color.cgColor, station.color.darker().cgColor] as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: nil) {
                context.cgContext.drawLinearGradient(
                    gradient, start: .zero, end: CGPoint(x: size, y: size), options: []
                )
            }

            let paragraph = NSMutableParagraphStyle()
            paragraph.alignment = .center
            let attributes: [NSAttributedString.Key: Any] = [
                .font: roundedFont(size: size * (station.shortLabel.count > 3 ? 0.36 : 0.42)),
                .foregroundColor: UIColor.white,
                .paragraphStyle: paragraph,
            ]
            let text = station.shortLabel as NSString
            let textSize = text.size(withAttributes: attributes)
            text.draw(
                in: CGRect(x: 0, y: (size - textSize.height) / 2, width: size, height: textSize.height),
                withAttributes: attributes
            )
        }
        cache[key] = image
        return image
    }

    private static func roundedFont(size: CGFloat) -> UIFont {
        let font = UIFont.systemFont(ofSize: size, weight: .black)
        return font.fontDescriptor.withDesign(.rounded).map { UIFont(descriptor: $0, size: size) } ?? font
    }
}

extension UIColor {
    /// The same color, deeper: the far end of the station gradients.
    func darker() -> UIColor {
        var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
        getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)
        return UIColor(hue: hue, saturation: saturation, brightness: brightness * 0.68, alpha: alpha)
    }
}
