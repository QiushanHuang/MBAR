import Foundation
import FoundationModels
import MBARCore

@available(macOS 26, *)
@Generable
private struct IconProposal {
    @Guide(description: "Off artwork. Use an SF Symbol, source or a draw: path as specified.")
    var off: String
    @Guide(description: "Matching on artwork. Reuse off if static.")
    var on: String
    @Guide(.anyOf(["still", "hover", "press", "toggle", "keepAwake"]))
    var state: String
    @Guide(.anyOf(["regular", "light", "bold"]))
    var weight: String
    @Guide(.anyOf(["none", "spin", "pulse", "bob", "swing"]))
    var motion: String
    @Guide(.anyOf(["always", "hover", "active"]))
    var trigger: String
    @Guide(.range(0.5...8.0))
    var seconds: Double
    @Guide(description: "Omit for automatic color. Otherwise #RRGGBB.")
    var offColor: String?
    @Guide(description: "Omit for automatic color. Otherwise #RRGGBB.")
    var onColor: String?
    @Guide(description: "Optional small draw: path over the off icon. Omit unless requested.")
    var offOverlay: String?
    @Guide(description: "Optional small draw: path over the on icon. Omit unless requested.")
    var onOverlay: String?
    @Guide(description: "Optional #RRGGBB, only when offOverlay is present.")
    var offOverlayColor: String?
    @Guide(description: "Optional #RRGGBB, only when onOverlay is present.")
    var onOverlayColor: String?
}

enum IconDesignAssistant {
    static var available: Bool {
        if #available(macOS 26, *) { return SystemLanguageModel.default.isAvailable }
        return false
    }

    static func generate(_ prompt: String) async throws -> IconRecipe {
        guard #available(macOS 26, *), available else {
            throw IconRecipe.Invalid(L("ai.theOnDeviceAppleModelIs"))
        }
        let session = LanguageModelSession(model: SystemLanguageModel.default,
            instructions: "Generate a small, readable MBAR icon pair. Prefer valid macOS SF Symbol names. Keep the same silhouette. Do not use custom drawing commands unless requested.")
        let r = try await session.respond(to: prompt, generating: IconProposal.self).content
        guard let state = IconRecipe.State(rawValue: r.state), let weight = IconRecipe.Weight(rawValue: r.weight),
              let motion = IconRecipe.Motion(rawValue: r.motion), let trigger = IconRecipe.Trigger(rawValue: r.trigger) else {
            throw IconRecipe.Invalid(L("ai.theModelReturnedAnInvalidState"))
        }
        return IconRecipe(off: r.off, on: r.on, offColor: r.offColor, onColor: r.onColor, state: state,
                          weight: weight, motion: motion, trigger: trigger, seconds: r.seconds,
                          offOverlay: r.offOverlay, onOverlay: r.onOverlay,
                          offOverlayColor: r.offOverlayColor, onOverlayColor: r.onOverlayColor)
    }
}
