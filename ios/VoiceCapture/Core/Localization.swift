import Foundation
import Combine

// MARK: - Languages

enum AppLanguage: String, CaseIterable {
    case zh
    case ja
    case en

    var displayName: String {
        switch self {
        case .zh: return "中文"
        case .ja: return "日本語"
        case .en: return "English"
        }
    }

    var locale: Locale {
        switch self {
        case .zh: return Locale(identifier: "zh_CN")
        case .ja: return Locale(identifier: "ja_JP")
        case .en: return Locale(identifier: "en_US")
        }
    }
}

// MARK: - Localized dates (follow the app language, not the system locale)

@MainActor
func localizedDateTime(_ date: Date) -> String {
    let df = DateFormatter()
    df.locale = Localizer.shared.lang.locale
    df.setLocalizedDateFormatFromTemplate("MMMdHm")
    return df.string(from: date)
}

@MainActor
func localizedMonthLabel(_ date: Date) -> String {
    let df = DateFormatter()
    df.locale = Localizer.shared.lang.locale
    df.setLocalizedDateFormatFromTemplate("yyyyMMM")
    return df.string(from: date)
}

/// Month grouping key (language-independent, used for filtering)
func monthKey(_ date: Date) -> String {
    let df = DateFormatter()
    df.locale = Locale(identifier: "en_US_POSIX")
    df.dateFormat = "yyyy-MM"
    return df.string(from: date)
}

// MARK: - Localizer

@MainActor
final class Localizer: ObservableObject {
    static let shared = Localizer()

    private static let key = "app_lang"

    @Published var lang: AppLanguage

    private init() {
        let raw = UserDefaults.standard.string(forKey: Self.key)
        lang = AppLanguage(rawValue: raw ?? "") ?? .zh
    }

    func setLang(_ l: AppLanguage) {
        guard l != lang else { return }
        lang = l
        UserDefaults.standard.set(l.rawValue, forKey: Self.key)
    }
}

// MARK: - Translation lookup

/// Global translation helper. Looks up the current language, falls back to zh,
/// then to the key itself. Views must observe `Localizer.shared` (or be keyed on
/// `loc.lang` at the root) to re-render when the language changes.
@MainActor
func L(_ key: String) -> String {
    let lang = Localizer.shared.lang
    guard let entry = i18nStore[key] else { return key }
    return entry[lang] ?? entry[.zh] ?? key
}

// MARK: - Translation store

private let i18nStore: [String: [AppLanguage: String]] = [
    // App
    "app.name": [.zh: "Voice Capture", .ja: "Voice Capture", .en: "Voice Capture"],
    "app.slogan": [.zh: "随身录音 · AI 提炼 · 智能记忆",
                   .ja: "携帯録音 · AI要約 · スマート記憶",
                   .en: "Pocket recording · AI distilling · Smart memory"],

    // Tabs
    "tab.recordings": [.zh: "录音", .ja: "録音", .en: "Recordings"],
    "tab.devices": [.zh: "来源", .ja: "ソース", .en: "Sources"],
    "sources.title": [.zh: "录音来源", .ja: "録音ソース", .en: "Recording sources"],
    "sources.mic": [.zh: "手机麦克风", .ja: "iPhone のマイク", .en: "iPhone microphone"],
    "sources.mic.sub": [.zh: "在「录音」页点录音按钮开始。", .ja: "「録音」タブの録音ボタンから始めます。", .en: "Start from the record button on the Recordings tab."],
    "sources.file": [.zh: "导入音频文件", .ja: "音声ファイルを読み込む", .en: "Import an audio file"],
    "sources.file.sub": [.zh: "从「文件」App 选择 m4a / mp3 / wav 等。", .ja: "「ファイル」App から m4a / mp3 / wav などを選びます。", .en: "Pick m4a / mp3 / wav and more from the Files app."],
    "sources.device": [.zh: "外部录音设备", .ja: "外部の録音デバイス", .en: "External recorder"],
    "sources.device.sub": [.zh: "本 App 不内置任何厂商设备的驱动。请使用自己购买的、带开放接口的录音设备，通过 adapter 把音频上传到服务器的 /api/v1/ingest。",
                           .ja: "このアプリには特定メーカーのデバイス用ドライバーは入っていません。ご自身で購入した、オープンな接続方法を持つ録音デバイスを、アダプターからサーバーの /api/v1/ingest へアップロードして接続してください。",
                           .en: "This app ships no vendor device drivers. Use a recorder you own that has an open interface, and upload its audio to the server's /api/v1/ingest through an adapter."],
    "sources.endpoint": [.zh: "上传地址", .ja: "アップロード先", .en: "Upload endpoint"],
    "sources.token": [.zh: "生成设备令牌", .ja: "デバイス用トークンを発行", .en: "Create a device token"],
    "sources.token.copied": [.zh: "已复制到剪贴板（请妥善保管）", .ja: "クリップボードにコピーしました（大切に保管してください）", .en: "Copied to the clipboard (keep it secret)"],
    "sources.token.cloudOnly": [.zh: "外部设备需要云服务模式（自托管服务器）。", .ja: "外部デバイスはクラウドモード（セルフホストのサーバー）で使えます。", .en: "External devices need cloud mode (your own server)."],
    "sources.devices": [.zh: "已接入的设备", .ja: "接続済みのデバイス", .en: "Connected devices"],
    "sources.devices.empty": [.zh: "还没有设备上传过录音。", .ja: "まだデバイスからのアップロードはありません。", .en: "No device has uploaded yet."],
    "sources.lastSync": [.zh: "最近上传", .ja: "最終アップロード", .en: "Last upload"],
    "sources.example": [.zh: "示例", .ja: "例", .en: "Example"],
    "tab.ai": [.zh: "AI", .ja: "AI", .en: "AI"],
    "tab.tasks": [.zh: "任务", .ja: "タスク", .en: "Tasks"],
    "tab.me": [.zh: "我的", .ja: "マイ", .en: "Me"],
    "tasks.pending": [.zh: "待办", .ja: "未完了", .en: "Pending"],
    "tasks.completed": [.zh: "已完成", .ja: "完了", .en: "Completed"],
    "tasks.allDone": [.zh: "全部完成 🎉", .ja: "すべて完了 🎉", .en: "All done 🎉"],
    "tasks.empty": [.zh: "暂无任务", .ja: "タスクなし", .en: "No tasks"],
    "tasks.empty.sub": [.zh: "录音分析后，待办会自动汇总到这里", .ja: "録音分析後、タスクがここに集約されます", .en: "Action items from your recordings will appear here"],
    "tasks.completeAll": [.zh: "全部完成", .ja: "すべて完了", .en: "Complete all"],
    "tasks.unknownSource": [.zh: "其他", .ja: "その他", .en: "Other"],

    // Common
    "common.cancel": [.zh: "取消", .ja: "キャンセル", .en: "Cancel"],
    "common.done": [.zh: "完成", .ja: "完了", .en: "Done"],
    "common.save": [.zh: "保存", .ja: "保存", .en: "Save"],
    "common.ok": [.zh: "好", .ja: "OK", .en: "OK"],
    "common.refresh": [.zh: "刷新", .ja: "更新", .en: "Refresh"],
    "common.loading": [.zh: "加载中…", .ja: "読み込み中…", .en: "Loading…"],

    // Service mode (Models.swift)
    "mode.cloud.title": [.zh: "云服务", .ja: "クラウド", .en: "Cloud"],
    "mode.local.title": [.zh: "本地服务", .ja: "ローカル", .en: "Local"],
    "mode.cloud.subtitle": [.zh: "录音上传到服务器，自动转录 + AI 分析",
                            .ja: "録音をサーバーへアップロードし、自動文字起こし + AI分析",
                            .en: "Uploads recordings to the server for auto transcription + AI analysis"],
    "mode.local.subtitle": [.zh: "录音仅保存在本机，不上传、不分析",
                            .ja: "録音は端末内のみに保存。アップロードも分析もしません",
                            .en: "Recordings stay on this device only — no upload, no analysis"],

    // Status (Theme.swift)
    "status.uploaded": [.zh: "已上传", .ja: "アップロード済み", .en: "Uploaded"],
    "status.transcribing": [.zh: "转录中", .ja: "文字起こし中", .en: "Transcribing"],
    "status.transcribed": [.zh: "已转录", .ja: "文字起こし済み", .en: "Transcribed"],
    "status.analyzing": [.zh: "分析中", .ja: "分析中", .en: "Analyzing"],
    "status.done": [.zh: "已完成", .ja: "完了", .en: "Done"],
    "status.no_speech": [.zh: "未检测到人声", .ja: "音声なし", .en: "No speech"],
    "status.error": [.zh: "失败", .ja: "失敗", .en: "Failed"],
    "status.local": [.zh: "本地", .ja: "ローカル", .en: "Local"],

    // Login
    "login.selectMode": [.zh: "选择服务模式", .ja: "サービスモードを選択", .en: "Select service mode"],
    "login.signIn": [.zh: "登录", .ja: "ログイン", .en: "Sign in"],
    "login.register": [.zh: "注册", .ja: "登録", .en: "Sign up"],
    "login.email": [.zh: "邮箱", .ja: "メールアドレス", .en: "Email"],
    "login.username": [.zh: "用户名", .ja: "ユーザー名", .en: "Username"],
    "login.password": [.zh: "密码", .ja: "パスワード", .en: "Password"],
    "login.server": [.zh: "服务器：", .ja: "サーバー：", .en: "Server: "],
    "login.localHint": [.zh: "本地模式下，录音仅保存在本机，不上传服务器，也不进行 AI 分析。",
                        .ja: "ローカルモードでは録音は端末内のみに保存され、アップロードもAI分析も行いません。",
                        .en: "In local mode, recordings are saved on this device only — not uploaded, not analyzed by AI."],
    "login.nickname": [.zh: "昵称（可选）", .ja: "ニックネーム（任意）", .en: "Nickname (optional)"],
    "login.submit.local": [.zh: "进入本地模式", .ja: "ローカルモードを開始", .en: "Enter local mode"],
    "login.submit.register": [.zh: "注册并登录", .ja: "登録してログイン", .en: "Sign up & sign in"],
    "login.submit.signIn": [.zh: "登录", .ja: "ログイン", .en: "Sign in"],
    "login.err.emailPassword": [.zh: "请填写邮箱和密码", .ja: "メールアドレスとパスワードを入力してください", .en: "Please enter email and password"],
    "login.err.username": [.zh: "请填写用户名", .ja: "ユーザー名を入力してください", .en: "Please enter a username"],

    // Server config
    "server.section": [.zh: "服务器地址", .ja: "サーバーアドレス", .en: "Server address"],
    "server.hint": [.zh: "填写你自己部署的服务器地址（docker compose 启动后默认是 http://<电脑的IP>:8090）。",
                    .ja: "セルフホストしたサーバーのアドレスを入力します（docker compose で起動した場合は http://<PC の IP>:8090）。",
                    .en: "Enter the address of your own server (with docker compose: http://<your computer IP>:8090)."],
    "server.title": [.zh: "服务器设置", .ja: "サーバー設定", .en: "Server settings"],

    // Recordings
    "rec.title": [.zh: "录音", .ja: "録音", .en: "Recordings"],
    "rec.empty.title": [.zh: "还没有录音", .ja: "まだ録音がありません", .en: "No recordings yet"],
    "rec.empty.cloud": [.zh: "用手机麦克风录音、导入音频文件，或从外部设备上传。录音会自动转写并由 AI 整理。",
                        .ja: "iPhone のマイクで録音、音声ファイルを読み込み、または外部デバイスからアップロードできます。録音は自動で文字起こしされ、AI が整理します。",
                        .en: "Record with the phone mic, import an audio file, or upload from an external device. Recordings are transcribed and organized by AI."],
    "rec.empty.local": [.zh: "用手机麦克风录音或导入音频文件，录音只保存在本机。",
                        .ja: "iPhone のマイクで録音するか、音声ファイルを読み込みます。録音はこの端末にだけ保存されます。",
                        .en: "Record with the phone mic or import an audio file. Recordings stay on this device."],
    "rec.manual": [.zh: "手动录音（手机麦克风）", .ja: "手動録音（端末マイク）", .en: "Record manually (phone mic)"],

    // Recorder sheet
    "recorder.title": [.zh: "录音", .ja: "録音", .en: "Recording"],
    "recorder.permissionTitle": [.zh: "需要麦克风权限", .ja: "マイクの許可が必要です", .en: "Microphone access needed"],
    "recorder.permissionMsg": [.zh: "请在「设置 > Voice Capture」中开启麦克风权限。",
                               .ja: "「設定 > Voice Capture」でマイクの許可を有効にしてください。",
                               .en: "Please enable microphone access in Settings > Voice Capture."],
    "recorder.cantStart": [.zh: "无法开始录音", .ja: "録音を開始できません", .en: "Couldn't start recording"],
    "recorder.savedLocal": [.zh: "已保存到本机", .ja: "端末に保存しました", .en: "Saved to this device"],
    "recorder.uploading": [.zh: "正在上传…", .ja: "アップロード中…", .en: "Uploading…"],
    "recorder.uploadOk": [.zh: "上传成功，AI 分析进行中…", .ja: "アップロード成功、AI分析中…", .en: "Uploaded, AI analysis in progress…"],
    "recorder.uploadFail": [.zh: "上传失败：", .ja: "アップロード失敗：", .en: "Upload failed: "],

    // Recording detail
    "detail.transcript": [.zh: "转录文本", .ja: "文字起こし", .en: "Transcript"],
    "detail.insight": [.zh: "分析综述", .ja: "分析サマリー", .en: "Analysis"],
    "detail.tapToPlay": [.zh: "点句可跳播", .ja: "タップで再生", .en: "Tap a line to play"],
    "detail.commitments": [.zh: "承诺", .ja: "約束", .en: "Commitments"],
    "detail.share": [.zh: "分享纪要", .ja: "共有", .en: "Share summary"],
    "detail.reanalyze": [.zh: "重新分析（刷新逐句/承诺等）", .ja: "再分析", .en: "Re-analyze"],
    "detail.reanalyzing": [.zh: "重新分析中…约1分钟", .ja: "再分析中…", .en: "Re-analyzing… ~1 min"],
    "ask.listening": [.zh: "正在听…说完点发送", .ja: "聞き取り中…", .en: "Listening…"],
    "insights.portraitLoading": [.zh: "正在生成画像…", .ja: "プロフィール生成中…", .en: "Generating…"],
    "ask.entry": [.zh: "问我的录音…", .ja: "録音に質問…", .en: "Ask my recordings…"],
    "insights.digest": [.zh: "近期简报", .ja: "最近のまとめ", .en: "Recent brief"],
    "insights.digest.recs": [.zh: "录音", .ja: "録音", .en: "recordings"],
    "insights.digest.pending": [.zh: "待办", .ja: "未完了", .en: "to-do"],
    "insights.digest.people": [.zh: "相关人", .ja: "関係者", .en: "people"],
    "person.empty": [.zh: "暂无与此人相关的记录", .ja: "この人に関する記録はありません", .en: "No records involving this person"],
    "glossary.title": [.zh: "个人词库", .ja: "用語集", .en: "Glossary"],
    "glossary.hint": [.zh: "把常被听错的词加进来（如人名/术语），以后转写会自动纠正", .ja: "誤認識されやすい語を登録すると自動補正されます", .en: "Add commonly mis-heard words (names/terms); future transcripts auto-correct them"],
    "glossary.add": [.zh: "添加词条", .ja: "追加", .en: "Add term"],
    "glossary.wrong": [.zh: "易错写法（转写出来的错字）", .ja: "誤り", .en: "Mis-heard"],
    "glossary.right": [.zh: "正确写法", .ja: "正しい", .en: "Correct"],
    "glossary.addBtn": [.zh: "添加", .ja: "追加", .en: "Add"],
    "glossary.list": [.zh: "已有词条", .ja: "登録済み", .en: "Terms"],
    "scene.auto": [.zh: "自动", .ja: "自動", .en: "Auto"],
    "detail.editTranscript": [.zh: "修正转写", .ja: "文字起こしを修正", .en: "Edit transcript"],
    "ask.title": [.zh: "问我的录音", .ja: "録音に質問", .en: "Ask my recordings"],
    "ask.placeholder": [.zh: "问任何关于你录音内容的问题", .ja: "録音内容について質問", .en: "Ask anything about your recordings"],
    "ask.thinking": [.zh: "正在检索你的录音…", .ja: "録音を検索中…", .en: "Searching your recordings…"],
    "ask.sources": [.zh: "来源", .ja: "出典", .en: "Sources"],
    "ask.failed": [.zh: "回答失败，请重试", .ja: "失敗しました", .en: "Failed, please retry"],
    "ask.hint.title": [.zh: "问我的录音", .ja: "録音に質問", .en: "Ask my recordings"],
    "ask.hint.body": [.zh: "我会从你所有录音里检索并回答，附上来源，可点开核对。", .ja: "すべての録音から検索して回答し、出典を示します。", .en: "I search across all your recordings and answer with sources you can open."],
    "ask.example1": [.zh: "上次和谁聊了报价？", .ja: "前回、誰と見積もりの話をした？", .en: "Who did I discuss pricing with?"],
    "ask.example2": [.zh: "本周有哪些人答应给我东西？", .ja: "今週、誰が何かを約束した？", .en: "Who promised me something this week?"],
    "ask.example3": [.zh: "总结一下关于X项目的讨论", .ja: "Xプロジェクトの議論をまとめて", .en: "Summarize discussions about project X"],
    "detail.speaker": [.zh: "说话人", .ja: "話者", .en: "Speaker "],
    "detail.speakers": [.zh: "说话人", .ja: "話者", .en: "Speakers"],
    "detail.speakers.hint": [.zh: "点击说话人标记名字。橙色=AI 声纹推测，点开可确认或纠正；确认/纠正后才会用于学习", .ja: "話者をタップして名前を設定。オレンジ=AI推測、タップで確認・修正できます", .en: "Tap a speaker to name them. Orange = AI guess — tap to confirm or correct; only confirmed names are learned"],
    "detail.speakers.guess": [.zh: "AI推测", .ja: "AI推測", .en: "guess"],
    "common.saveFailed": [.zh: "保存失败，请重试", .ja: "保存に失敗しました", .en: "Save failed, please retry"],
    "common.confirm": [.zh: "知道了", .ja: "OK", .en: "OK"],
    "rec.sort.newest": [.zh: "最新优先", .ja: "新しい順", .en: "Newest first"],
    "rec.sort.oldest": [.zh: "最早优先", .ja: "古い順", .en: "Oldest first"],
    "rec.filter.source": [.zh: "来源", .ja: "ソース", .en: "Source"],
    "rec.filter.month": [.zh: "月份", .ja: "月", .en: "Month"],
    "source.device": [.zh: "外部设备", .ja: "外部デバイス", .en: "Device"],
    "source.app": [.zh: "App录音", .ja: "アプリ録音", .en: "App"],
    "source.import": [.zh: "导入", .ja: "インポート", .en: "Imported"],
    "rec.import": [.zh: "导入音频", .ja: "音声をインポート", .en: "Import audio"],
    "import.processing": [.zh: "正在导入…", .ja: "インポート中…", .en: "Importing…"],
    "import.ok": [.zh: "导入成功", .ja: "インポート完了", .en: "Imported"],
    "import.failed": [.zh: "导入失败", .ja: "インポート失敗", .en: "Import failed"],
    "detail.speakers.rename": [.zh: "标记说话人", .ja: "話者に名前を付ける", .en: "Name this speaker"],
    "detail.speakers.namePlaceholder": [.zh: "输入名字（留空清除）", .ja: "名前を入力（空で削除）", .en: "Enter a name (blank to clear)"],
    "voiceprint.title": [.zh: "通话对象", .ja: "通話相手", .en: "Speakers"],
    "voiceprint.rename": [.zh: "重命名对象", .ja: "名前を変更", .en: "Rename"],
    "voiceprint.merge": [.zh: "合并", .ja: "統合", .en: "Merge"],
    "voiceprint.mergeHint": [.zh: "把「%@」合并到下面选中的对象（识别为同一个人时）", .ja: "「%@」を選択した対象に統合します", .en: "Merge \"%@\" into the selected person below"],
    "voiceprint.mergeInto": [.zh: "合并到此", .ja: "ここに統合", .en: "Merge into"],
    "voiceprint.playFailed": [.zh: "示例音频播放失败", .ja: "サンプル再生に失敗", .en: "Failed to play sample"],
    "voiceprint.settingsHint": [.zh: "为说话人标记名字后，会自动建立声纹，之后同一人会被自动识别", .ja: "話者に名前を付けると声紋が作成され、次回から自動認識されます", .en: "Naming a speaker creates a voiceprint so the same person is auto-recognized next time"],
    "voiceprint.hint": [.zh: "这些声纹仅用于在你自己的录音中自动识别说话人。声纹属于敏感信息，可随时删除。", .ja: "声紋はあなたの録音内で話者を自動認識するためだけに使われます。いつでも削除できます。", .en: "These voiceprints are used only to auto-recognize speakers in your own recordings. You can delete them anytime."],
    "voiceprint.empty": [.zh: "还没有声纹档案。在录音详情里给说话人标记名字即可创建。", .ja: "声紋はまだありません。録音詳細で話者に名前を付けると作成されます。", .en: "No voiceprints yet. Name a speaker in a recording to create one."],
    "voiceprint.samples": [.zh: "样本 ", .ja: "サンプル ", .en: "samples "],
    "detail.aiAnalysis": [.zh: "AI 分析", .ja: "AI分析", .en: "AI analysis"],
    "detail.analyzing": [.zh: "分析进行中…", .ja: "分析中…", .en: "Analyzing…"],
    "detail.summary": [.zh: "摘要", .ja: "要約", .en: "Summary"],
    "detail.tags": [.zh: "标签", .ja: "タグ", .en: "Tags"],
    "detail.keyPoints": [.zh: "关键点", .ja: "要点", .en: "Key points"],
    "detail.todos": [.zh: "待办事项", .ja: "ToDo", .en: "Action items"],
    "detail.reminders": [.zh: "提醒", .ja: "リマインダー", .en: "Reminders"],
    "detail.noAnalysis": [.zh: "暂无分析结果，稍后下拉刷新",
                          .ja: "分析結果はまだありません。後で下に引いて更新してください",
                          .en: "No analysis yet — pull to refresh later"],
    "detail.refreshAnalysis": [.zh: "刷新分析", .ja: "分析を更新", .en: "Refresh analysis"],
    "detail.downloadToPlay": [.zh: "点击下载播放", .ja: "タップしてダウンロード再生", .en: "Tap to download & play"],
    "detail.voiceOnly": [.zh: "仅人声（跳过静音）", .ja: "音声のみ（無音をスキップ）", .en: "Voice only (skip silence)"],
    "detail.local.note": [.zh: "使用大模型「阅后即焚」模式进行总结分析：录音临时送大模型分析后即刻销毁，不留存服务器，录音始终保留在你的手机。",
                          .ja: "大規模モデルの「閲覧後消去」モードで要約・分析します：録音は一時的にモデルへ送られ分析後ただちに破棄され、サーバーには残りません。録音は常に端末内に保管されます。",
                          .en: "Summarize & analyze in LLM “ephemeral” mode: the recording is sent to the model just for analysis and destroyed immediately — nothing is kept on the server. The recording always stays on your phone."],
    "detail.local.reanalyze": [.zh: "重新分析", .ja: "再分析", .en: "Re-analyze"],
    "detail.local.analyzing": [.zh: "分析中…", .ja: "分析中…", .en: "Analyzing…"],
    "detail.local.analyze": [.zh: "阅后即焚分析这段录音", .ja: "閲覧後消去モードで分析", .en: "Analyze (ephemeral mode)"],
    "detail.local.uploading": [.zh: "正在分析（阅后即焚）…", .ja: "分析中（閲覧後消去）…", .en: "Analyzing (ephemeral)…"],
    "detail.downloadFail": [.zh: "下载失败", .ja: "ダウンロード失敗", .en: "Download failed"],
    "detail.noAnalysisShort": [.zh: "暂无分析结果", .ja: "分析結果はありません", .en: "No analysis result"],

    // Devices

    // AI Insights
    "insights.title": [.zh: "AI 洞察", .ja: "AIインサイト", .en: "AI insights"],
    "insights.portrait": [.zh: "你的画像", .ja: "あなたのプロフィール", .en: "Your profile"],
    "insights.basedOn": [.zh: "基于 %d 段录音", .ja: "%d 件の録音に基づく", .en: "Based on %d recordings"],
    "insights.noPortrait": [.zh: "还没有足够的录音来生成画像。多录几段后回来看看。",
                            .ja: "プロフィールを生成するための録音がまだ足りません。もう少し録音してから確認してください。",
                            .en: "Not enough recordings yet to build a profile. Record a few more and check back."],
    "insights.people": [.zh: "人物图谱", .ja: "人物マップ", .en: "People graph"],
    "insights.todos": [.zh: "待办事项", .ja: "ToDo", .en: "Action items"],
    "insights.noTodos": [.zh: "暂无待办。AI 会从你的录音里自动提取要做的事。",
                         .ja: "ToDoはありません。AIが録音からやるべきことを自動で抽出します。",
                         .en: "No action items yet. AI extracts things to do from your recordings automatically."],
    "insights.localNote.title": [.zh: "AI 洞察需要云服务模式", .ja: "AIインサイトにはクラウドモードが必要です", .en: "AI insights require cloud mode"],
    "insights.localNote.body": [.zh: "本地模式下录音不上传云端，无法生成跨录音的画像与人物图谱。可在「我的」切换到云服务模式。",
                                .ja: "ローカルモードでは録音をクラウドにアップロードしないため、録音を横断したプロフィールや人物マップを生成できません。「マイ」からクラウドモードに切り替えられます。",
                                .en: "In local mode recordings aren't uploaded, so cross-recording profiles and people graphs can't be generated. Switch to cloud mode under \"Me\"."],

    // Settings
    "settings.title": [.zh: "我的", .ja: "マイ", .en: "Me"],
    "settings.defaultUser": [.zh: "用户", .ja: "ユーザー", .en: "User"],
    "settings.localMode": [.zh: "本地模式", .ja: "ローカルモード", .en: "Local mode"],
    "settings.serviceMode": [.zh: "服务模式", .ja: "サービスモード", .en: "Service mode"],
    "settings.cloudAnalysis": [.zh: "云端分析", .ja: "クラウド分析", .en: "Cloud analysis"],
    "settings.localOnly": [.zh: "仅本机", .ja: "端末のみ", .en: "Device only"],
    "settings.cloudService": [.zh: "云服务", .ja: "クラウドサービス", .en: "Cloud service"],
    "settings.plan": [.zh: "套餐", .ja: "プラン", .en: "Plan"],
    "settings.aiUsage": [.zh: "AI 用量", .ja: "AI使用量", .en: "AI usage"],
    "settings.serverAddress": [.zh: "服务器地址", .ja: "サーバーアドレス", .en: "Server address"],
    "settings.about": [.zh: "关于", .ja: "情報", .en: "About"],
    "settings.version": [.zh: "版本", .ja: "バージョン", .en: "Version"],
    "settings.logout": [.zh: "退出登录", .ja: "ログアウト", .en: "Sign out"],
    "settings.exitLocal": [.zh: "退出本地模式", .ja: "ローカルモードを終了", .en: "Exit local mode"],
    "settings.confirmExit": [.zh: "确认退出？", .ja: "終了しますか？", .en: "Confirm exit?"],
    "settings.exit": [.zh: "退出", .ja: "終了", .en: "Exit"],
    "settings.exit.localMsg": [.zh: "本地录音仍保留在本机。", .ja: "ローカル録音は端末内に残ります。", .en: "Local recordings remain on this device."],
    "settings.exit.cloudMsg": [.zh: "退出后需要重新登录。", .ja: "終了後は再ログインが必要です。", .en: "You'll need to sign in again after exiting."],
    "settings.language": [.zh: "语言 / Language", .ja: "言語 / Language", .en: "Language"],
    "plan.free": [.zh: "免费版", .ja: "無料版", .en: "Free"],
    "plan.pro": [.zh: "专业版", .ja: "プロ版", .en: "Pro"],
    "plan.enterprise": [.zh: "企业版", .ja: "エンタープライズ版", .en: "Enterprise"],
    "settings.scene": [.zh: "分析场景", .ja: "分析シーン", .en: "Analysis Scene"],
    "settings.sceneHint": [
        .zh: "决定 AI 分析的侧重点。新录音按此场景分析。",
        .ja: "AI 分析の重点を決めます。新しい録音はこのシーンで分析されます。",
        .en: "Sets what the AI focuses on. New recordings use this scene.",
    ],
    "scene.general": [.zh: "通用", .ja: "汎用", .en: "General"],
    "scene.sales": [.zh: "销售/客户跟进", .ja: "営業/顧客フォロー", .en: "Sales / CRM"],
    "scene.meeting": [.zh: "会议纪要", .ja: "会議議事録", .en: "Meeting Minutes"],
    "scene.schedule": [.zh: "行程秘书", .ja: "スケジュール秘書", .en: "Schedule"],

    // Legal
    "legal.privacy": [.zh: "隐私政策", .ja: "プライバシーポリシー", .en: "Privacy Policy"],
    "legal.terms": [.zh: "服务条款", .ja: "利用規約", .en: "Terms of Service"],
    "legal.loadFailed": [.zh: "加载失败", .ja: "読み込みに失敗", .en: "Failed to load"],

    // Local user
    "app.localUser": [.zh: "本地用户", .ja: "ローカルユーザー", .en: "Local user"],

    // Speech recognition (voice questions)
    "speech.err.speechPermission": [.zh: "请在设置中允许语音识别", .ja: "設定で音声認識を許可してください", .en: "Please allow speech recognition in Settings"],
    "speech.err.micPermission": [.zh: "请在设置中允许麦克风", .ja: "設定でマイクを許可してください", .en: "Please allow microphone access in Settings"],
    "speech.err.unavailable": [.zh: "语音识别暂不可用", .ja: "音声認識は現在利用できません", .en: "Speech recognition is currently unavailable"],
    "speech.err.micUnavailable": [.zh: "麦克风不可用", .ja: "マイクが使用できません", .en: "Microphone unavailable"],
    "speech.err.startFailed": [.zh: "无法开始录音", .ja: "録音を開始できません", .en: "Couldn't start recording"],

    // Shared summary text
    "share.summary": [.zh: "摘要：", .ja: "要約：", .en: "Summary: "],
    "share.keyPoints": [.zh: "要点：", .ja: "要点：", .en: "Key points:"],
    "share.todos": [.zh: "待办：", .ja: "ToDo：", .en: "Action items:"],
]
