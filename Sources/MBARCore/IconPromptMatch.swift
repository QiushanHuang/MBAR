import Foundation

extension IconRecipe {
    /// A small, deterministic fallback on Macs without Apple Intelligence.
    /// Only change fields explicitly matched by the brief.
    public func matching(_ brief: String, bundle: String) throws -> Self {
        let text = brief.lowercased()
        func has(_ words: String...) -> Bool { words.contains(where: text.contains) }
        var result = self
        let pairs: [([String],String,String)] = [
            (["原图","沿用","source"],"source","source"),
            (["咖啡","杯","coffee","awake"],"cup.and.saucer","cup.and.saucer.fill"),
            (["风扇","风车","fan"],"fanblades","fanblades.fill"),
            (["月","moon"],"moon","moon.stars.fill"),
            (["太阳","sun"],"sun.max","sun.max.fill"),
            (["星","star"],"star","star.fill"),
            (["爱心","心形","心跳","heart"],"heart","heart.fill"),
            (["闪电","bolt"],"bolt","bolt.fill"),
            (["铃","bell"],"bell","bell.fill"),
            (["云","cloud"],"cloud","cloud.fill"),
            (["音乐","耳机","music"],"music.note","music.note.list"),
            (["锁","lock"],"lock.open","lock.fill")
        ]
        let pair = pairs.first { $0.0.contains(where: text.contains) }
        if let pair { result.off = pair.1; result.on = pair.2 }
        if has("细线","轻盈","light","thin") { result.weight = .light }
        else if has("粗","bold","heavy") { result.weight = .bold }
        if has("静态","固定","static") { result.state = .still; result.motion = .none }
        else if bundle == Self.awakeBundle && (pair?.1 == "cup.and.saucer" || has("启动","防休眠","激活","开启","点击后")) {
            result.state = .keepAwake
        } else if has("点击","点按","切换","开启","启动","toggle","click") { result.state = .toggle }
        else if has("按下","press") { result.state = .press }
        else if has("移入","悬停","hover"), pair != nil { result.state = .hover }
        if has("无动效","不动","静态","static") { result.motion = .none }
        else if has("转","spin","rotate") { result.motion = .spin }
        else if has("呼吸","pulse") { result.motion = .pulse }
        else if has("弹","跳","bounce","bob") { result.motion = .bob }
        else if has("摇","摆","swing") { result.motion = .swing }
        if has("持续","一直","常转","always") { result.trigger = .always }
        else if has("移入","悬停","hover") { result.trigger = .hover }
        else if has("开启时","启动时","激活时","when active") && result.state != .still { result.trigger = .active }
        else if result.state == .still && result.motion != .none { result.trigger = .always }
        if has("慢","slow") { result.seconds = 3 }
        if has("快","fast") { result.seconds = 0.8 }
        if has("自动配色","自动黑白","adaptive") { result.offColor = nil; result.onColor = nil }
        else {
            let colors = [("黑","#000000"),("白","#FFFFFF"),("青","#099B95"),("红","#ED4659"),("绿","#20A565"),("蓝","#317FE8"),("紫","#9759DD")]
            let hex = text.range(of: "#[0-9a-f]{6}", options: .regularExpression).map { String(text[$0]).uppercased() }
            if let color = hex ?? colors.first(where: { text.contains($0.0) })?.1 {
                result.onColor = color
                if result.state == .still || !has("变","点击","开启","启动","激活","按下","填充") { result.offColor = color }
            }
        }
        if result == self && pair == nil {
            throw Invalid("未匹配到新设置。试试“风扇悬停旋转”或复制提示词交给 AI。")
        }
        return result
    }
}
