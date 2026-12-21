import Foundation

/// Order in both the sidebar and the grouped app list.
enum WorkAppCategory: Int, CaseIterable {
    case development, browser, design, ai, productivity, social, media, games, utilities, other

    func title(_ language: AppLanguage) -> String {
        switch self {
        case .development: return language.text("Development", "개발 도구")
        case .browser: return language.text("Browsers", "브라우저")
        case .design: return language.text("Design", "디자인")
        case .ai: return language.text("AI tools", "AI 도구")
        case .productivity: return language.text("Productivity", "문서 · 생산성")
        case .social: return language.text("Social & chat", "소셜 · 메신저")
        case .media: return language.text("Media", "미디어")
        case .games: return language.text("Games", "게임")
        case .utilities: return language.text("Utilities", "유틸리티")
        case .other: return language.text("Other", "기타")
        }
    }

    var symbolName: String {
        switch self {
        case .development: return "chevron.left.forwardslash.chevron.right"
        case .browser: return "globe"
        case .design: return "paintbrush"
        case .ai: return "sparkles"
        case .productivity: return "doc.text"
        case .social: return "bubble.left.and.bubble.right"
        case .media: return "play.rectangle"
        case .games: return "gamecontroller"
        case .utilities: return "wrench.and.screwdriver"
        case .other: return "square.grid.2x2"
        }
    }

    // Several browsers and terminals declare themselves as productivity apps.
    // Prefer stable IDs, then exact display names for alternate builds and web apps.
    private static let knownIDs: [String: Self] = index([
        .development: [
            "com.apple.dt.xcode", "com.apple.terminal", "com.apple.scripteditor2", "com.apple.automator",
            "com.apple.dt.simulator", "com.microsoft.vscode", "com.microsoft.vscodeinsiders",
            "com.t3tools.t3code", "com.todesktop.230313mzl4w4u92", "com.exafunction.windsurf", "dev.zed.zed",
            "com.sublimetext.4", "com.google.android.studio", "com.google.antigravity", "com.googlecode.iterm2",
            "com.mitchellh.ghostty", "dev.warp.warp-stable", "com.cmuxterm.app", "org.alacritty",
            "com.docker.docker", "com.postmanlabs.mac", "com.insomnia.app", "com.github.githubclient",
            "com.axosoft.gitkraken", "com.tinyapp.tableplus", "com.utmapp.utm", "com.unity3d.unityhub",
            "com.panic.nova", "com.apple.dt.instruments"
        ],
        .browser: [
            "at.studio.asidebrowser", "com.apple.safari", "com.apple.safaritechnologypreview",
            "com.google.chrome", "com.google.chrome.canary", "company.thebrowser.browser",
            "company.thebrowser.dia", "app.zen-browser.zen", "com.brave.browser", "org.mozilla.firefox",
            "org.mozilla.firefoxdeveloperedition", "com.microsoft.edgemac", "com.operasoftware.opera",
            "com.vivaldi.vivaldi", "org.chromium.chromium", "ai.perplexity.comet", "com.openai.atlas",
            "com.naver.whale"
        ],
        .design: [
            "com.figma.desktop", "com.framer.electron", "dev.pencil.desktop", "com.bohemiancoding.sketch3",
            "com.canva.canva", "com.adobe.photoshop", "com.adobe.illustrator", "com.adobe.xd",
            "org.blenderfoundation.blender", "org.inkscape.inkscape", "com.apple.freeform",
            "com.apple.digitalcolormeter", "com.apple.colorsyncutility"
        ],
        .ai: [
            "com.openai.chat", "com.anthropic.claudefordesktop", "ai.elementlabs.lmstudio", "ai.perplexity.mac",
            "com.electron.ollama"
        ],
        .productivity: [
            "notion.id", "md.obsidian", "com.cron.electron", "com.apple.notes", "com.apple.ical",
            "com.apple.mail", "com.apple.reminders", "com.apple.textedit", "com.apple.preview",
            "com.apple.stickies", "com.microsoft.word", "com.microsoft.excel", "com.microsoft.powerpoint",
            "com.microsoft.outlook", "com.microsoft.onenote.mac", "org.libreoffice.script",
            "com.apple.iwork.pages", "com.apple.iwork.numbers", "com.apple.iwork.keynote",
            "com.zoho.mail.desktop"
        ],
        .social: [
            "com.kakao.kakaotalkmac", "com.tinyspeck.slackmacgap", "com.hnc.discord", "com.hnc.discordcanary",
            "com.hnc.discordptb", "ru.keepcoder.telegram", "org.telegram.desktop", "com.tdesktop.telegram",
            "net.whatsapp.whatsapp", "com.apple.mobilesms", "com.apple.facetime",
            "org.whispersystems.signal-desktop", "com.linecorp.line", "us.zoom.xos", "com.microsoft.teams",
            "com.microsoft.teams2", "com.zoyi.channel.desk.osx", "com.facebook.archon",
            "com.twitter.twitter-mac"
        ],
        .media: [
            "com.apple.music", "com.apple.tv", "com.apple.podcasts", "com.apple.photos",
            "com.apple.quicktimeplayerx", "com.apple.voicememos", "com.spotify.client", "org.videolan.vlc",
            "com.colliderli.iina", "com.obsproject.obs-studio", "com.image-line.flstudio",
            "com.image-line.fl-cloud-plugins", "com.lemon.lvoverseas", "com.apple.finalcut",
            "com.apple.logic10"
        ],
        .games: [
            "com.valvesoftware.steam", "net.battle.app", "net.battle.bootstrapper",
            "com.epicgames.epicgameslauncher", "com.mojang.minecraftlauncher", "com.riotgames.riotclient",
            "com.overwolf.curseforge", "desktop.op.gg"
        ],
        .utilities: [
            "com.apple.finder", "com.apple.diskutility", "com.apple.home", "com.apple.passwords",
            "com.apple.screencontinuity", "com.apple.grapher", "com.apple.maps", "com.apple.dictionary",
            "com.apple.helpviewer", "com.apple.calculator", "com.apple.clock", "com.apple.findmy",
            "com.apple.weather", "com.apple.stocks", "com.philandro.anydesk", "com.teamviewer.teamviewer",
            "org.jdownloader.launcher", "com.raycast.macos"
        ]
    ])

    private static let knownNames: [String: Self] = index([
        .development: [
            "VS Code", "Visual Studio Code", "Cursor", "Windsurf", "Zed", "Nova", "Sublime Text", "VSCodium",
            "Xcode", "Android Studio", "T3 Code", "Codex", "Claude Code", "Antigravity", "Kiro",
            "IntelliJ IDEA", "WebStorm", "PyCharm", "GoLand", "Rider", "CLion", "Terminal", "터미널", "iTerm",
            "iTerm2", "Ghostty", "Warp", "Alacritty", "WezTerm", "cmux", "Docker", "Docker Desktop", "OrbStack",
            "GitHub", "GitHub Desktop", "GitKraken", "Sourcetree", "Fork", "Tower", "Postman", "Insomnia",
            "Bruno", "TablePlus", "DBeaver", "DataGrip", "Sequel Ace", "MongoDB Compass", "Proxyman", "Charles",
            "Xcodes", "Unity", "Unity Hub", "Godot", "Vercel", "Supabase", "GitLab", "Visual Studio",
            "GitHub Copilot", "Trae", "Trae CN", "Bolt", "Replit", "CodeRunner", "BBEdit", "CotEditor",
            "Android Studio Preview", "Sublime Merge", "DBeaver Community", "Redis Insight", "Termius", "Hyper",
            "Transmit", "Cyberduck", "FileZilla", "Paw", "RapidAPI", "Zed Preview", "RStudio", "JupyterLab",
            "Unity Editor", "Unreal Editor"
        ],
        .browser: [
            "Google Chrome", "Chrome", "Arc", "Dia", "Zen", "Zen Browser", "Safari", "Firefox",
            "Microsoft Edge", "Brave Browser", "Opera", "Opera GX", "Whale", "네이버 웨일", "Vivaldi", "Chromium",
            "Orion", "DuckDuckGo", "Comet", "ChatGPT Atlas", "Tor Browser"
        ],
        .design: [
            "Figma", "FigJam", "Sketch", "Framer", "Canva", "Blender", "Adobe XD", "Affinity Designer",
            "Affinity Photo", "Affinity Publisher", "Adobe Photoshop", "Adobe Illustrator", "Pixelmator Pro",
            "Inkscape", "GIMP", "Krita", "Spline", "Miro", "Penpot", "Zeplin", "Excalidraw"
        ],
        .ai: [
            "ChatGPT", "Claude", "Gemini", "Google Gemini", "Perplexity", "Grok", "Ollama", "LM Studio",
            "NotebookLM", "Google AI Studio", "Microsoft Copilot", "DeepSeek", "Poe", "Msty", "Jan", "Chatbox",
            "Midjourney", "뤼튼", "wrtn", "CLOVA X", "DeepL", "Claude Desktop", "Google AI"
        ],
        .productivity: [
            "Notion", "Notion Calendar", "Notion Mail", "Obsidian", "Linear", "Jira", "Confluence", "Trello",
            "Asana", "ClickUp", "Todoist", "Evernote", "Bear", "Things3", "Craft", "Google Docs",
            "Google Sheets", "Google Slides", "Google Drive", "Google Calendar", "Gmail", "Outlook",
            "Microsoft Word", "Microsoft Excel", "Microsoft PowerPoint", "Dropbox", "OneDrive", "한글",
            "한컴오피스 한글", "Polaris Office", "Goodnotes", "Spark", "Thunderbird", "Fantastical", "NAVER MYBOX"
        ],
        .social: [
            "KakaoTalk", "카카오톡", "Slack", "Discord", "Telegram", "Signal", "WhatsApp", "LINE", "Messenger",
            "Microsoft Teams", "Teams", "Zoom", "zoom.us", "Zoom Workplace", "Google Meet", "Google Chat",
            "Webex", "Skype", "FaceTime", "Messages", "WeChat", "Channel Talk", "채널톡", "Instagram", "Facebook",
            "Twitter", "Threads", "Reddit", "LinkedIn", "Bluesky", "TikTok", "네이버 밴드", "카카오워크", "Kakao Work",
            "BAND", "X", "LINE WORKS", "네이버웍스", "Zalo", "Viber", "Mattermost", "JANDI", "잔디",
            "WhatsApp Business"
        ],
        .media: [
            "Spotify", "YouTube", "YouTube Music", "Netflix", "Disney+", "티빙", "TVING", "Wavve", "Coupang Play",
            "쿠팡플레이", "Watcha", "왓챠", "Twitch", "Apple Music", "VLC", "IINA", "OBS", "OBS Studio", "CapCut",
            "DaVinci Resolve", "Final Cut Pro", "Logic Pro", "GarageBand", "Adobe Premiere Pro",
            "Adobe After Effects", "Melon", "멜론"
        ],
        .games: [
            "Steam", "Epic Games Launcher", "Battle.net", "Riot Client", "League of Legends", "Minecraft",
            "Roblox", "GeForce NOW"
        ],
        .utilities: [
            "Raycast", "Alfred", "Rectangle", "BetterTouchTool", "Karabiner-Elements", "1Password", "Bitwarden",
            "AnyDesk", "TeamViewer"
        ]
    ])

    private static func index(_ groups: [Self: [String]]) -> [String: Self] {
        Dictionary(uniqueKeysWithValues: groups.flatMap { category, values in
            values.map { ($0.lowercased(), category) }
        })
    }

    static func classify(id: String, name: String, metadata: String?) -> Self {
        let key = id.lowercased()
        if let match = knownIDs[key] { return match }
        if key.hasPrefix("com.jetbrains.") || key.hasPrefix("com.apple.dt.") { return .development }
        if let match = knownNames[name.lowercased()] { return match }
        switch metadata {
        case "public.app-category.developer-tools": return .development
        case "public.app-category.social-networking": return .social
        case "public.app-category.graphics-design": return .design
        case "public.app-category.productivity", "public.app-category.business": return .productivity
        case "public.app-category.entertainment", "public.app-category.music", "public.app-category.video",
             "public.app-category.photography", "public.app-category.news", "public.app-category.books": return .media
        case "public.app-category.utilities": return .utilities
        case "public.app-category.games": return .games
        case let value? where value.hasSuffix("-games"): return .games
        default: return .other
        }
    }
}
