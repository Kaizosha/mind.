import Foundation

/// Writes the screen out for a model: one line saying what is in front, then a numbered line for each
/// thing on it. The numbers are what tap takes as element, and the points are in the screenshot's pixels.
enum ScreenText {
    static func view(of observation: PilotObservation, scale: Double, ownBundle: String) -> ScreenView {
        if observation.app == ownBundle {
            return ScreenView(
                text: "Screen: mind's own window is in front. You are that app and cannot work it. "
                    + "Open the app you need with open_app or open_url, or press home.",
                image: nil
            )
        }
        let elements = observation.elements ?? []
        var head = "Screen: " + (observation.app.isEmpty ? "an app" : "\(AppDirectory.name(for: observation.app)) (\(observation.app))")
        if observation.app == AppDirectory.homeScreen, elements.contains(where: { $0.type == "alert" }) {
            // iOS puts its own questions up as the Home Screen's, over whichever app set them off.
            head = "Screen: an alert from iOS, over the app that was in front"
        }
        head += ", \(pixels(observation.screenWidth, scale)) by \(pixels(observation.screenHeight, scale)) pixels"
        if observation.landscape {
            head += ", landscape"
        }
        if observation.keyboard {
            head += ", keyboard up"
            if let key = observation.returnKey, !key.isEmpty {
                head += " with a return key that says \(key)"
            }
        }
        head += "."
        if observation.changed == false {
            head += " Nothing on it changed after the last action."
        }
        if observation.moving == true {
            head += " Part of it was still moving, or still loading, when this was taken."
        }
        var lines = [head]
        if elements.isEmpty {
            lines.append(observation.image == nil ? "Nothing on it could be read." : "Its list is empty. Go by the screenshot.")
        }
        for (index, element) in elements.enumerated() {
            lines.append(line(index + 1, element, scale: scale))
        }
        return ScreenView(text: lines.joined(separator: "\n"), image: observation.image)
    }

    /// The kinds whose size matters to a gesture on them.
    private static let sized: Set<String> = ["slider", "text-area", "image", "picker", "wheel", "date-picker"]

    static func line(_ number: Int, _ element: PilotElement, scale: Double) -> String {
        var text = "\(number) \(element.type)"
        if !element.label.isEmpty {
            text += " \"\(element.label)\""
        }
        if let value = element.value, !value.isEmpty {
            text += " =\(value.clipped(to: 80))"
        }
        text += " (\(pixels(element.x, scale)),\(pixels(element.y, scale)))"
        if sized.contains(element.type) {
            text += " \(pixels(element.width, scale))x\(pixels(element.height, scale))"
        }
        if element.covered == true {
            text += " covered"
        }
        if !element.enabled {
            text += " disabled"
        }
        if element.selected {
            text += " selected"
        }
        if element.focused {
            text += " focused"
        }
        return text
    }

    private static func pixels(_ points: Double, _ scale: Double) -> Int {
        Int((points * scale).rounded())
    }
}
