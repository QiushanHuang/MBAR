import AppKit
import MBARCore
import SwiftUI

/// Optional local MCP transport. There is no listener, model call, settings
/// store or menu discovery here. Only an explicit --icon-mcp starts the loop.
@MainActor enum IconStudioServer {
    typealias Object = [String: Any]
    static let examples = ["awake-cup", "wind", "orbit", "press-moon", "still-mountain"]

    static func run() {
        while let line = readLine() {
            autoreleasepool {
                guard let reply = handle(line), let data = try? JSONSerialization.data(withJSONObject: reply) else { return }
                FileHandle.standardOutput.write(data + Data([10]))
            }
        }
    }

    static func handle(_ line: String) -> Object? {
        var reply: Object = ["jsonrpc": "2.0", "id": NSNull()]
        func failure(_ code: Int, _ message: String) -> Object {
            reply["error"] = ["code": code, "message": message] as Object
            return reply
        }
        guard line.utf8.count <= 65536, let request = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? Object
        else { return failure(-32700, "Invalid JSON or oversized message") }
        guard request["jsonrpc"] as? String == "2.0", let method = request["method"] as? String else {
            return failure(-32600, "Invalid JSON-RPC request")
        }
        guard let id = request["id"] else { return nil }
        guard id is String || id is Int else { return failure(-32600, "Invalid ID") }
        reply["id"] = id
        switch method {
        case "initialize":
            reply["result"] = [
                "protocolVersion": "2025-06-18",
                "serverInfo": ["name": "mbar-icon-studio", "version": "1.0"],
                "capabilities": ["tools": ["listChanged": false]]
            ] as Object
        case "ping": reply["result"] = Object()
        case "tools/list": reply["result"] = ["tools": tools]
        case "tools/call":
            guard let params = request["params"] as? Object, let name = params["name"] as? String,
                  tools.contains(where: { $0["name"] as? String == name }),
                  let arguments = params["arguments"] as? Object else { return failure(-32602, "Unknown tool or missing arguments") }
            do {
                let result = try call(name, arguments)
                reply["result"] = ["content": result, "isError": false] as Object
            } catch {
                reply["result"] = ["content": [text(error.localizedDescription)], "isError": true] as Object
            }
        default: return failure(-32601, "Method not found")
        }
        return reply
    }

    static var tools: [Object] {
        func tool(_ name: String, _ detail: String, _ properties: Object, _ required: String) -> Object {
            ["name": name, "description": detail,
             "inputSchema": ["type": "object", "properties": properties, "required": [required], "additionalProperties": false] as Object,
             "annotations": ["readOnlyHint": true, "openWorldHint": false]]
        }
        let target = ["type": "string", "description": "Optional bundle ID. Use info.marcel-dierkes.KeepingYouAwake for keepAwake."]
        return [
            tool("mbar_icon_example", "Read one bundled MBAR recipe. No external files.",
                 ["name": ["type": "string", "enum": examples] as Object], "name"),
            tool("mbar_icon_prompt", "Get MBAR icon drawing constraints and a starter prompt for a design brief.",
                 ["brief": ["type": "string", "maxLength": 600] as Object, "bundle": target], "brief"),
            tool("mbar_icon_preview", "Validate an MBAR recipe JSON string. Return normalized JSON and a static light/dark PNG of off (left) and on (right). No apply or live state.",
                 ["recipe": ["type": "string", "maxLength": 16384] as Object, "bundle": target], "recipe")
        ]
    }

    private static func text(_ string: String) -> Object { ["type": "text", "text": string] }

    private static func call(_ name: String, _ args: Object) throws -> [Object] {
        let bundle = args["bundle"] as? String ?? ""
        switch name {
        case "mbar_icon_example":
            guard let key = args["name"] as? String, examples.contains(key),
                  let url = Bundle.main.url(forResource: key, withExtension: "json", subdirectory: "mbar-icon-studio/examples") else {
                throw IconRecipe.Invalid("Use a bundled example name and the installed MBAR.app executable.")
            }
            return [text(try String(contentsOf: url, encoding: .utf8))]
        case "mbar_icon_prompt":
            guard let brief = args["brief"] as? String, !brief.isEmpty else { throw IconRecipe.Invalid("Missing brief") }
            let example = bundle == IconRecipe.awakeBundle ? IconRecipe.coffee(bundle: bundle) : IconRecipe(off: "star",on: "star.fill",state: .hover)
            return [text(example.prompt(brief: brief, bundle: bundle, original: false))]
        default:
            guard let raw = args["recipe"] as? String else { throw IconRecipe.Invalid("Missing recipe") }
            let recipe = try IconRecipe.parse(raw, bundle: bundle)
            try WorkshopArtwork.validate(recipe, bundle: bundle, source: NSImage(size: CGSize(width: 18, height: 18)))
            if recipe.usesSource { return [text(recipe.json), text("The original image stays private. Preview this source-based recipe in MBAR.")] }
            var still = recipe
            still.motion = .none
            var theme = ShelfAppearancePreset.builtIns[0].appearance
            theme.material = .color
            theme.opacity = 1
            let preview = VStack(spacing: 0) {
                ForEach([false,true], id: \.self) { dark in
                    HStack(spacing: 0) {
                        ForEach([false,true], id: \.self) { on in
                            WorkshopGlyph(recipe: still, active: on && recipe.state != .still, hovered: false, source: nil,
                                          appearance: Self.paper(theme, dark), style: .init())
                                .frame(width: 48, height: 48).frame(width: 90, height: 76)
                        }
                    }.background(dark ? Color(white: 0.09) : Color(white: 0.96))
                }
            }
            let renderer = ImageRenderer(content: preview)
            renderer.scale = 2
            guard let cg = renderer.cgImage, let png = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:]) else {
                throw IconRecipe.Invalid("Preview rendering failed")
            }
            return [text(recipe.json), ["type": "image", "mimeType": "image/png", "data": png.base64EncodedString()]]
        }
    }

    private static func paper(_ theme: ShelfAppearance, _ dark: Bool) -> ShelfAppearance {
        var value = theme
        value.tint = dark ? .black : .white
        return value
    }
}
