import Foundation

extension IconRecipe {
    /// A deterministic fallback on Macs without Apple Intelligence. Match
    /// complete English words ("red" must not match "shared") and Chinese
    /// phrases, including bilingual briefs without spaces between scripts.
    public func matching(_ brief: String, bundle: String) throws -> Self {
        let text = brief.lowercased()
        let words = text.split(whereSeparator: { !$0.isASCII || !$0.isLetter }).map(String.init)
        let tokens = Set(words)
        let phrases = " " + words.joined(separator: " ") + " "
        func matches(_ word: String) -> Bool {
            if word.first?.isASCII == true {
                return word.contains(" ") ? phrases.contains(" " + word + " ") : tokens.contains(word)
            }
            return text.contains(word)
        }
        func has(_ words: String...) -> Bool { words.contains(where: matches) }
        var result = self
        let pairs: [([String], String, String)] = [
            (["原图","沿用","source","original","existing"],"source","source"),
            (["咖啡","杯","coffee","cup"],"cup.and.saucer","cup.and.saucer.fill"),
            (["风扇","风车","fan"],"fanblades","fanblades.fill"),
            (["月","moon"],"moon","moon.stars.fill"),
            (["太阳","sun"],"sun.max","sun.max.fill"),
            (["星","star"],"star","star.fill"),
            (["爱心","心形","心跳","heart"],"heart","heart.fill"),
            (["闪电","bolt","lightning"],"bolt","bolt.fill"),
            (["铃","bell"],"bell","bell.fill"),
            (["云","cloud"],"cloud","cloud.fill"),
            (["音乐","耳机","music","headphones"],"music.note","music.note.list"),
            (["锁","lock"],"lock.open","lock.fill"),
            (["叶","leaf","leaves"],"leaf","leaf.fill"),
            (["相机","camera"],"camera","camera.fill"),
            (["麦克风","话筒","mic","microphone"],"mic.slash","mic.fill"),
            (["纸飞机","paper plane","paperplane"],"paperplane","paperplane.fill"),
            (["盾","shield"],"shield","checkmark.shield.fill"),
            (["文件夹","folder"],"folder","folder.fill"),
            (["山峰","山脉","peak","peaks","mountain","mountains"],"mountain.2","mountain.2.fill")
        ]
        let pair = pairs.first { $0.0.contains(where: matches) }
        if let pair { result.off = pair.1; result.on = pair.2 }
        if pair?.1 == "mountain.2", has("自绘","矢量","vector") {
            let peaks = "draw:stroke M 2 19 L 9 6 L 13 13 L 16 9 L 22 19 Z | fill M 15 4 Q 15 2 17 2 Q 19 2 19 4 Q 19 6 17 6 Q 15 6 15 4 Z"
            result.off = peaks
            result.on = peaks
        }

        if has("细线","轻盈","light","thin","fine") { result.weight = .light }
        else if has("粗","bold","heavy","thick") { result.weight = .bold }
        else if has("标准线条","常规","regular","standard") { result.weight = .regular }

        let isStatic = has("静态","固定","static","still")
        let pressed = has("按下","按住","press","presses","pressed","pressing")
        let hovered = has("移入","悬停","hover","hovers","hovered","hovering")
        let active = has("开启","启动","激活","when active","when on","while active","while on","when enabled","when activated")
        let toggled = has("点击","点按","切换","toggle","toggles","click","clicks","clicked","clicking")
        let dot = has("通知圆点","通知点","角标","红点","notification dot","badge","status dot")
        if isStatic { result.state = .still }
        else if pressed { result.state = .press }
        else if bundle == Self.awakeBundle && (pair?.1 == "cup.and.saucer" || active || has("防休眠","sleep","awake")) {
            result.state = .keepAwake
        } else if active || toggled || dot { result.state = .toggle }
        else if hovered && pair != nil { result.state = .hover }

        if isStatic || has("无动效","不动","不旋转","no motion","no animation","no spin") { result.motion = .none }
        else if has("旋转","转动","常转","自转","spin","spins","rotate","rotates","spinning","rotating") { result.motion = .spin }
        else if has("呼吸","pulse","pulses","pulsing","breathe","breathes","breathing") { result.motion = .pulse }
        else if has("弹","跳","bounce","bounces","bouncing","bob","bobs","bobbing") { result.motion = .bob }
        else if has("摇","摆","swing","swings","swinging") { result.motion = .swing }

        if has("持续","一直","常转","always","continuously") { result.trigger = .always }
        else if hovered { result.trigger = .hover }
        else if (active || pressed) && result.state != .still { result.trigger = .active }
        else if isStatic { result.trigger = .hover }
        else if result.state == .still && result.motion != self.motion { result.trigger = .always }
        if has("慢","slow","slowly") { result.seconds = 3 }
        if has("快","fast","quickly") { result.seconds = 0.8 }

        if dot {
            let mark = "draw:fill M 15 5 C 15 0 22 0 22 5 C 22 10 15 10 15 5 Z"
            if result.state == .still {
                result.offOverlay = mark
                result.offOverlayColor = "#E13D54"
            } else {
                result.onOverlay = mark
                result.onOverlayColor = "#E13D54"
            }
        }
        if has("自动配色","自动黑白","adaptive") { result.offColor = nil; result.onColor = nil }
        else {
            let colors = [("黑","#000000"),("白","#FFFFFF"),("青","#099B95"),("红","#ED4659"),("绿","#20A565"),("蓝","#317FE8"),("紫","#9759DD"),
                          ("black","#000000"),("white","#FFFFFF"),("teal","#099B95"),("red","#ED4659"),
                          ("green","#20A565"),("blue","#317FE8"),("purple","#9759DD")]
            let hex = text.range(of: "#(?:[0-9a-f]{6}|[0-9a-f]{3})(?![a-z0-9])", options: .regularExpression)
                .map { String(text[$0]).uppercased() }
            // A red dot carries its own accent. Keep the base artwork adaptive.
            let dotAccent = dot && has("红点","red dot","red badge","red notification dot")
            if let color = hex ?? colors.first(where: { matches($0.0) })?.1, !dotAccent || hex != nil {
                result.onColor = color
                let onOnly = active || toggled || pressed || has("变","填充","fill","fills","filled")
                if result.state == .still || !onOnly { result.offColor = color }
            }
        }
        if result == self && pair == nil { throw Invalid(L("match.noNewSettingsMatchedTryFan")) }
        return result
    }
}
