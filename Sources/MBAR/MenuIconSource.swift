import AppKit
import MBARCore

struct LoadedMenuIcons {
    var images: [String: NSImage] = [:]
    var sources: [String: String] = [:]
    var failures: [String: String] = [:]
}

/// Reads the owning app's menu-bar artwork, never its application icon and never
/// a crop of the screen. Only known resource names or verified embedded images
/// are accepted. Does not load/execute another bundle's executable.
@MainActor final class VerifiedMenuIconSource {
    private var cache: [String: NSImage] = [:]
    private var cacheSources: [String: String] = [:]

    /// Keep an adapter's artwork inside its intended point box, retaining its aspect ratio.
    private func fit(_ image: NSImage?, width: CGFloat = .greatestFiniteMagnitude, height: CGFloat) {
        guard let image, image.size.width > 0, image.size.height > 0 else { return }
        let factor = min(1, width / image.size.width, height / image.size.height)
        image.size = NSSize(width: image.size.width * factor, height: image.size.height * factor)
    }

    func load(_ items: [MenuItem]) async -> LoadedMenuIcons {
        var result = LoadedMenuIcons()
        let counts = Dictionary(grouping: items, by: \.bundle).mapValues(\.count)
        for item in items {
            guard !Task.isCancelled else { break }
            // A single app resource cannot identify several distinct items.
            guard counts[item.bundle] == 1 else {
                result.failures[item.id] = L("adapter.thisAppHasMultipleMenuItems"); continue
            }
            guard let appURL = NSRunningApplication(processIdentifier: item.pid)?.bundleURL,
                  let bundle = Bundle(url: appURL) else {
                result.failures[item.id] = L("adapter.theAppQuitOrItsResources"); continue
            }
            let version = bundle.infoDictionary?["CFBundleVersion"] as? String ?? ""
            let key = "\(item.bundle):\(item.pid):\(version)"
            var image = cache[key]
            var source = cacheSources[key]
            var failure = L("adapter.noBuiltInAdapterForThis")
            if image == nil {
                var resource: String?
                switch item.bundle {
                case "info.marcel-dierkes.KeepingYouAwake": resource = "InactiveIcon"
                case "app.monitorcontrol.MonitorControl": resource = "status"
                case "io.tailscale.ipn.macsys": resource = "StatusBarIcon"
                case "com.drbuho.disktool.BuhoNTFSMenu": resource = "menuicon"
                case "com.netease.uuremote": resource = "StatusIcon"
                default: break
                }
                if let resource {
                    failure = L("adapter.theMenuIconResourceNameOr")
                    image = bundle.image(forResource: NSImage.Name(resource))?.copy() as? NSImage
                    // Oversized source canvases do not establish the app's displayed menu size.
                    if let image, image.size.height > ShelfMetrics.standardGlyphHeightLimit { fit(image, height: ShelfMetrics.referenceIconHeight) }
                    source = L("adapter.menuBarResource0Static", resource)
                } else if item.bundle == "com.openai.codex",
                          let url = bundle.url(forResource: "chatgptTemplate@2x", withExtension: "png") {
                    image = NSImage(contentsOf: url)
                    fit(image, width: 18, height: 18); image?.isTemplate = true
                    source = L("adapter.menuBarResourceChatgptTemplate2xPng")
                } else if item.bundle == "studio.qiushan.ScreenPilot" {
                    // Verified in ScreenPilot's status-item creation code.
                    image = NSImage(systemSymbolName: "display.2", accessibilityDescription: item.name)
                    fit(image, width: 24, height: 20)
                    source = L("adapter.menuBarSymbolDisplay2Static")
                } else if ["com.electron.dockerdesktop", "com.ugreen.pro.client"].contains(item.bundle),
                          let resources = bundle.resourceURL {
                    let path = item.bundle == "com.electron.dockerdesktop"
                        ? "assets/tray/darwin/statusItemIcon-0Template@2x.png" : "icon/ugreen_tray_normal.png"
                    let archiveURL = resources.appendingPathComponent("app.asar")
                    let data = await Task.detached(priority: .userInitiated) {
                        guard let archive = try? Data(contentsOf: archiveURL, options: .mappedIfSafe) else { return Optional<Data>.none }
                        return ASARResource.extract(from: archive, path: path)
                    }.value
                    if let data, let decoded = NSImage(data: data), decoded.size.height > 0 {
                        fit(decoded, height: ShelfMetrics.referenceIconHeight)
                        decoded.isTemplate = true
                        image = decoded; source = L("adapter.menuBarResource0Static", path)
                    }
                    failure = L("adapter.theIconArchiveIsMissingChanged")
                } else if let executable = bundle.executableURL {
                    let descriptor: (prefix: Data, count: Int, hash: String, name: String, size: CGFloat)?
                    switch item.bundle {
                    case "com.crystalidea.macsfancontrol":
                        descriptor = (Data([137,80,78,71,13,10,26,10]), 1005,
                            "5dbdc40e40fae554d05eeb5ddf4a9aa71120d96175f8771a9a82b446ac604815", "tray_grey@2x.png", 18)
                    case "io.github.clash-verge-rev.clash-verge-rev":
                        descriptor = (Data([0,0,1,0]), 15215,
                            "3017229ff26e3176c77eb57a925906546b4fe6b76755a80d254c49314774a691", "tray-icon-mono.ico", 20)
                    default: descriptor = nil
                    }
                    if let descriptor {
                        failure = L("adapter.theEmbeddedMenuIconChangedIts")
                        let data = await Task.detached(priority: .userInitiated) {
                            guard let attributes = try? FileManager.default.attributesOfItem(atPath: executable.path),
                                  let size = attributes[.size] as? NSNumber, size.intValue <= 536_870_912,
                                  let binary = try? Data(contentsOf: executable, options: .mappedIfSafe) else { return Optional<Data>.none }
                            return EmbeddedIcon.extract(from: binary, prefix: descriptor.prefix,
                                                        length: descriptor.count, sha256: descriptor.hash)
                        }.value
                        if let data {
                            image = NSImage(data: data)
                            fit(image, width: descriptor.size, height: descriptor.size)
                            image?.isTemplate = true
                            source = L("adapter.embeddedMenuIcon0VerifiedStatic", descriptor.name)
                        }
                    }
                }
                if let image, image.isValid, image.size.width > 0, image.size.height > 0 {
                    cache[key] = image; cacheSources[key] = source
                } else { image = nil }
            }
            guard let image else { result.failures[item.id] = failure; continue }
            result.images[item.id] = image
            result.sources[item.id] = source
        }
        // Do not retain resources for exited/replaced applications indefinitely.
        let livePrefixes = items.map { "\($0.bundle):\($0.pid):" }
        cache = cache.filter { key, _ in livePrefixes.contains { key.hasPrefix($0) } }
        cacheSources = cacheSources.filter { cache[$0.key] != nil }
        return result
    }
}
