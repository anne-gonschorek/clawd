// Clawd, a tiny pixel desktop pet. One file, AppKit only, ~8 fps.
// Messages: write text to ~/.claude-pet/inbox and Clawd will say it. Optional prefix: "nap:", "cheer:",
// "perch:" (climb onto the check-in widget and wait) or "lap:" (victory lap + confetti).
// Also: a break reminder (one bubble, then Clawd wilts until you click it), a separate water reminder (one bubble, no wilting), quiet in meetings, streak gear and a coffee on low-energy runs (read from ~/.checkin/log.jsonl),
// and a house to send Clawd home to (right-click > Where's Clawd), with a postbox beside it that opens the day postcards album.
import Cocoa
import CoreWLAN
import WebKit

let S: CGFloat = 4                     // screen pixels per sprite pixel
let W: CGFloat = 200, H: CGFloat = 140 // window size; sprite sits bottom-centre
let inbox = NSHomeDirectory() + "/.claude-pet/inbox"
let colors: [Character: NSColor] = [
    "O": NSColor(srgbRed: 0.85, green: 0.47, blue: 0.34, alpha: 1), // claude orange
    "K": NSColor(srgbRed: 0.16, green: 0.12, blue: 0.10, alpha: 1),
    "P": NSColor(srgbRed: 1.00, green: 0.62, blue: 0.66, alpha: 1),
    // the house, props and friends
    "G": NSColor(srgbRed: 0.53, green: 0.55, blue: 0.56, alpha: 1), // grey
    "B": NSColor(srgbRed: 0.94, green: 0.90, blue: 0.78, alpha: 1), // cream
    "D": NSColor(srgbRed: 0.33, green: 0.34, blue: 0.36, alpha: 1), // dark grey
    "L": NSColor(srgbRed: 0.42, green: 0.58, blue: 0.82, alpha: 1), // blue
    "l": NSColor(srgbRed: 0.80, green: 0.88, blue: 0.97, alpha: 1),
    "A": NSColor(srgbRed: 0.55, green: 0.33, blue: 0.15, alpha: 1), // brown
    "S": NSColor(srgbRed: 0.07, green: 0.07, blue: 0.08, alpha: 1), // dust bunnies
    "W": NSColor.white,
    "C": NSColor(srgbRed: 1.00, green: 0.82, blue: 0.30, alpha: 1), // star sweet, gold
    "Y": NSColor(srgbRed: 0.95, green: 0.68, blue: 0.25, alpha: 1), // amber
    "T": NSColor(srgbRed: 0.62, green: 0.38, blue: 0.14, alpha: 1),
    // streak gear
    "R": NSColor(srgbRed: 0.84, green: 0.22, blue: 0.20, alpha: 1), // bandana, flag
    "N": NSColor(srgbRed: 0.20, green: 0.27, blue: 0.45, alpha: 1), // backpack
    // supply-drop stickers
    "g": NSColor(srgbRed: 0.33, green: 0.62, blue: 0.27, alpha: 1), // leaf
    "F": NSColor(srgbRed: 0.98, green: 0.80, blue: 0.86, alpha: 1), // petals
    "M": NSColor(srgbRed: 0.58, green: 0.09, blue: 0.21, alpha: 1), // maroon pennant
    "k": NSColor(srgbRed: 0.80, green: 0.70, blue: 0.47, alpha: 1), // explorer hat
]

// MARK: sprite (16 x 10)
let top = "..OOOOOOOOOOOO.."
func eyes(_ mood: String, look: Int) -> [String] {
    switch mood {
    case "closed": return [top, "..OKKOOOOOOKKO.."]
    case "happy":  return ["..OOKOOOOOOKOO..", "..OKOKOOOOKOKO.."]
    case "wide":   return ["..OKKOOOOOOKKO..", "..OKKOOOOOOKKO.."] // the sweet's coming
    case "dizzy1": return ["..OKOKOOOOKOKO..", "..OOKOOOOOOKOO.."] // too many clicks: eyes going round
    case "dizzy2": return ["..OOKOOOOOOKOO..", "..OKOKOOOOKOKO.."]
    default:
        let r = look < 0 ? "..OKOOOOOOKOOO.." : look > 0 ? "..OOOKOOOOOOKO.." : "..OOKOOOOOOKOO.."
        return [r, r]
    }
}
func sprite(_ mood: String, look: Int = 0, legs: Int = 0, blush: Bool = false) -> [String] {
    let arms = blush ? "OOOPOOOOOOOOPOOO" : "OOOOOOOOOOOOOOOO"
    let l = legs == 0 ? ["...O.O....O.O...", "...O.O....O.O..."]
          : legs == 1 ? ["...O.O....O.O...", "..O...O..O...O.."]
          :             ["..OOOOOOOOOOOO..", "................"] // tucked in for sleep
    return [top, top] + eyes(mood, look: look) + [arms, "OOOOOOOOOOOOOOOO", top, top] + l
}
let heart = [".P.P.", "PPPPP", ".PPP.", "..P.."]
// Sweet growth (Clawd's workshop, round 1): each to-do ticked drops a star sweet; Clawd grows a size at 3, 6 and 10 wins,
// keeps pink cheeks from 6, wears a sweet as a crown from 10, and naps off the sugar from 13. Back to normal next morning.
let starSweet = [".C.", "CWC", ".C."]
let crown = [".......C........", "......CWC.......", ".......C........"]
func sweetSize(_ ate: Int) -> CGFloat { S + CGFloat([3, 6, 10].filter { ate >= $0 }.count) }
let sugarNap = 13

// MARK: costumes (streak gear, stickers and medals, worn over any pose)
// map recolours the base sprite; overlay rows: "." keep, "_" clear, anything else paints that pixel.
struct Costume { let map: [Character: Character]; let overlay: [String]; let lines: [String] }
func dress(_ rows: [String], _ c: Costume) -> [String] {
    rows.enumerated().map { j, row in
        let o = j < c.overlay.count ? Array(c.overlay[j]) : []
        return String(row.enumerated().map { i, ch -> Character in
            let v = i < o.count ? o[i] : "."
            return v == "_" ? "." : v != "." ? v : c.map[ch] ?? ch
        })
    }
}

// MARK: streak gear (one piece per 7-day check-in streak), worn under any costume
let bandana = Costume(map: [:], overlay: ["", "..RRRRRRRRRRRRRR", "..............R."], lines: [])
let backpack = Costume(map: [:], overlay: ["", "", "", "", "...N........N...", "...N........N...", "NN..............", "NN.............."], lines: [])
let flag = Costume(map: [:], overlay: ["............CCCD", "............CCCD", "..............CD", "...............D", "...............D", "...............D", "...............D"], lines: [])
let scruffy = Costume(map: [:], overlay: ["...K...K..K..K..", "", "", "", "", "", ".....D....D....."], lines: [])
let coffee = Costume(map: [:], overlay: ["", "", "", "", "", "", "..............TT", "..............WW", "..............WW"], lines: [])
// A check-in is missing: Clawd holds up a clipboard with two empty boxes, a "?" floating over its head.
let clipboard = Costume(map: [:], overlay: ["", "", "", ".......TT.......", ".....WWWWWW.....", ".....WlWKKW.....", ".....WWWWWW.....", ".....WlWKKW.....", ".....WWWWWW....."], lines: [])
let question = [".......KKK......", "......K...K.....", "..........K.....", ".........K......", "........K.......", "................", "........K.......", "................"]
func stretchRows(_ up: Bool) -> [String] { // after a long run of meetings: arms up, big yawn, sparkles
    up ? ["O.OOOOOOOOOOOO.O", "O.OOOOOOOOOOOO.O", ".OOOOOOOOOOOOOO.", "..OKKOOOOOOKKO..", "..OOOOOKKOOOOO..", "..OOOOOKKOOOOO..", top, top,
          "...O.O....O.O...", "...O.O....O.O..."] : sprite("closed")
}
let sparkle = ["C..............C", ".C............C."]
// The click deck (Clawd's workshop, round 2): lines dealt in a shuffled order, never the same one twice running; a streak unlocks more.
let clickLines = ["boop!", "hi!", "pet pet pet", "*happy beep*", "you're doing great", "i was just thinking about you", "that tickles", "*wiggles*",
    "i'm small but i'm here", "i believe in you", "you clicked! best part of my day", "*pretends to be busy*", "i guarded the desktop. nothing happened",
    "found a crumb. it's mine now", "beep boop, all systems cosy", "you're my favourite human", "*hums a little tune*", "i'd high-five you but: tiny arms",
    "the dust bunnies say hi", "snack break?", "i've decided today is a good day", "plotting my next nap", "you look like you're on a mission",
    "*does a tiny spin*", "just checking you're real", "tell me a secret. i won't remember it"]
let streakLines = [(7, "seven days in a row. we're a team now"), (14, "two weeks! i'm telling the dust bunnies"), (21, "three weeks. i planted a flag")]
let note = ["..CC", "..C.", "CCC.", "CC.."] // a music note for the tiny dance
func deal(_ deck: inout [String], last: String, pool: [String]) -> String {
    if deck.isEmpty { deck = pool.shuffled(); if deck.count > 1 && deck.last == last { deck.swapAt(0, deck.count - 1) } } // no repeat across a reshuffle
    return deck.removeLast()
}
// Wilting while a break is overdue: 1 arms hang and eyes look down, 2 sleepy lids, a flat mouth and a sweat drop,
// 3 sits down under a little rain cloud.
func wilted(_ stage: Int, blink: Bool) -> [String] {
    var r = sprite(blink || stage >= 2 ? "closed" : "open", legs: stage >= 3 ? 2 : 0)
    if stage == 1 && !blink { r[2] = top; r[3] = "..OOKOOOOOOKOO.." }
    r[4] = stage >= 2 ? "..OOOOOKKOOOOO.." : "..OOOOOOOOOOOO.."; r[6] = "OOOOOOOOOOOOOOOO"
    if stage == 2 { r[1] = "..OOOOOOOOOOOl.."; r[2] = "..OOOOOOOOOOOl.." }
    return r
}
let sigh = ["......K.K.K.....", "................"] // stage 1: "..."
// MARK: coworker Clawd: where you are (Wi-Fi) changes what Clawd does, not what it wears.
// Scenes return Clawd's rows plus a prop drawn in front of it, standing on the ground (7 rows = sprite rows 3 to 9).
let deskTop = ["", ".......DDDDDDDD.......", ".......DDDCCDDD....LL.", ".......DDDDDDDD....LLL", "TTTTTTTTTTTTTTTTTTTTTT", ".T..................T.", ".T..................T."]
func deskScene(typing: Bool, nodding: Bool, t: Int) -> ([String], [String]) { // office: its own laptop; types when you type, dozes in meetings
    var r = sprite(nodding ? "closed" : "open")
    if typing && !nodding {
        r[2] = top; r[3] = "..OOKOOOOOOKOO.." // eyes down at the screen
        let a = (t / 2) % 2 == 0
        r[4] = a ? "OOOOOOOOOOOOOO.." : "..OOOOOOOOOOOOOO"; r[5] = a ? "..OOOOOOOOOOOOOO" : "OOOOOOOOOOOOOO.."
    }
    var prop = deskTop; prop[0] = (t / 4) % 2 == 0 ? "....................l." : "...................l.." // coffee steam
    return (r, prop)
}
func cafeScene(t: Int, blink: Bool) -> ([String], [String]) { // somewhere new: a drink at a little table, people-watching
    let look = [0, -1, 0, 1][(t / 24) % 4], sip = (t / 8) % 12 == 0
    let steam = (t / 4) % 2 == 0 ? ["....l...", "...l...."] : ["...l....", "....l..."]
    return (sprite(blink || sip ? "closed" : "open", look: look), steam + ["...PP...", "...PPP..", "TTTTTTTT", "...TT...", "..TTTT.."])
}
let hammock = ["T....................T", "Tkk................kkT", "T..kk............kk..T", "T...kkWkkWkkWkkWkk...T", "T....kkWkkWkkWkkk....T", "T......kkkkkkkk......T", "T....................T"]

// MARK: souvenirs: every Friday from 17:00 Clawd brings back one for each tracked expedition you moved that week
// (its last_touched in ~/.checkin/projects.json falls in that week), matched to its area. Closing one out
// (status "done") earns a summit flag. They hang on a line over the house; hover the house for what they're for.
let souvenirArt: [(name: String, art: [String])] = [
    ("a gold coin", ["CCC", "CYC", "CCC"]), ("a red crystal", [".R.", "RPR", ".R."]), ("a maroon pennant", ["MMM", "MM.", "M.."]),
    ("a heart", ["P.P", "PPP", ".P."]), ("a summit flag", ["DCC", "DCC", "D.."]),
]
func souvenirKind(_ area: String) -> Int { area.unicodeScalars.reduce(0) { $0 + Int($1.value) } % 4 } // ponytail: one souvenir per area name, whatever your areas are called; two areas can share one
func souvenirs() -> [[String: String]] { UserDefaults.standard.array(forKey: "expeditionSouvenirs") as? [[String: String]] ?? [] }
func expeditions() -> [[String: Any]] {
    (try? JSONSerialization.jsonObject(with: FileManager.default.contents(atPath: NSHomeDirectory() + "/.checkin/projects.json") ?? Data())) as? [[String: Any]] ?? []
}
let ymdFormat: DateFormatter = { let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; return f }()
// The Monday (yyyy-MM-dd) of the week whose Friday 17:00 passed most recently.
func haulWeek(now: Date = Date()) -> String {
    let c = Calendar.current
    let fri = c.nextDate(after: now, matching: DateComponents(hour: 17, minute: 0, weekday: 6), matchingPolicy: .nextTime, direction: .backward)!
    return ymdFormat.string(from: c.date(byAdding: .day, value: -4, to: c.startOfDay(for: fri))!)
}
// New souvenirs since the last check: the Friday haul (once a week) and summit flags. Returns a bubble line, or nil.
func collectSouvenirs(now: Date = Date()) -> String? {
    let ud = UserDefaults.standard, week = haulWeek(now: now), projects = expeditions()
    var all = souvenirs(), line: String?
    let short = { (p: [String: Any]) in String((p["name"] as? String ?? "").lowercased().prefix(22)) }
    if let last = ud.string(forKey: "haulWeek"), last != week { // the first run only sets a baseline: no back-filled weeks
        let end = ymdFormat.string(from: Calendar.current.date(byAdding: .day, value: 7, to: ymdFormat.date(from: week)!)!)
        let moved = projects.filter { let d = $0["last_touched"] as? String ?? ""; return $0["status"] as? String == "tracked" && d >= week && d < end }
        for p in moved { all.append(["kind": String(souvenirKind(p["area"] as? String ?? "")), "label": short(p), "week": week]) }
        if !moved.isEmpty { line = "friday haul: \(moved.count) souvenir\(moved.count == 1 ? "" : "s") for the line" }
    }
    ud.set(week, forKey: "haulWeek")
    for p in projects where p["status"] as? String == "done" {
        let id = p["id"] as? String ?? ""
        if !id.isEmpty && !all.contains(where: { $0["flag"] == id }) {
            all.append(["kind": "4", "label": short(p), "flag": id, "week": p["closed"] as? String ?? ymdFormat.string(from: now)])
            line = "summit! \(short(p)) is done. flag's on the line"
        }
    }
    ud.set(all, forKey: "expeditionSouvenirs")
    return line
}
func souvenirNote() -> String {
    let all = souvenirs()
    if all.isEmpty { return "no souvenirs yet.\nevery friday i bring one back\nfor each expedition you moved." }
    let pretty = { (w: String) in ymdFormat.date(from: w).map { d -> String in let f = DateFormatter(); f.dateFormat = "d MMM"; return f.string(from: d).lowercased() } ?? w }
    let two = { (l: String) in l.split(separator: " ").prefix(2).joined(separator: " ") } // "portfolio site redesign" -> "portfolio site"
    var out = ["souvenirs (\(all.count))"]
    out += all.reversed().filter { $0["flag"] != nil }.prefix(2).map { "summit: \(two($0["label"] ?? "")), \(pretty($0["week"] ?? ""))" }
    if let w = all.last(where: { $0["flag"] == nil })?["week"] { // the latest Friday haul only, so the note fits over the house
        let names = all.filter { $0["week"] == w && $0["flag"] == nil }.map { two($0["label"] ?? "") }
        out.append("week of \(pretty(w)): " + names.prefix(5).joined(separator: ", ") + (names.count > 5 ? " +\(names.count - 5) more" : ""))
    }
    return out.joined(separator: "\n")
}

// 4 breaks logged in a day: a gold medal on a blue ribbon, worn until midnight over any scene or costume.
let medal = Costume(map: [:], overlay: ["", "", "", "", "", "......L..L......", ".......CC.......", ".......YC......."], lines: [])
let medalOnHammock = Costume(map: [:], overlay: ["", "", "..........CC", "..........YC"], lines: []) // in front of the net
func breaksToday() -> Int { // breaks you logged today (clicks on the reminder or wilting Clawd, or the menu)
    let ud = UserDefaults.standard
    return ud.string(forKey: "breakDay") == ymdFormat.string(from: Date()) ? ud.integer(forKey: "breaksToday") : 0
}
let rainCloud = ["......GGGG......", "....GGGGGGGG....", "......l..l......", ".....l..l......."]
let house = ["......TTTT..DD..", "....TTTTTTTTDD..", "..TTTTTTTTTTTT..", "TTTTTTTTTTTTTTTT", ".BBBBBBBBBBBBBB.",
             ".BOKOBBBBBKKKBB.", ".BOOOBBBBBKKKBB.", ".BBBBBBBBBKKCBB.", ".BBBBBBBBBKKKBB.", ".BBBBBBBBBKKKBB."]

// MARK: power-ups from today: muscles for wins, a big brain for lots of finished chats,
// low battery on a low-energy morning, and a sprout on Clawd's head that grows with the streak.
let buff = Costume(map: [:], overlay: ["O..............O", "OO............OO", ".O............O."], lines: [])        // flexing
let buffBig = Costume(map: [:], overlay: ["OO............OO", "OOYYYYYYYYYYYYOO", "OO............OO", ".O............O."], lines: []) // + headband
let brain = ["....PPPPPPPP....", "..PPPDPPPPDPPP..", "..PPPPPPDPPPPP.."]
let nightcap = [".......NNN......", ".....NNNNNNN....", "...NNNNNNNNNNN..", "..NNNNNNNNNNNNWW"] // Monday's first check-in
let battery = ["............WWWW", "............WR.WW", "............WWWW"]
func sprout(_ streak: Int) -> [String] {
    streak >= 21 ? [".....ggggg......", "....ggggggg.....", ".....ggggg......", ".......T........", ".......T........"]
    : streak >= 14 ? ["......FFF.......", "......FCF.......", "......FFF.......", ".......g........", "......gg........"]
    : streak >= 7 ? [".....gg...gg....", "......gg.gg.....", ".......g........", ".......g........"]
    : streak >= 1 ? ["......g.g.......", ".......g........"] : []
}
// Wins ticked today (widget's wins.jsonl + missions done) and this morning's check-in energy.
func todayStats() -> (wins: Int, amEnergy: Int?, slots: Set<String>) {
    let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; let today = f.string(from: Date())
    let lines = { (p: String) in ((try? String(contentsOfFile: NSHomeDirectory() + p, encoding: .utf8)) ?? "").split(separator: "\n")
        .compactMap { (try? JSONSerialization.jsonObject(with: Data($0.utf8))) as? [String: Any] }.filter { $0["date"] as? String == today } }
    let log = lines("/.checkin/log.jsonl")
    let wins = lines("/.checkin/wins.jsonl").count + log.filter { $0["mission_done"] as? String == "done" }.count
    return (wins, log.first { $0["slot"] as? String == "am" }?["energy"] as? Int, Set(log.compactMap { $0["slot"] as? String }))
}

// Today's check-ins, oldest first (rain on the house and the wishing star read them).
func todayRows() -> [[String: Any]] {
    let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; let today = f.string(from: Date())
    return ((try? String(contentsOfFile: NSHomeDirectory() + "/.checkin/log.jsonl", encoding: .utf8)) ?? "").split(separator: "\n")
        .compactMap { (try? JSONSerialization.jsonObject(with: Data($0.utf8))) as? [String: Any] }.filter { $0["date"] as? String == today }
}
// The wishing star stays on the chimney for the night it fell: up to 12 h, and only after dark (20:00 to 06:00).
func wishing(_ now: Date) -> Bool {
    guard let at = UserDefaults.standard.object(forKey: "wishAt") as? Date, now.timeIntervalSince(at) < 12 * 3600 else { return false }
    let h = Calendar.current.component(.hour, from: now); return h >= 20 || h < 6
}

// MARK: supply-drop stickers (the widget's daily crate can contain one; worn until midnight)
let stickers: [String: Costume] = [
    "sunglasses": Costume(map: [:], overlay: ["", "", "..KKKKK..KKKKK..", "...KKK....KKK..."], lines: []),
    "flower crown": Costume(map: [:], overlay: ["..F.C.F.C.F.C.F."], lines: []),
    "leaf umbrella": Costume(map: [:], overlay: ["............ggg.", "...........ggggg", "..............D.", "..............D.", "..............D."], lines: []),
    "bow tie": Costume(map: [:], overlay: ["", "", "", "", "", "....RR...RR.....", "....RRRTRRR.....", "....RR...RR....."], lines: []),
]
func todaysSticker() -> Costume? { // ~/.checkin/drop.json, written when you open the crate
    guard let d = FileManager.default.contents(atPath: NSHomeDirectory() + "/.checkin/drop.json"),
          let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any], o["kind"] as? String == "sticker" else { return nil }
    let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"
    return o["date"] as? String == f.string(from: Date()) ? stickers[o["text"] as? String ?? ""] : nil
}
// Clawd's diary (~/.checkin/diary.json, one line a day written by the widget), newest first.
func diaryPages() -> String? {
    guard let d = FileManager.default.contents(atPath: NSHomeDirectory() + "/.checkin/diary.json"),
          let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: String], !o.isEmpty else { return nil }
    return o.keys.sorted().reversed().prefix(2).map { "\($0.suffix(5).replacingOccurrences(of: "-", with: "/"))  \(o[$0]!)" }.joined(separator: "\n\n")
}

// Water and break reminders run on the wall clock, not timer ticks (macOS slows the timer down) and not
// "minutes of typing" (calls have none). Due once the interval has passed and you've touched the laptop in
// the last minute, so a call only delays a reminder until you're back at the keyboard.
func reminderDue(_ last: Date, every mins: Int, now: Date = Date(), idle: Double) -> Bool {
    mins > 0 && now.timeIntervalSince(last) >= Double(mins) * 60 && idle < 60
}
// While a break is overdue Clawd wilts instead of nagging: slumps, then droops its eyes, then sits down.
func wiltStage(overdue secs: Double) -> Int { secs <= 0 ? 0 : secs < 600 ? 1 : secs < 1500 ? 2 : 3 }
// Water runs on its own clock: one bubble when due, never in a meeting and never over a break bubble or the wilt.
func waterAskDue(_ last: Date, every mins: Int, now: Date = Date(), idle: Double, meeting: Bool, breakShowing: Bool) -> Bool {
    !meeting && !breakShowing && reminderDue(last, every: mins, now: now, idle: idle)
}
// Logging one never resets the other: (water, break) clocks after logging "water" or "break".
func loggedClocks(_ what: String, water: Date, brk: Date, now: Date = Date()) -> (Date, Date) {
    what == "water" ? (now, brk) : (water, now)
}
// Today's meetings from the check-in widget (~/.claude-pet/meetings.json, minutes since midnight). Clawd keeps quiet in them.
func inMeeting(_ busy: [[Int]], at mins: Int) -> Bool { busy.contains { $0.count == 2 && $0[0] <= mins && mins < $0[1] } }
func todaysMeetings() -> [[Int]] {
    guard let d = FileManager.default.contents(atPath: NSHomeDirectory() + "/.claude-pet/meetings.json"),
          let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] else { return [] }
    let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"
    return o["date"] as? String == f.string(from: Date()) ? o["busy"] as? [[Int]] ?? [] : []
}

// A stored time from hours ago (an overnight restart) shouldn't fire a reminder the moment Clawd launches.
func freshStamp(_ key: String) -> Date {
    let d = UserDefaults.standard.object(forKey: key) as? Date ?? .distantPast
    return Date().timeIntervalSince(d) > 3 * 3600 ? Date() : d
}

// What the check-in widget's log says about you: streak, a missed day, a run of low energy.
let logPath = ProcessInfo.processInfo.environment["CHECKIN_LOG"] ?? NSHomeDirectory() + "/.checkin/log.jsonl"
// No check-in log yet = no check-in widget: Clawd skips the clipboard and the evening check-in nudge.
func usesWidget() -> Bool { FileManager.default.fileExists(atPath: logPath) }
struct LogMood { var streak = 0, scruffy = false, lowRun = false }
func readLog(today: Date = Date()) -> LogMood {
    var energy: [String: [Int]] = [:]
    for line in ((try? String(contentsOfFile: logPath, encoding: .utf8)) ?? "").split(separator: "\n") {
        guard let o = (try? JSONSerialization.jsonObject(with: Data(line.utf8))) as? [String: Any], let d = o["date"] as? String else { continue }
        energy[d, default: []] += [o["energy"] as? Int].compactMap { $0 }
    }
    let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"
    let day = { (n: Int) in f.string(from: Calendar.current.date(byAdding: .day, value: -n, to: today)!) }
    // Weekdays only (Anne, 30 Oct): Saturdays and Sundays neither count nor break the streak. Same rule as the widget's streak().
    let wkend = { (n: Int) in Calendar.current.isDateInWeekend(Calendar.current.date(byAdding: .day, value: -n, to: today)!) }
    var m = LogMood(), n = energy[day(0)] == nil ? 1 : 0 // today not logged yet doesn't break the streak
    while wkend(n) || energy[day(n)] != nil { if !wkend(n) { m.streak += 1 }; n += 1 }
    let wd = (1...7).filter { !wkend($0) } // the last weekdays before today, nearest first
    m.scruffy = energy[day(0)] == nil && energy[day(wd[0])] == nil && energy[day(wd[1])] != nil // missed the last weekday, not back yet
    let recent = energy.keys.sorted().suffix(3).filter { $0 >= day(4) } // last 3 logged days, all within 5 days
    m.lowRun = recent.count == 3 && recent.allSatisfy { d in let e = energy[d]!; return !e.isEmpty && e.reduce(0, +) * 2 <= e.count * 4 } // average <= 2
    return m
}

// MARK: phone portrait: a still Clawd for the phone widget (checkin-widget/Clawd.js), in Scriptable's iCloud folder.
let phoneDir = NSHomeDirectory() + "/Library/Mobile Documents/iCloud~dk~simonbs~Scriptable/Documents/clawd"
func portrait(_ rows: [String], scale s: Int = 9) -> Data? { // 9: 48 pt wide at the iPhone 13's 3x, so pixels stay crisp
    let w = 16 * s, h = rows.count * s
    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8, samplesPerPixel: 4,
                                     hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    for (j, row) in rows.enumerated() {
        for (i, c) in row.enumerated() {
            guard let col = colors[c] else { continue }
            col.setFill(); NSRect(x: i * s, y: h - (j + 1) * s, width: s, height: s).fill() // bitmap y runs upwards
        }
    }
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}

// MARK: view
final class AskPanel: NSPanel { override var canBecomeKey: Bool { true } } // takes typing without pulling the whole app forward
final class FirstMouseButton: NSButton { override func acceptsFirstMouse(for e: NSEvent?) -> Bool { true } } // the first click counts
let prepQuestions = ["what would an ideal outcome look like?", "what can you do to get there?"]
// The heads-up note: cream paper, ink border, like Clawd's diary. Laid out top-down: the meeting (up to two lines) with "1 of 2" beside it,
// the question, the answer box straight under it, then the keys. layoutNote resizes it when the question changes.
final class NotePaper: NSView {
    override var isFlipped: Bool { true }
    override func draw(_ r: NSRect) {
        let b = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 3, yRadius: 3)
        NSColor(srgbRed: 1, green: 0.97, blue: 0.88, alpha: 1).setFill(); b.fill(); noteInk.setStroke(); b.lineWidth = 1.5; b.stroke()
    }
}
let noteInk = NSColor(srgbRed: 0.17, green: 0.17, blue: 0.16, alpha: 1), noteGrey = NSColor(srgbRed: 0.37, green: 0.37, blue: 0.35, alpha: 1), noteW: CGFloat = 260
func prepNote(header: String, question: String, step: Int = 1) -> (NSView, NSTextField, NSTextField) {
    let v = NotePaper(frame: NSRect(x: 0, y: 0, width: noteW, height: 140))
    let mono = { (w: NSFont.Weight, sz: CGFloat) in NSFont.monospacedSystemFont(ofSize: sz, weight: w) }
    let h = NSTextField(wrappingLabelWithString: header); h.font = mono(.regular, 11); h.textColor = noteGrey; h.maximumNumberOfLines = 2; h.identifier = .init("h")
    let n = NSTextField(labelWithString: "\(step) of 2"); n.font = mono(.regular, 10); n.textColor = noteGrey; n.alignment = .right; n.identifier = .init("n")
    let q = NSTextField(wrappingLabelWithString: question); q.font = mono(.semibold, 11); q.textColor = noteInk; q.identifier = .init("q")
    let box = NSBox(); box.boxType = .custom; box.fillColor = .white; box.borderColor = noteInk; box.borderWidth = 1; box.cornerRadius = 2; box.identifier = .init("box")
    let f = NSTextField(); f.font = mono(.regular, 11); f.textColor = noteInk; f.isBordered = false; f.drawsBackground = false; f.focusRingType = .none; f.identifier = .init("f")
    f.placeholderAttributedString = NSAttributedString(string: "click to type", attributes: [.font: mono(.regular, 11), .foregroundColor: NSColor(srgbRed: 0.68, green: 0.67, blue: 0.64, alpha: 1)])
    let hint = NSTextField(labelWithString: "return: next · esc: skip"); hint.font = mono(.regular, 10); hint.textColor = noteGrey; hint.identifier = .init("hint")
    [h, n, q, box, f, hint].forEach { v.addSubview($0) }
    layoutNote(v)
    return (v, q, f)
}
func layoutNote(_ v: NSView) {
    func sub(_ id: String) -> NSView { v.subviews.first { $0.identifier?.rawValue == id }! }
    func fit(_ l: NSView, _ w: CGFloat) -> CGFloat { ceil((l as! NSTextField).cell!.cellSize(forBounds: NSRect(x: 0, y: 0, width: w, height: 200)).height) }
    let hw = noteW - 20 - 48, hh = fit(sub("h"), hw), qh = fit(sub("q"), noteW - 20)
    sub("h").frame = NSRect(x: 10, y: 9, width: hw, height: hh); sub("n").frame = NSRect(x: noteW - 58, y: 10, width: 48, height: 14)
    sub("q").frame = NSRect(x: 10, y: 15 + hh, width: noteW - 20, height: qh)
    let by = 19 + hh + qh
    sub("box").frame = NSRect(x: 8, y: by, width: noteW - 16, height: 24); sub("f").frame = NSRect(x: 13, y: by + 4, width: noteW - 26, height: 16)
    sub("hint").frame = NSRect(x: 10, y: by + 30, width: noteW - 20, height: 14)
    v.setFrameSize(NSSize(width: noteW, height: by + 52))
}
extension Pet: NSTextFieldDelegate { // Esc in the heads-up note skips it (what's typed is kept)
    func control(_ c: NSControl, textView: NSTextView, doCommandBy sel: Selector) -> Bool {
        if sel == #selector(NSResponder.cancelOperation(_:)), c === prepField { prepClose(); return true }
        return false
    }
}
final class PetView: NSView {
    var rows = sprite("open"), bob: CGFloat = 0, bubble: String?, above: [String] = [] // above = power-ups over the head
    var zzz = -1, heartRise: CGFloat = -1
    var size = S, snack: CGFloat = -1 // Clawd's pixel size (grows with starSweet); snack = the falling sweet's y, -1 = none
    var soap: (x: CGFloat, y: CGFloat, r: Int)? // bubble break: a soap bubble's centre and radius in sprite pixels
    var wand = false, burst: (x: CGFloat, y: CGFloat, d: CGFloat)? // the soap wand at Clawd's mouth; the pop flying outwards
    var spin: CGFloat = 0 // turns Clawd round its middle (backflip, falling over)
    var dots: [(x: CGFloat, y: CGFloat, c: Character)] = [] // loose pixels for one frame: puffs, stars, notes
    var flyer: NSPoint? // the starSweet crown in flight after a sneeze, drawn at Clawd's size
    var prop: [String] = [], propX = 0 // a scene prop (desk, café table, hammock) in front of Clawd, propX cells from its left edge
    var shift: CGFloat = 0 // moves Clawd (and its bubble's tail) sideways in its window: a scene that needs room beside it
    var pals: [(x: CGFloat, y: CGFloat, rows: [String])] = [] // friends drawn at Clawd's size for one frame: the conga's dust bunnies
    var confetti: [(x: CGFloat, y: CGFloat, vx: CGFloat, vy: CGFloat, c: Character)] = []
    var diary: String? // shown instead of the bubble while you hover over Clawd
    var onClick: () -> Void = {}, onMenu: (NSEvent) -> Void = { _ in }, onDrag: (Bool) -> Void = { _ in }, onHover: (Bool) -> Void = { _ in }, onMove: (NSPoint) -> Void = { _ in }
    var onDrop: ([URL]) -> Void = { _ in }, onDoubleClick: () -> Void = {}, onHold: (Bool) -> Void = { _ in }
    private var holdItem: DispatchWorkItem?, doubleItem: DispatchWorkItem?, holding = false
    var scene: HouseState? // set while Clawd is at home: the house and its little world are drawn instead of Clawd
    private var grab = NSPoint.zero, moved = false
    var clickAt = NSPoint.zero // where the last click landed, in view points (flipped, like the pixel grid)

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for e: NSEvent?) -> Bool { true }
    override func updateTrackingAreas() { // hover over the sprite (bottom of the window) opens the diary
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: NSRect(x: (W - 16 * S) / 2, y: H - 12 * S, width: 16 * S, height: 12 * S),
                                       options: [.mouseEnteredAndExited, .activeAlways], owner: self))
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseMoved, .activeAlways], owner: self)) // hovering a chat sprite names its chat
    }
    override func mouseMoved(with e: NSEvent) { onMove(convert(e.locationInWindow, from: nil)) }
    override func mouseEntered(with e: NSEvent) { onHover(true) }
    override func mouseExited(with e: NSEvent) { onHover(false) }

    func pixels(_ rows: [String], x: CGFloat, y: CGFloat, s: CGFloat = S) {
        for (j, row) in rows.enumerated() {
            for (i, c) in row.enumerated() {
                guard let col = colors[c] else { continue }
                col.setFill()
                NSRect(x: x + CGFloat(i) * s, y: y + CGFloat(j) * s, width: s, height: s).fill()
            }
        }
    }

    override func draw(_ r: NSRect) {
        let z = prop.isEmpty ? size : S // scenes with a prop (desk, café, hammock) keep Clawd at its usual size so they line up
        let ox = (W - 16 * z) / 2 + shift, oy = H - 10 * z - bob
        if let sc = scene { drawHome(sc) }
        if snack >= 0 { pixels(starSweet, x: W / 2 - 1.5 * z, y: snack, s: z) }
        if wand { colors["l"]!.setFill(); NSRect(x: ox + 15 * z, y: oy + 5 * z, width: 2 * S, height: S).fill() }
        if let p = burst { colors["l"]!.setFill(); for (dx, dy) in [(p.d, 0.0), (-p.d, 0), (0, p.d), (0, -p.d)] { NSRect(x: p.x + dx, y: p.y + dy, width: S, height: S).fill() } }
        if let b = soap { // a ring of pale blue pixels with a white glint
            let r = CGFloat(b.r)
            for dx in -b.r - 1...b.r + 1 { for dy in -b.r - 1...b.r + 1 where abs(hypot(CGFloat(dx), CGFloat(dy)) - r) < 0.55 {
                colors["l"]!.withAlphaComponent(0.9).setFill(); NSRect(x: b.x + CGFloat(dx) * S, y: b.y + CGFloat(dy) * S, width: S, height: S).fill() } }
            NSColor.white.setFill(); NSRect(x: b.x - (r / 2).rounded() * S, y: b.y - (r / 2).rounded() * S, width: S, height: S).fill()
        }
        if spin != 0 { // rotate the sprite (and what's on its head) about its middle
            NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current?.shouldAntialias = false // crisp pixels, no seams when turned
            let tr = NSAffineTransform(); tr.translateX(by: W / 2 + shift, yBy: oy + 5 * z); tr.rotate(byRadians: spin); tr.translateX(by: -W / 2 - shift, yBy: -(oy + 5 * z)); tr.concat()
            pixels(rows, x: ox, y: oy, s: z); pixels(above, x: ox, y: oy - CGFloat(above.count) * z, s: z)
            NSGraphicsContext.restoreGraphicsState()
        } else { pixels(rows, x: ox, y: oy, s: z) }
        for p in pals { pixels(p.rows, x: p.x, y: p.y, s: z) }
        for d in dots where d.x >= 0 { colors[d.c]?.setFill(); NSRect(x: d.x, y: d.y, width: S, height: S).fill() }
        if let c = flyer { pixels(starSweet, x: c.x, y: c.y, s: z) }
        if !prop.isEmpty { pixels(prop, x: ox + CGFloat(propX) * S, y: H - CGFloat(prop.count) * S) }
        if spin == 0 { pixels(above, x: ox, y: oy - CGFloat(above.count) * z, s: z) }
        if heartRise >= 0 { pixels(heart, x: ox + 15 * z, y: oy - 4 * S - heartRise) }
        for p in confetti { colors[p.c]!.setFill(); NSRect(x: p.x, y: p.y, width: S, height: S).fill() }
        let ink = colors["K"]!
        if zzz >= 0 {
            let f = NSFont.monospacedSystemFont(ofSize: 11, weight: .bold)
            for k in 0..<2 {
                let p = CGFloat((zzz / 2 + k * 6) % 12)
                ("z" as NSString).draw(at: NSPoint(x: ox + 15 * z + p * 1.5, y: oy - 6 - p * 2.5),
                    withAttributes: [.font: f, .foregroundColor: ink.withAlphaComponent(1 - p / 12)])
            }
        }
        if let d = diary { // a little notebook page
            let a: [NSAttributedString.Key: Any] = [.font: NSFont.monospacedSystemFont(ofSize: 9.5, weight: .medium),
                                                    .foregroundColor: NSColor(srgbRed: 0.25, green: 0.2, blue: 0.16, alpha: 1)]
            let t = (d as NSString).boundingRect(with: NSSize(width: W - 24, height: 300), options: .usesLineFragmentOrigin, attributes: a)
            let box = NSRect(x: 4, y: max(1, oy - ceil(t.height) - 22), width: W - 8, height: ceil(t.height) + 16)
            NSColor(srgbRed: 1, green: 0.97, blue: 0.88, alpha: 1).setFill(); NSBezierPath(roundedRect: box, xRadius: 2, yRadius: 2).fill()
            NSColor(srgbRed: 0.85, green: 0.35, blue: 0.3, alpha: 0.6).setFill(); NSRect(x: box.minX + 10, y: box.minY, width: 1, height: box.height).fill() // margin line
            ink.setStroke(); let edge = NSBezierPath(roundedRect: box, xRadius: 2, yRadius: 2); edge.lineWidth = 1.5; edge.stroke()
            (d as NSString).draw(with: NSRect(x: box.minX + 14, y: box.minY + 8, width: W - 26, height: ceil(t.height) + 1), options: .usesLineFragmentOrigin, attributes: a)
        } else if let b = bubble {
            let a: [NSAttributedString.Key: Any] = [.font: NSFont.monospacedSystemFont(ofSize: 11, weight: .semibold),
                                                    .foregroundColor: ink]
            let t = (b as NSString).boundingRect(with: NSSize(width: W - 16, height: 200),
                                                 options: .usesLineFragmentOrigin, attributes: a)
            let bw = ceil(t.width) + 16, bh = ceil(t.height) + 10
            let box = NSRect(x: min(max(2, (W - bw) / 2 + shift), W - bw - 2), y: max(2, oy - CGFloat(above.count) * z - bh - 10), width: bw, height: bh)
            let p = NSBezierPath(roundedRect: box, xRadius: 3, yRadius: 3), tail = W / 2 + shift
            p.move(to: NSPoint(x: tail - 5, y: box.maxY)); p.line(to: NSPoint(x: tail, y: box.maxY + 7))
            p.line(to: NSPoint(x: tail + 5, y: box.maxY))
            NSColor.white.setFill(); p.fill(); ink.setStroke(); p.lineWidth = 2; p.stroke()
            (b as NSString).draw(with: NSRect(x: box.minX + 8, y: box.minY + 5, width: ceil(t.width) + 1, height: ceil(t.height) + 1),
                                 options: .usesLineFragmentOrigin, attributes: a)
        }
    }

    private var downAt = NSPoint.zero
    override func mouseDown(with e: NSEvent) {
        let o = window!.frame.origin, m = NSEvent.mouseLocation
        grab = NSPoint(x: m.x - o.x, y: m.y - o.y); downAt = m; moved = false
        holdItem?.cancel(); let h = DispatchWorkItem { [weak self] in guard let self, !self.moved else { return }; self.holding = true; self.onHold(true) }
        holdItem = h; DispatchQueue.main.asyncAfter(deadline: .now() + 0.7, execute: h) // press and hold: Clawd shows a note
    }
    override func mouseDragged(with e: NSEvent) {
        let m = NSEvent.mouseLocation
        if !moved && hypot(m.x - downAt.x, m.y - downAt.y) < 4 { return } // a trackpad click wobbles a pixel or two: still a click
        window!.setFrameOrigin(NSPoint(x: m.x - grab.x, y: m.y - grab.y))
        if !moved { moved = true; holdItem?.cancel(); onDrag(true) }
    }
    override func mouseUp(with e: NSEvent) {
        holdItem?.cancel()
        if holding { holding = false; onHold(false); return }
        if moved { onDrag(false); return }
        clickAt = convert(e.locationInWindow, from: nil)
        // A double-click asks Claude, but only once it's clear no third click follows: fast clicking is for Clawd.
        if e.clickCount == 2 { let d = DispatchWorkItem { [weak self] in self?.onDoubleClick() }; doubleItem = d; DispatchQueue.main.asyncAfter(deadline: .now() + NSEvent.doubleClickInterval, execute: d); return }
        if e.clickCount >= 3 { if doubleItem != nil { doubleItem?.cancel(); doubleItem = nil; onClick() } }
        onClick()
    }
    // Drop files on Clawd to file them (a copy goes to the place you pick; nothing is moved or deleted).
    override func draggingEntered(_ s: NSDraggingInfo) -> NSDragOperation { .copy }
    override func performDragOperation(_ s: NSDraggingInfo) -> Bool {
        let urls = s.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        if urls.isEmpty { return false }
        DispatchQueue.main.async { self.onDrop(urls) } // after the drag session ends, so the menu can show
        return true
    }
    override func rightMouseDown(with e: NSEvent) { onMenu(e) }
}

// MARK: brain
enum State { case idle, walk, sleep, happy, held, fall, perch, lap, bus, stretch, lounge, snack, soap, hop, flip, sneeze, dance, dizzy, topple, conga, hide, hill, lunch, plane, scarf, camp, pile, show }

final class Pet: NSObject, NSApplicationDelegate {
    let view = PetView(frame: NSRect(x: 0, y: 0, width: W, height: H))
    var win: NSPanel!
    var state = State.idle, t = 0, st = 0, dur = 30, dir = 1, vy: CGFloat = 0
    var blink = 0, bubbleTicks = 0, sleepTicks = 0, sleptAway = false
    var lastPet = Date(), lastWater = freshStamp("lastWater"), lastBreak = freshStamp("lastBreak")
    var diaryUntil = Date.distantPast, chatLink: URL? // the chat in the message being read
    var eventsList: [CalEvent] = [], prepDone = Set<String>(), prepEvent: CalEvent?, prepStep = 0, prepOutcome = "" // jobs: the meeting heads-up
    var prepPanel: AskPanel?, prepQ: NSTextField?, prepField: NSTextField?, nudgeUntil = Date.distantPast, flagUntil = Date.distantPast
    var hoverLink: String?, chats: [ChatSprite] = [], needsAt: [String: Date] = [:], chatSpots: [(NSRect, String)] = [] // round 6: a dust bunny per active chat
    var overdueSince: Date?, praiseOnReturn = false, snoozeUntil = Date.distantPast // overdue = break due, Clawd wilting
    // You tell Clawd: click the reminder (or right-click) to log water or a break. Nothing is assumed from idle time.
    var asking: String?, askUntil = Date.distantPast             // the reminder on show right now: "break" or "water"
    var nextBreakAsk = Date.distantPast, nextWaterAsk = Date.distantPast
    var checkedIn = Set<String>(), clipboardWait = false        // today's check-in slots; perched with the clipboard
    var meetingNow = false, souvenirItems = souvenirs().compactMap { Int($0["kind"] ?? "") }
    var pendingPlace = "", outTonight = Date.distantPast, wasEveIn = false
    var meetings: [[Int]] = [], busySince: Date?, lastBusy = Date.distantPast
    var perchAt = NSPoint.zero, busy: NSObjectProtocol?, animated = false
    var sticker = todaysSticker(), awayUntil: Date? // away = gone for the weekend (bus:)
    var mood = readLog(), atHome = false
    let places = Places() // where you are, refreshed every 30 s
    var place = ""
    let houseView = PetView(frame: NSRect(x: 0, y: 0, width: W, height: H)) // the always-on house: same size as Clawd's window
    var houseWin: NSPanel!
    var winsToday = 0, amEnergyToday: Int?, doneChats = Set<String>(), doneDay = ""
    var snacks = 0, snackBase: Int?, ate = 0, sugarDay = "" // sweets: catches waiting, last win count seen, catches shown today
    var soapPop: (CGFloat, CGFloat) = (0, 0)              // where the bubble was when it popped
    var quick = 0, lastClick = Date.distantPast, deck: [String] = [], lastLine = "", lastMoment = "", longRunEnded = Date.distantPast // the click deck
    var growFlash = 0                                      // sweet size-up: sparkle frames left
    var soapDay = "", soaps = 0                            // bubble breaks today (two at most, afternoons)
    var hopPts: [NSPoint] = [], hopLeg = 0, hopFrom = NSPoint.zero // clock hop: window origins on each digit
    var peekThenLap = false, peekTicks = 0                  // mission done: perch on the widget, a happy moment, then the lap
    var wishF = -1, rainy = false                           // the house: shooting-star frame; raining after a low-energy check-in
    var surprise: Surprise?, surpriseHover = false, surpriseClickUntil = Date.distantPast, surpriseNote: String?, surpriseLogged = Set<String>() // today's surprise
    var hasMedal = breaksToday() >= 4
    var brainUntil = Date.distantPast, nextLounge = Date() // the big brain is a 10-min moment; the hammock at most every 30 min
    var nightcapUntil = Date.distantPast
    // Round 3: the conga (tick times in the last 15 min; waiting for the next idle).
    var congaTicks: [Date] = [], congaWaiting: Date?, playing = false // congaWaiting = when the third tick landed // playing = a "play:" debug run, never saved as played
    // Rounds 4 and 5 (built 13 Nov): a house scene playing and the ones waiting their turn; the knitting (since when, in a meeting); moments waiting for an idle.
    var houseName = "", houseF = -1, houseQueue: [String] = [], housePlaying = false, houseParked = false
    var knitFrom: Date?, knitRows = 1, planeWaiting = false, hideWaiting = false
    var focusList: [[Int]] = [], campBlock: [Int]?, campFrom: Date?, pileWaiting = false, wasBusy = false, pileAt = Date.distantPast, pileN = 0, showWeek = (days: 0, todos: 0, wins: 0) // round 6
    var inMoment: Bool { [.conga, .hide, .hill, .lunch, .plane, .scarf, .camp, .pile, .show].contains(state) || houseF >= 0 } // nothing cuts these short; reminders and messages wait
    var saplingShown: Int { [21, 14, 7].first { $0 <= mood.streak } ?? 7 } // the sapling by the house grows with your streak: small, bigger at 14, a young tree at 21
    var momentFree: Bool { !meetingNow && overdueSince == nil && !(asking != nil && Date() < askUntil) && !inMoment } // and they never start over these
    var lowBattery: Bool { (amEnergyToday ?? 5) <= 2 }
    var breakMins = UserDefaults.standard.object(forKey: "breakMins") as? Int ?? 50
    var waterMins = UserDefaults.standard.object(forKey: "waterMins") as? Int ?? 45 // assumption: 45 min, Anne can change it
    var mode = UserDefaults.standard.string(forKey: "mode") ?? "out" // out | home | claude (out only while Claude is in front)

    func applicationDidFinishLaunching(_ n: Notification) {
        let vf = NSScreen.main!.visibleFrame
        win = NSPanel(contentRect: NSRect(x: vf.midX, y: vf.minY, width: W, height: H),
                      styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        win.isOpaque = false; win.backgroundColor = .clear; win.hasShadow = false
        win.level = .floating; win.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
        win.contentView = view; win.orderFrontRegardless()
        view.onClick = { [unowned self] in click() }
        view.onMove = { [unowned self] p in // hover a chat sprite: Clawd says which chat it is
            let hit = chatSpots.first(where: { $0.0.contains(p) })?.1
            if hit != hoverLink, let h = hit, let c = chats.first(where: { $0.link == h }) { say(chatLabel(c), 3) }
            hoverLink = hit
        }
        view.onDrop = { [unowned self] urls in fileMenu(urls) }
        view.onDoubleClick = { [unowned self] in askClaude() }
        view.onHold = { [unowned self] on in peek(on) }
        view.registerForDraggedTypes([.fileURL])
        // The house is always on the desktop floor, behind your windows. Click it to send Clawd out or in,
        // right-click for Clawd's menu, drag it anywhere.
        let ud = UserDefaults.standard
        houseWin = NSPanel(contentRect: NSRect(x: ud.object(forKey: "houseX") as? CGFloat ?? vf.minX + 40, y: ud.object(forKey: "houseY") as? CGFloat ?? vf.minY, width: W, height: H),
                           styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        houseWin.isOpaque = false; houseWin.backgroundColor = .clear; houseWin.hasShadow = false
        houseWin.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        houseWin.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        houseView.rows = []; houseView.scene = HouseState()
        houseWin.contentView = houseView; houseWin.orderFrontRegardless()
        houseView.onClick = { [unowned self] in
            if surpriseRect()?.contains(houseView.clickAt) == true { clickSurprise(); return } // today's surprise, before the postbox it may stand beside
            if postboxRect.contains(houseView.clickAt) { openAlbum(); return } // the postbox: the day postcards album
            if inMoment { return } // no coming or going mid-scene
            if answeredReminder() { return }
            setMode(atHome ? "out" : "home")
            if atHome { say("home sweet home", 3) } else { vy = 0; go(.fall); say("i'm out!", 3) }
        }
        houseView.onMenu = { [unowned self] e in
            let m = menu(), p = houseView.convert(e.locationInWindow, from: nil)
            if surpriseRect()?.contains(p) == true { // right-click today's surprise: teach Clawd your taste
                m.insertItem(.separator(), at: 0); m.insertItem(withTitle: "Not this", action: #selector(notThis), keyEquivalent: "", at: 0).target = self
                m.insertItem(withTitle: "More like this ♥", action: #selector(moreLikeThis), keyEquivalent: "", at: 0).target = self
            }
            NSMenu.popUpContextMenu(m, with: e, for: houseView)
        }
        houseView.onDrop = { [unowned self] urls in fileMenu(urls) }; houseView.registerForDraggedTypes([.fileURL]) // drop files on the house too
        houseView.onHover = { [unowned self] inside in guard !surpriseHover && surpriseNote == nil else { return }; houseView.diary = inside ? souvenirNote() : nil; houseView.needsDisplay = true } // hover the house: the souvenir list
        houseView.onDrag = { [unowned self] dragging in
            if !dragging { ud.set(houseWin.frame.minX, forKey: "houseX"); ud.set(houseWin.frame.minY, forKey: "houseY") }
        }
        view.onMenu = { [unowned self] e in NSMenu.popUpContextMenu(menu(), with: e, for: view) }
        view.onDrag = { [unowned self] held in
            if held { go(.held) } else { vy = 0; go(.fall) }
        }
        try? FileManager.default.createDirectory(atPath: NSHomeDirectory() + "/.claude-pet", withIntermediateDirectories: true)
        let timer = Timer(timeInterval: 0.125, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
        timer.tolerance = 0.03
        RunLoop.main.add(timer, forMode: .common)
        say("hi! i'm clawd", 4)
    }

    func go(_ s: State, for ticks: Int = 30) {
        if s != state { momentDone() } // leaving a moment, however it ends
        state = s; st = 0; dur = ticks; peekThenLap = false
        // App Nap slows the timer and makes trips crawl, so opt out only while perching or on a lap. Sleep still allowed.
        if s == .perch || s == .lap || s == .bus || s == .hop { busy = busy ?? ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Clawd is on the move") }
        else if let b = busy { ProcessInfo.processInfo.endActivity(b); busy = nil }
    }
    func say(_ s: String, _ secs: Int = 4) { view.bubble = s; bubbleTicks = secs * 8; view.needsDisplay = true }
    func wake(_ s: String) { say(s); go(.happy, for: 16) }
    func sceneSay(_ l: String?) { guard let l else { return }; if view.bubble != l { view.bubble = l; view.needsDisplay = true }; bubbleTicks = 2 } // a scene's line, kept up frame by frame
    func momentDone() { // a moment ended (finished or dragged away): it counts as today's
        guard let k = [State.conga: "congaDay", .hide: "hideDay", .hill: "hillDay", .lunch: "lunchDay", .show: "showDay"][state] else { return }
        if !playing { UserDefaults.standard.set(ymdFormat.string(from: Date()), forKey: k) }; playing = false
    }
    // Rounds 4 and 5: house scenes wait their turn in a queue; each ends by saving that it played (not when it's a "play:" run).
    func queueHouse(_ n: String) { if houseName != n && !houseQueue.contains(n) { houseQueue.append(n) } }
    func visitorKind() -> Int { (Calendar.current.component(.weekOfYear, from: ymdFormat.date(from: weekKey()) ?? Date()) + 1) % 4 } // a different one each week, the cousin first (week of 16 Nov)
    func knitted(_ from: Date, _ now: Date) -> Int { min(5, 1 + Int(now.timeIntervalSince(from) / 600)) } // a row of scarf per 10 minutes, five at most
    func mapStart() -> String { // the map runs five morning check-ins from here; the first one starts on the Monday after the build
        let ud = UserDefaults.standard; if let s = ud.string(forKey: "mapStart") { return s }
        let c = Calendar.current, wd = c.component(.weekday, from: Date()), s = ymdFormat.string(from: c.date(byAdding: .day, value: wd == 2 ? 0 : (9 - wd) % 7, to: c.startOfDay(for: Date()))!)
        ud.set(s, forKey: "mapStart"); return s
    }
    func houseTriggers(_ now: Date, mins: Int, today: String) {
        let ud = UserDefaults.standard, wd = Calendar.current.component(.weekday, from: now), wk = weekKey(now), friLate = wd == 6 && mins >= 16 * 60 + 55
        // The week's visitor (round 4): arrives on the first weekday look after 07:00, leaves Friday just before the weekend (16:55) or over the weekend.
        if (2...6).contains(wd) && mins >= 7 * 60 && !friLate && ud.string(forKey: "visitorWeek") != wk { queueHouse("visitorIn") }
        if ud.string(forKey: "visitorWeek") == wk && ud.string(forKey: "visitorGone") != wk && (friLate || wd == 7 || wd == 1) { queueHouse("visitorOut") }
        // The treasure map (round 5): a piece for each morning check-in since the map started; the fifth brings the dig.
        if amDays(since: mapStart()) > ud.integer(forKey: "mapShown") && ud.integer(forKey: "mapShown") < 5 { queueHouse("piece") }
    }
    func houseExtras(_ sc: inout HouseState) {
        let ud = UserDefaults.standard, wk = weekKey()
        sc.hs = houseName; sc.hf = houseF
        sc.visitor = (ud.string(forKey: "visitorWeek") == wk && ud.string(forKey: "visitorGone") != wk) || houseName == "visitorIn" || houseName == "visitorOut" ? visitorKind() : -1
        sc.visitorRoof = surprise?.spot != "roof" || surpriseNow() == nil // the roof's taken by today's surprise: the visitor sits on the postbox
        sc.map = ud.integer(forKey: "mapShown"); sc.jar = ud.string(forKey: "digDay") == ymdFormat.string(from: Date()); sc.fullMoon = fullMoonNight()
        if houseParked { sc.clawdHome = true }
    }
    func endHouse() {
        let n = houseName, ud = UserDefaults.standard, today = ymdFormat.string(from: Date()), save = !housePlaying
        let endX = ["leave": 30, "dig": 13, "visitorIn": 20][n] ?? 17 // Clawd's left cell when it ends, so it steps out where the scene left it
        houseF = -1; houseName = ""; housePlaying = false
        switch n {
        case "leave": if save { ud.set(today, forKey: "leftDay") }; if mode != "home" { atHome = false }
        case "visitorIn": if save { ud.set(weekKey(), forKey: "visitorWeek") }
        case "visitorOut": if save { ud.set(weekKey(), forKey: "visitorGone") }
        case "piece": if save { let m = ud.integer(forKey: "mapShown") + 1; ud.set(m, forKey: "mapShown"); if m >= 5 { houseQueue.insert("dig", at: 0) } }
        case "dig": if save { ud.set(today, forKey: "digDay"); ud.set(ymdFormat.string(from: Date() + 86400), forKey: "mapStart"); ud.set(0, forKey: "mapShown") }
        default: break
        }
        view.shift = 0; view.bob = 0
        if (houseParked || n == "leave") && !atHome { win.setFrameOrigin(NSPoint(x: houseWin.frame.minX + CGFloat(endX - 17) * S, y: houseWin.frame.minY)); view.bubble = nil; go(.idle) }
        houseParked = false
    }
    func congaDir() -> Int { win.frame.maxX + CGFloat(congaLen * 2) > (win.screen ?? NSScreen.main!).visibleFrame.maxX ? -1 : 1 } // too near the right edge: conga left
    // Monday's first check-in (its nap: or cheer: message, once the log has a row today): Clawd naps in a nightcap,
    // asks for five more minutes, then gets up, mostly. Once a Monday.
    func nightcapDue(_ tag: String?) -> Bool {
        (tag == "nap:" || tag == "cheer:") && Calendar.current.component(.weekday, from: Date()) == 2
            && UserDefaults.standard.string(forKey: "nightcapDay") != Calendar.current.startOfDay(for: Date()).description && !todayStats().slots.isEmpty
    }

    // A spot on the check-in widget's top edge, legs over the side. Checkin.app saves where you dragged it.
    // ponytail: card size (340 x 440) and default corner are copied from widget.swift
    func widgetPerch() -> NSPoint {
        let vf = NSScreen.main!.visibleFrame, d = UserDefaults(suiteName: "local.checkin.widget")
        let wx = d?.object(forKey: "x") as? CGFloat ?? vf.maxX - 340 - 24
        // "top" = the card's top edge (the projects drawer below it changes the window's height); older builds saved "y".
        let top = d?.object(forKey: "top") as? CGFloat ?? (d?.object(forKey: "y") as? CGFloat).map { $0 + 440 } ?? vf.maxY - 24
        return NSPoint(x: min(max(wx + 170, vf.minX), vf.maxX - W), y: min(top - 2 * S, vf.maxY - H)) // no room above? sit lower so the bubble shows
    }

    func gear() -> [Costume] {
        let tier = mood.streak / 7
        return (mood.scruffy ? [scruffy] : []) + (tier >= 1 ? [bandana] : []) + (tier >= 2 ? [backpack] : [])
             + (tier >= 3 ? [flag] : []) + (mood.lowRun ? [coffee] : [])
    }

    // Re-reads the check-in log once a minute: announces new streak gear and a low-energy run (once a day).
    // MARK: business wins: ~/.checkin/wins-feeds.json lists published Google Sheet CSVs, e.g.
    // [{"name": "orders", "url": "https://docs.google.com/spreadsheets/d/e/.../pub?gid=0&single=true&output=csv", "say": "new order!"}]
    // Every 15 min Clawd counts each sheet's rows; new rows since last time mean a victory lap. No file = off.
    var lastFeeds = Date.distantPast
    func checkFeeds() {
        guard Date().timeIntervalSince(lastFeeds) >= 900,
              let d = FileManager.default.contents(atPath: NSHomeDirectory() + "/.checkin/wins-feeds.json"),
              let feeds = (try? JSONSerialization.jsonObject(with: d)) as? [[String: String]] else { return }
        lastFeeds = Date()
        for f in feeds {
            guard let name = f["name"], let raw = f["url"], let url = URL(string: raw), ["https", "file"].contains(url.scheme ?? "") else { continue }
            URLSession.shared.dataTask(with: url) { data, _, _ in
                guard let data, let text = String(data: data, encoding: .utf8) else { return }
                let rows = max(0, text.split(whereSeparator: \.isNewline).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.count - 1)
                DispatchQueue.main.async {
                    let ud = UserDefaults.standard
                    var counts = ud.dictionary(forKey: "feedCounts") as? [String: Int] ?? [:]
                    if let before = counts[name], rows > before {
                        let n = rows - before, line = f["say"] ?? "new \(name)!"
                        self.say(n > 1 ? "\(line) (x\(n))" : line, 6)
                        if !self.atHome && self.awayUntil == nil && !self.inMoment { self.dir = 1; self.vy = 0; self.go(.lap) }
                    }
                    counts[name] = rows; ud.set(counts, forKey: "feedCounts") // the first check only records a baseline
                }
            }.resume()
        }
    }

    // MARK: daily surprise (see loadSurprise): today's, re-read once a minute so a new file shows without a restart
    func refreshSurprise() {
        let today = ymdFormat.string(from: Date())
        if let s = loadSurprise(surpriseDir + today + ".json"), surpriseProblem(s) == nil, UserDefaults.standard.string(forKey: "surpriseGone") != today {
            if surprise?.name != s.name { surpriseLogged = [] }
            surprise = s
        } else { surprise = nil }
    }
    func surpriseNow(_ now: Date = Date()) -> SpriteDraw? {
        guard let s = surprise else { return nil }
        let c = Calendar.current, m = c.component(.hour, from: now) * 60 + c.component(.minute, from: now)
        guard m >= s.from && m <= s.until else { return nil }
        let rows = todayRows(), score = { (slot: String) in rows.last { $0["slot"] as? String == slot }.map { ($0["mood"] as? Int ?? 0) + ($0["energy"] as? Int ?? 0) } }
        if s.needs == "pm_better", !(score("pm").map { p in score("am").map { p > $0 } ?? false } ?? false) { return nil }
        if s.needs == "low_morning", (amEnergyToday ?? 5) > 2 { return nil }
        let clicked = now < surpriseClickUntil
        var art = s.art
        for (k, n) in s.stages.enumerated() where winsToday >= n { art = s.stageArt[k] }
        if clicked && !s.clickArt.isEmpty { art = s.clickArt }
        var x = s.x, y = s.y, sec = Int(now.timeIntervalSince1970)
        switch s.move {
        case "drift": let b = spots[s.spot]!, w = art.map(\.count).max() ?? 1, span = b.x.upperBound - w + 1 - b.x.lowerBound + 1
            x = b.x.lowerBound + (m / 4) % max(1, span)
        case "crawl": x += [0, 1, 2, 1][(m / 10) % 4]
        case "bob": y += (sec / 2) % 2
        default: break
        }
        if clicked { sec = Int(now.timeIntervalSince1970 * 4) } // sparkles twinkle faster
        let shown = surpriseHover || clicked || s.hidden == "no"
        return SpriteDraw(x: x, y: y, rows: art, alpha: shown ? 1 : s.hidden == "faint" ? 0.3 : 0, sparkle: clicked && s.sparkle ? sec % 4 : -1)
    }
    // The surprise's box in the house view's points (flipped, like the pixel grid), half a cell of slack round the art.
    func surpriseRect() -> NSRect? {
        guard let d = surpriseNow() else { return nil }
        let w = d.rows.map(\.count).max() ?? 0
        return NSRect(x: CGFloat(d.x) * S - S / 2, y: CGFloat(d.y) * S - S / 2, width: CGFloat(w + 1) * S, height: CGFloat(d.rows.count + 1) * S)
    }
    func noteSurprise(_ event: String) { if let s = surprise, !surpriseLogged.contains(event) { surpriseLogged.insert(event); logSurprise(s.name, event) } }
    func houseSurprise() { // push the current look to the house now (hover and clicks shouldn't wait for the next second)
        guard var sc = houseView.scene else { return }
        let d = surpriseNow(); if sc.surprise != d { sc.surprise = d; houseView.scene = sc; houseView.needsDisplay = true }
        if let d, d.alpha > 0 { noteSurprise("seen") }
    }
    func clickSurprise() {
        guard let s = surprise else { return }
        surpriseClickUntil = Date() + 2.5; noteSurprise("clicked")
        if !s.clickLine.isEmpty { surpriseNote = s.clickLine; houseView.diary = s.clickLine; houseView.needsDisplay = true }
        houseSurprise()
    }
    @objc func moreLikeThis() { rate(true) }
    @objc func notThis() { rate(false) }
    func rate(_ more: Bool) {
        guard let s = surprise else { return }
        teachTaste(s, more: more); logSurprise(s.name, more ? "more" : "not")
        let line = more ? "noted. more like that." : "got it. not that one."
        if !more { UserDefaults.standard.set(ymdFormat.string(from: Date()), forKey: "surpriseGone"); surprise = nil; houseSurprise() }
        surpriseNote = line; surpriseClickUntil = Date() + 3; houseView.diary = line; houseView.needsDisplay = true
    }
    // Hover, checked four times a second against the pointer (the house's own tracking area covers only the house).
    func pollSurprise() {
        if surpriseNote != nil && Date() >= surpriseClickUntil { surpriseNote = nil; houseView.diary = nil; houseView.needsDisplay = true; houseSurprise() }
        guard let r = surpriseRect(), let hw = houseWin else { if surpriseHover { surpriseHover = false; houseView.diary = nil; houseView.needsDisplay = true }; return }
        let m = NSEvent.mouseLocation, f = hw.frame, p = NSPoint(x: m.x - f.minX, y: f.maxY - m.y)
        let inside = r.contains(p)
        guard inside != surpriseHover else { return }
        surpriseHover = inside
        if inside { noteSurprise("hovered") }
        if surpriseNote == nil { houseView.diary = inside ? surprise?.hover : nil; houseView.needsDisplay = true }
        houseSurprise()
    }

    func checkLog() {
        let old = mood, ud = UserDefaults.standard
        mood = readLog()
        (winsToday, amEnergyToday, checkedIn) = todayStats()
        if let line = collectSouvenirs() { souvenirItems = souvenirs().compactMap { Int($0["kind"] ?? "") }; say(line, 6); if state == .idle { go(.happy, for: 16) }; if line.hasPrefix("summit!") { planeWaiting = true } } // a project closed: the paper plane, at the next idle
        let tier = min(mood.streak / 7, 3)
        if tier > ud.integer(forKey: "gearTier") {
            say(["", "\(mood.streak)-day streak! new bandana", "\(mood.streak)-day streak! got a backpack", "\(mood.streak)-day streak! summit flag"][tier], 6)
        }
        ud.set(tier, forKey: "gearTier")
        let today = Calendar.current.startOfDay(for: Date()).description
        // The house: rain after a low-energy check-in (energy 1 or 2, as in the widget's expedition weather), till the next one.
        // A good pm check-in (mood 4 or 5) means a shooting star some time after 20:00, once an evening.
        let last = todayRows().last
        rainy = (last?["energy"] as? Int ?? 3) <= 2
        let hr = Calendar.current.component(.hour, from: Date())
        if hr >= 20 && wishF < 0 && !wishing(Date()) && todayRows().contains(where: { $0["slot"] as? String == "pm" && ($0["mood"] as? Int ?? 0) >= 4 }) && Int.random(in: 0..<3) == 0 {
            wishF = 0; ud.set(Date(), forKey: "wishAt")
        }
        if mood.lowRun && ud.string(forKey: "coffeeDay") != today { ud.set(today, forKey: "coffeeDay"); say("low fuel few days. brought you coffee", 6) }
        if old.scruffy && !mood.scruffy && mood.streak > 0 { say("fresh start!", 4) }
    }

    // Today's look for the phone: face from your latest check-in mood (phone.json, written by the check-in widget),
    // plus streak gear and the sticker. Costumes are only passing moments, so they stay on the Mac. Saved only when it changes.
    var phoneRows: [String] = []
    func updatePortrait() {
        guard FileManager.default.fileExists(atPath: phoneDir) else { return } // Scriptable not set up
        let o = (try? JSONSerialization.jsonObject(with: FileManager.default.contents(atPath: phoneDir + "/phone.json") ?? Data())) as? [String: Any]
        let m = o?["mood"] as? Int ?? 3
        var rows = sprite(m >= 4 ? "happy" : m <= 2 ? "closed" : "open", blush: m >= 4)
        for g in gear() { rows = dress(rows, g) }
        if let s = sticker { rows = dress(rows, s) }
        if rows == phoneRows { return }
        if let png = portrait(rows), (try? png.write(to: URL(fileURLWithPath: phoneDir + "/clawd.png"), options: .atomic)) != nil { phoneRows = rows }
    }

    // MARK: drop to file: copies go to an inbox folder or one of your expeditions' folders
    var dropping: [URL] = []
    func fileMenu(_ urls: [URL]) {
        dropping = urls
        var spots = [("inbox", NSHomeDirectory() + "/Inbox")]
        if let d = FileManager.default.contents(atPath: NSHomeDirectory() + "/.checkin/projects.json"),
           let list = (try? JSONSerialization.jsonObject(with: d)) as? [[String: Any]] {
            let live = list.filter { ($0["status"] as? String) != "skipped" && ($0["status"] as? String) != "done" && !(($0["folder"] as? String) ?? "").isEmpty }
                .sorted { (($0["status"] as? String) == "tracked" ? 1 : 0, $0["last_touched"] as? String ?? "") > (($1["status"] as? String) == "tracked" ? 1 : 0, $1["last_touched"] as? String ?? "") }
            spots += live.prefix(10).map { ($0["name"] as? String ?? "project", $0["folder"] as! String) }
        }
        let m = NSMenu(title: "file it")
        m.addItem(withTitle: "file \(urls.count == 1 ? urls[0].lastPathComponent : "\(urls.count) files") in…", action: nil, keyEquivalent: "")
        for (name, path) in spots {
            var isDir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: path, isDirectory: &isDir), isDir.boolValue else { continue }
            let i = m.addItem(withTitle: name, action: #selector(fileInto(_:)), keyEquivalent: ""); i.target = self; i.representedObject = path
        }
        m.addItem(.separator())
        m.addItem(withTitle: "never mind", action: nil, keyEquivalent: "")
        say("om nom? where does it go?", 3)
        m.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }
    @objc func fileInto(_ i: NSMenuItem) {
        let dir = URL(fileURLWithPath: i.representedObject as! String), fm = FileManager.default
        var n = 0
        for src in dropping { // copy, never move; a clash gets " 2", " 3"... instead of overwriting
            var dst = dir.appendingPathComponent(src.lastPathComponent), k = 2
            while fm.fileExists(atPath: dst.path) {
                dst = dir.appendingPathComponent("\(src.deletingPathExtension().lastPathComponent) \(k)" + (src.pathExtension.isEmpty ? "" : ".\(src.pathExtension)")); k += 1
            }
            if (try? fm.copyItem(at: src, to: dst)) != nil { n += 1 }
        }
        dropping = []
        wake(n > 0 ? "om nom. filed \(n) in \(i.title)" : "hmm, that didn't copy"); bubbleTicks = 5 * 8
    }

    // MARK: ask Clawd: double-click, type a line, and it opens a new Claude chat with it (also on your clipboard)
    // Clawd's own little panel, not a system alert: a background app often can't bring an alert to the front,
    // so "never mind" took two clicks. Buttons work on the first click; Esc, "never mind" or clicking elsewhere closes it; Return opens the chat.
    var askPanel: AskPanel?, askField: NSTextField?, askObs: NSObjectProtocol?
    func askClaude() {
        if let p = askPanel { p.makeKeyAndOrderFront(nil); return }
        let p = AskPanel(contentRect: NSRect(x: 0, y: 0, width: 340, height: 118), styleMask: [.titled, .nonactivatingPanel], backing: .buffered, defer: false)
        p.title = "ask claude"; p.level = .floating; p.isReleasedWhenClosed = false; p.hidesOnDeactivate = false
        let v = NSView(frame: NSRect(x: 0, y: 0, width: 340, height: 118))
        let label = NSTextField(labelWithString: "opens a new chat with this ready to send"); label.frame = NSRect(x: 16, y: 86, width: 308, height: 18)
        let f = NSTextField(frame: NSRect(x: 16, y: 54, width: 308, height: 24)); f.placeholderString = "draft a reply about the project brief"
        let open = FirstMouseButton(title: "open chat", target: self, action: #selector(askOpen)); open.keyEquivalent = "\r"; open.frame = NSRect(x: 220, y: 12, width: 104, height: 30)
        let never = FirstMouseButton(title: "never mind", target: self, action: #selector(askCancel)); never.keyEquivalent = "\u{1b}"; never.frame = NSRect(x: 102, y: 12, width: 106, height: 30)
        [label, f, never, open].forEach { v.addSubview($0) }
        p.contentView = v; p.center()
        askPanel = p; askField = f
        askObs = NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: p, queue: .main) { [weak self] _ in self?.askCancel() }
        p.makeKeyAndOrderFront(nil); p.makeFirstResponder(f)
    }
    @objc func askCancel() {
        guard let p = askPanel else { return }
        askPanel = nil; if let o = askObs { NotificationCenter.default.removeObserver(o); askObs = nil }
        p.orderOut(nil)
    }
    @objc func askOpen() {
        let text = (askField?.stringValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        askCancel()
        guard !text.isEmpty else { return }
        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(text, forType: .string)
        var c = URLComponents(string: "claude://claude.ai/new")!; c.queryItems = [URLQueryItem(name: "q", value: text)]
        if let u = c.url { NSWorkspace.shared.open(u) }
        say("on it. if the chat's empty, press ⌘V", 5)
    }

    // MARK: jobs: the meeting heads-up note. A paper note just above Clawd, one question at a time; click it to type, Return for the next, Esc to skip.
    // It never takes the keyboard by itself (you may be typing elsewhere), and goes when the meeting starts. Answers: ~/.checkin/meeting-prep.jsonl.
    func prepOpen(_ ev: CalEvent) {
        prepEvent = ev; prepStep = 0; prepOutcome = ""
        let p = AskPanel(contentRect: NSRect(x: 0, y: 0, width: noteW, height: 140), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.level = .floating; p.isReleasedWhenClosed = false; p.hidesOnDeactivate = false; p.backgroundColor = .clear; p.isOpaque = false
        let (v, q, f) = prepNote(header: "\(hhmm(ev.s)) \(ev.t)", question: prepQuestions[0])
        f.target = self; f.action = #selector(prepNext); f.delegate = self
        p.setContentSize(v.frame.size); p.contentView = v; prepPanel = p; prepQ = q; prepField = f
        prepPlace(); p.orderFrontRegardless()
    }
    func prepPlace() { // just above Clawd, on screen
        guard let p = prepPanel else { return }
        let o = win.frame, vf = win.screen?.visibleFrame ?? NSScreen.main!.visibleFrame, sz = p.frame.size
        p.setFrameOrigin(NSPoint(x: min(max(o.midX - sz.width / 2, vf.minX), vf.maxX - sz.width), y: min(o.maxY + 2, vf.maxY - sz.height)))
    }
    @objc func prepNext() {
        let text = (prepField?.stringValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if prepStep == 0, let v = prepPanel?.contentView {
            prepOutcome = text; prepStep = 1; prepQ?.stringValue = prepQuestions[1]; prepField?.stringValue = ""
            (v.subviews.first { $0.identifier?.rawValue == "n" } as? NSTextField)?.stringValue = "2 of 2"
            layoutNote(v); prepPanel?.setContentSize(v.frame.size); prepPlace(); return
        }
        prepSave(action: text); prepClose(save: false); say(prepOutcome.isEmpty && text.isEmpty ? "ok. good luck!" : "got it. go get it", 4)
    }
    func prepClose(save: Bool = true) {
        guard let p = prepPanel else { return }
        if save { prepSave(action: prepStep == 1 ? (prepField?.stringValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines) : "", outcome: prepStep == 0 ? (prepField?.stringValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines) : nil) }
        prepPanel = nil; prepEvent = nil; p.orderOut(nil)
    }
    func prepSave(action: String, outcome: String? = nil) {
        let o = outcome ?? prepOutcome
        guard let ev = prepEvent, !(o.isEmpty && action.isEmpty) else { return } // nothing typed: nothing kept
        let tf = DateFormatter(); tf.dateFormat = "HH:mm"
        let row: [String: Any] = ["date": ymdFormat.string(from: Date()), "time": tf.string(from: Date()), "meeting": ev.t, "start": hhmm(ev.s), "outcome": o, "action": action]
        guard let d = try? JSONSerialization.data(withJSONObject: row, options: [.sortedKeys]), let line = String(data: d, encoding: .utf8) else { return }
        let path = NSHomeDirectory() + "/.checkin/meeting-prep.jsonl"
        if let h = FileHandle(forWritingAtPath: path) { h.seekToEndOfFile(); h.write((line + "\n").data(using: .utf8)!); h.closeFile() }
        else { try? (line + "\n").write(toFile: path, atomically: true, encoding: .utf8) }
    }

    func setMode(_ m: String) { mode = m; UserDefaults.standard.set(m, forKey: "mode"); atHome = m == "home"; if m == "out" { outTonight = Date() } }

    // Arriving somewhere (the Wi-Fi changed): a little scene, no questions. Losing Wi-Fi isn't an arrival.
    func arrive(_ p: String) {
        guard awayUntil == nil, ["home", "office"].contains(p) else { return }
        if p == "home" { // kicks its shoes off
            view.confetti = [(x: W / 2 - 8, y: H - 2 * S, vx: -4, vy: -9, c: "T"), (x: W / 2 + 8, y: H - 2 * S, vx: 4, vy: -10, c: "T")]
        }
        let line = p == "home" ? "home! shoes off" : "clocked in. desk's set up"
        if atHome { say(line) } else { wake(line) }
    }

    func burst() {
        view.confetti = (0..<36).map { _ in (x: W / 2, y: H - 6 * S, vx: .random(in: -5...5), vy: .random(in: -11 ... -4),
                                             c: ["O", "P", "C", "L", "Y", "W"].randomElement()!) }
    }

    // Log water or a break: from clicking the reminder or the right-click menu. Resets that clock from now.
    func logged(_ what: String) {
        let ud = UserDefaults.standard
        (lastWater, lastBreak) = loggedClocks(what, water: lastWater, brk: lastBreak)
        if what == "water" {
            ud.set(lastWater, forKey: "lastWater"); nextWaterAsk = .distantPast
            say(["logged! hydrated hero", "glug glug. noted", "water: done. nice"].randomElement()!, 3)
        } else {
            ud.set(lastBreak, forKey: "lastBreak"); overdueSince = nil; nextBreakAsk = .distantPast; praiseOnReturn = false
            say(["break logged! legs: grateful", "look at you, a person who stands", "logged. upright champion"].randomElement()!, 3)
            let n = breaksToday() + 1
            ud.set(ymdFormat.string(from: Date()), forKey: "breakDay"); ud.set(n, forKey: "breaksToday")
            if n == 4 { // the medal: a victory lap and confetti
                asking = nil; say("4 breaks today. medal earned", 5)
                if !atHome && awayUntil == nil && !inMoment { dir = 1; vy = 0; go(.lap) }
                return
            }
        }
        asking = nil
        if !atHome && !inMoment { go(.happy, for: 16) }
    }
    let wiltLabel = "break time?\nclick me: done\nright-click: not now"
    func answeredReminder() -> Bool { // a click while a reminder (or the break nag) is showing means "done"
        guard let a = asking, Date() < askUntil || (a == "break" && overdueSince != nil) else { return false }
        logged(a); return true
    }

    func click() {
        lastPet = Date()
        if let hit = chatSpots.first(where: { $0.0.contains(view.clickAt) }), let u = URL(string: hit.1) {
            if let c = chats.first(where: { $0.link == hit.1 }) { say(chatLabel(c), 3) }
            NSWorkspace.shared.open(u); return
        }
        if Date() < nudgeUntil { nudgeUntil = .distantPast; NSWorkspace.shared.open(URL(fileURLWithPath: NSHomeDirectory() + "/Applications/Checkin.app")); return } // jobs: the shutdown nudge brings the widget up
        if inMoment { return } // moments play to the end
        if answeredReminder() { return }
        if atHome { setMode("out"); say("i'm out!"); return }
        if state == .sleep { wake(["huh?! i'm up", "five more minutes...", "*yawn*"].randomElement()!); return }
        if state == .lounge { wake(["comfy...", "just resting my eyes", "*stretch*"].randomElement()!); return }
        // The click deck: fast clicks make Clawd dizzy (5) or fall over (10); now and then a surprise; otherwise a line that fits the moment or the next in the deck.
        quick = Date().timeIntervalSince(lastClick) < 1 ? quick + 1 : 1; lastClick = Date()
        if quick == 10 { view.bubble = nil; bubbleTicks = 0; go(.topple, for: 46); return }
        if quick == 5 { say("whoa whoa whoa", 3); go(.dizzy, for: 30); return }
        if [.dizzy, .topple, .flip, .sneeze, .dance].contains(state) { return }
        if quick == 1 && Int.random(in: 0..<15) == 0 { go([State.flip, .sneeze, .dance].randomElement()!, for: 44); return }
        let line = momentLine() ?? dealLine()
        say(line, line.count > 20 ? 4 : 3)
        go(.happy, for: 16)
    }
    func momentLine() -> String? { // something about right now, about half the time it applies; never the same moment twice running
        let c = Calendar.current, now = Date(), h = c.component(.hour, from: now)
        let all: [(Bool, String)] = [(meetingNow, "*whispers* hi"), (ate >= 10, "the crown stays on"), (rainy, "cocoa's on"),
            (now.timeIntervalSince(longRunEnded) < 1800, "you survived. snack?"), (winsToday >= 3 && !lowBattery, "look at these arms"),
            (c.component(.weekday, from: now) == 6 && h >= 14, "is it the weekend yet?"), (h < 9, "early bird! i'm still waking up"), (h >= 17, "home time!")]
        guard let m = all.first(where: { $0.0 && $0.1 != lastMoment }), Bool.random() else { return nil }
        lastMoment = m.1; return m.1
    }
    func dealLine() -> String {
        lastLine = deal(&deck, last: lastLine, pool: clickLines + streakLines.filter { mood.streak >= $0.0 }.map { $0.1 }); return lastLine
    }
    // Press and hold: a note with chats done today, the next meeting and today's wins. Let go and it's put away.
    func peek(_ on: Bool) {
        guard on else { view.diary = nil; view.needsDisplay = true; return }
        let mins = Calendar.current.component(.hour, from: Date()) * 60 + Calendar.current.component(.minute, from: Date())
        let next = meetings.compactMap { $0.first }.filter { $0 > mins }.min()
        let n = doneDay == { let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; return f.string(from: Date()) }() ? doneChats.count : 0 // waiting chats were taken out on 23 Oct
        let chats = n == 1 ? "1 chat done today" : "\(n) chats done today"
        let meet = next.map { String(format: "next meeting %02d:%02d", $0 / 60, $0 % 60) } ?? "no more meetings today"
        let wins = winsToday == 1 ? "1 win today" : "\(winsToday) wins today"
        view.diary = [chats, meet, wins].joined(separator: "\n"); diaryUntil = Date() + 60; view.needsDisplay = true
    }

    // Seconds since any keyboard/mouse input.
    func userIdle() -> Double {
        [CGEventType.mouseMoved, .keyDown, .leftMouseDown, .scrollWheel]
            .map { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) }.min()!
    }

    func everySecond() {
        if t % 80 == 0 { // every 10 s
            chats = activeChats(needs: needsAt); needsAt = needsAt.filter { Date().timeIntervalSince($0.value) < 1800 }
            let busy = chats.contains { $0.working || $0.waiting } // round 6: the last chat done, none working or waiting on you: the pile-up, once an hour at most
            if wasBusy && !busy && !chats.isEmpty && Date().timeIntervalSince(pileAt) > 3600 { pileWaiting = true }
            if busy { pileWaiting = false }; wasBusy = busy
        }
        if (t % (30 * 8) == 0 || place.isEmpty) && !inMoment { // a new place has to show twice in a row (Wi-Fi blips aren't arrivals); its greeting waits out a moment
            let p = places.current()
            if place.isEmpty { place = p } else if p != place { if p == pendingPlace { place = p; arrive(p) } else { pendingPlace = p } } else { pendingPlace = "" }
        }
        let c = Calendar.current, now = Date()
        let sc = HouseState(biome: ["mountains", "forest", "desert", "snow", "coast"][(mood.streak / 7) % 5],
                            hour: Double(c.component(.hour, from: now)) + Double(c.component(.minute, from: now)) / 60,
                            month: c.component(.month, from: now), place: place, t: t / 8, clawdHome: atHome && awayUntil == nil, souvenirs: souvenirItems,
                            wish: wishF, roofStar: wishing(now), rain: rainy, f: wishF >= 0 || rainy ? t : 0, surprise: surpriseNow(now),
                            sapling: saplingShown)
        var sc4 = sc; houseExtras(&sc4)
        if houseView.scene != sc4 { houseView.scene = sc4; houseView.needsDisplay = true }
        // Off for the weekend (bus:): back on Monday morning, or as soon as something is sent to Clawd.
        if let back = awayUntil {
            guard Date() >= back || FileManager.default.fileExists(atPath: inbox) else { return }
            awayUntil = nil; win.orderFrontRegardless(); go(.fall); say("back from the weekend!", 5)
        }
        let inClaude = NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.anthropic.claudefordesktop"
        // Evenings at home (18:00 on): Clawd goes indoors and the break reminder stops. Click the house to bring it out anyway.
        let hr = c.component(.hour, from: now), eveStart = c.date(bySettingHour: 18, minute: 0, second: 0, of: now)!
        let eveIn = place == "home" && hr >= 18 && outTonight < eveStart
        if eveIn && !wasEveIn && t > 10 * 8 && mode != "home" { say("home time. see you tomorrow", 6) }
        wasEveIn = eveIn
        // Leaving the house (round 4): on home Wi-Fi Clawd now stays in overnight, until the morning check-in (or 11:00), and leaves with a little routine.
        let today = ymdFormat.string(from: now), weekday = !c.isDateInWeekend(now)
        let nightIn = place == "home" && hr < 11 && outTonight < c.startOfDay(for: now) && UserDefaults.standard.string(forKey: "leftDay") != today
        if nightIn && weekday && checkedIn.contains("am") && mode != "home" { queueHouse("leave") }
        if !inMoment { atHome = mode == "home" || (mode == "claude" && !inClaude) || eveIn || nightIn } // a scene finishes first
        if t % (10 * 8) == 0 { houseTriggers(now, mins: c.component(.hour, from: now) * 60 + c.component(.minute, from: now), today: today) } // every 10 s: it reads the log
        if t % (5 * 8) == 0 { // a newly ticked to-do (or mission done) = a starSweet to catch; the first read is only a baseline
            let w = todayStats().wins
            if let b = snackBase, w > b { snacks = min(snacks + w - b, 5); congaTicks += Array(repeating: now, count: w - b) } else if let b = snackBase, w < b { ate = 0; snacks = 0; congaTicks = [] } // a new day
            if snackBase == nil { ate = w }
            snackBase = w
            if congaDue(congaTicks, now: now) { congaTicks = []; congaWaiting = now } // the third tick in 15 min: a conga at the next idle, after any starSweet
        }
        if t % (60 * 8) == 0 { checkLog(); checkFeeds(); sticker = todaysSticker(); updatePortrait() } // the sticker also drops off at midnight
        // Claude Code hooks drop a message in the inbox.
        // From the check-in widget on the hour: "hop:x,y;x,y;..." = the top of each clock digit on screen. No bubble, no sound.
        // Debug (round 3): "play:conga", "play:hide" or a house scene ("play:leave") plays that moment now, without saving it as played.
        if !inMoment, let msg = try? String(contentsOfFile: inbox, encoding: .utf8), msg.hasPrefix("play:") {
            try? FileManager.default.removeItem(atPath: inbox); playing = true
            switch msg.dropFirst(5).trimmingCharacters(in: .whitespacesAndNewlines) {
            case "conga" where !atHome: dir = congaDir(); go(.conga, for: congaLen)
            case "hide" where !atHome: go(.hide, for: hideLen)
            case "hill" where !atHome: go(.hill, for: hillLen)
            case "lunch" where !atHome: go(.lunch, for: lunchLen)
            case "plane" where !atHome: go(.plane, for: planeLen)
            case "scarf" where !atHome: knitRows = 4; go(.scarf, for: scarfLen)
            case "camp" where !atHome: go(.camp, for: campLen)
            case "pile" where !atHome: pileN = max(3, min(6, chats.count)); go(.pile, for: pileLen)
            case "show" where !atHome: showWeek = weekStats(); go(.show, for: showLen)
            case let n where houseLens[n] != nil: playing = false; housePlaying = true; houseQueue.insert(n, at: 0)
            default: playing = false
            }
        }
        // Messages wait while a moment plays (the file stays put till it's over).
        if !inMoment, let msg = try? String(contentsOfFile: inbox, encoding: .utf8), msg.hasPrefix("hop:") {
            try? FileManager.default.removeItem(atPath: inbox)
            let pts = msg.dropFirst(4).split(separator: ";").compactMap { p -> NSPoint? in
                let v = p.split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
                return v.count == 2 ? NSPoint(x: v[0] - W / 2, y: v[1]) : nil
            }
            if !pts.isEmpty && !atHome && !meetingNow && [.idle, .walk, .lounge].contains(state) { hopPts = pts; hopLeg = 0; hopFrom = win.frame.origin; go(.hop, for: .max) }
        }
        if !inMoment, let msg = try? String(contentsOfFile: inbox, encoding: .utf8) {
            try? FileManager.default.removeItem(atPath: inbox)
            var m = msg.trimmingCharacters(in: .whitespacesAndNewlines)
            // Optional mood tag (the check-in widget sends these): "nap:" curls up, "cheer:" dances longer.
            sticker = todaysSticker() // a fresh supply drop may have brought one
            // From hook.py: "chat:<app link> message". Only real Claude chat links are kept; click Clawd to open it.
            chatLink = nil
            if m.hasPrefix("chat:") {
                let parts = m.dropFirst(5).split(separator: " ", maxSplits: 1).map(String.init)
                if let l = parts.first, l.range(of: "^claude://claude\\.ai/epitaxy/local_[0-9a-f-]+$", options: .regularExpression) != nil {
                    chatLink = URL(string: l)
                }
                m = parts.count > 1 ? parts[1] : ""
            }
            let isChat = msg.hasPrefix("chat:"), needs = m.contains("needs you")
            if needs, let l = chatLink { needsAt[l.lastPathComponent] = Date() }
            if isChat, let l = chatLink {
                let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; let d = f.string(from: Date())
                if d != doneDay { doneDay = d; doneChats = [] }
                if !needs && doneChats.insert(l.absoluteString).inserted && doneChats.count % 4 == 0 { // every 4th chat finished today
                    brainUntil = Date() + 600; say("big brain day: \(doneChats.count) chats done", 5)
                }
            }
            let tag = ["nap:", "cheer:", "perch:", "lap:", "bus:"].first { m.hasPrefix($0) }
            if let tag { m = String(m.dropFirst(tag.count)) }
            // Finished chats stay quiet (they only count towards the big brain); "needs you" gets a bubble.
            if isChat && !needs { hideWaiting = true } // round 4: hide and seek, once a day, at the next idle
            if isChat { if needs { say(m, 6) } } else {
            switch atHome ? "home" : nightcapDue(tag) ? "nightcap" : tag { // at home Clawd just calls out from the house
            case "home": say(m)
            case "nightcap": UserDefaults.standard.set(Calendar.current.startOfDay(for: Date()).description, forKey: "nightcapDay")
                say("five more minutes..."); nightcapUntil = Date() + 40; sleptAway = false; sleepTicks = 10 * 8; go(.sleep)
            case "nap:": say(m); sleptAway = false; sleepTicks = 90 * 8; go(.sleep)
            case "perch:": say(m); perchAt = widgetPerch(); go(.perch, for: 600 * 8) // waits up to 10 min, a click or the next message
            case "lap:": say(m); perchAt = widgetPerch(); go(.perch, for: 60 * 8); peekThenLap = true; peekTicks = 0 // peek over the widget's edge, then the lap
            case "bus:": say(m, 6); perchAt = widgetPerch(); go(.bus) // Friday 17:00: off for the weekend
            default: wake(m.isEmpty ? "claude's ready!" : m); if tag == "cheer:" { go(.happy, for: 40) }
            }
            bubbleTicks = 8 * 8 // no sounds (Anne, 13 Nov: "I don't want sounds")
            }
        }
        let idle = userIdle()
        let mins = c.component(.hour, from: now) * 60 + c.component(.minute, from: now)
        if t % (30 * 8) == 0 { meetings = todaysMeetings(); focusList = todaysFocus(); eventsList = todaysEvents() }
        let meeting = inMeeting(meetings, at: mins); meetingNow = meeting
        // Focus camp (round 6): a solo focus block on (never a meeting, never at home); camp is drawn in tick, and when the block ends Clawd packs up.
        let block = meeting || atHome ? nil : focusList.first { $0[0] <= mins && mins < $0[1] }
        if let b = block, campBlock == nil { campBlock = b; campFrom = now; if momentFree && [.idle, .walk, .lounge].contains(state) { say("focus camp. shh", 4) } }
        else if block == nil, let from = campFrom {
            campBlock = nil; campFrom = nil
            if now.timeIntervalSince(from) >= 600 && !atHome && !meeting && !inMoment && overdueSince == nil && [.idle, .walk, .lounge].contains(state) { go(.camp, for: campLen) }
        }
        // After 2 h or more of back-to-back meetings (gaps of 5 min or less) Clawd does a big stretch. Copy it or don't.
        if meeting { if busySince == nil { busySince = now }; lastBusy = now }
        else if let since = busySince, now.timeIntervalSince(lastBusy) > 300 {
            busySince = nil
            if lastBusy.timeIntervalSince(since) >= 7200 { longRunEnded = now; if !atHome && [.idle, .walk, .lounge].contains(state) { go(.stretch, for: 6 * 8) } }
        }
        // Round 4: hump-day hill, Wednesdays from 12:00 (till 12:30). Round 5: office lunch, weekdays on the office Wi-Fi from 12:30 (till 13:00). Once a day each.
        let ud = UserDefaults.standard, wd = c.component(.weekday, from: now), free = momentFree && !atHome && [.idle, .walk, .lounge].contains(state)
        if free && wd == 4 && (720..<750).contains(mins) && ud.string(forKey: "hillDay") != ymdFormat.string(from: now) { go(.hill, for: hillLen) }
        else if free && (2...6).contains(wd) && place == "office" && (750..<780).contains(mins) && ud.string(forKey: "lunchDay") != ymdFormat.string(from: now) { go(.lunch, for: lunchLen) }
        else if free && wd == 6 && (990..<1015).contains(mins) && ud.string(forKey: "showDay") != ymdFormat.string(from: now) { showWeek = weekStats(now: now); go(.show, for: showLen) } // round 6: the Friday show, 16:30, before the weekend
        // Clawd jobs (Anne, 20 Nov). Never in a meeting or a moment (momentFree), never at home; once a day each, apart from the heads-up (once a meeting).
        let day = ymdFormat.string(from: now), workday = (2...6).contains(wd), jobFree = momentFree && !atHome && ([.idle, .walk, .lounge].contains(state) || clipboardWait)
        if let ev = prepEvent, mins >= ev.s { prepClose() } // the meeting's started: what's typed is kept, the note goes
        if jobFree && prepPanel == nil, let ev = nextHeadsUp(eventsList, mins: mins, done: prepDone) { prepDone.insert("\(ev.s) \(ev.t)"); prepOpen(ev) }
        if jobFree && workday && prepPanel == nil, let (g, ge) = breatherGap(eventsList) {
            if mins >= 450 && mins < g && ud.string(forKey: "breatherDay") != day { ud.set(day, forKey: "breatherDay"); say("busy one today.\nbreather: \(hhmm(g)) to \(hhmm(ge))", 8) }
            else if (g..<g + 10).contains(mins) && ud.string(forKey: "breatherGoDay") != day { ud.set(day, forKey: "breatherGoDay"); say("breather time.\n15 min away?", 8) }
        }
        if jobFree && workday && prepPanel == nil && (1050..<1110).contains(mins) && usesWidget() && !checkedIn.contains("pm") && ud.string(forKey: "shutdownDay") != day { // shutdown nudge, 17:30
            ud.set(day, forKey: "shutdownDay"); let w = chats.filter { $0.working }.count, n = todosLeft(expeditions(), now: now)
            nudgeUntil = now + 60; say((w + n > 0 ? "\(w) chat\(w == 1 ? "" : "s") working\n\(n) to-do\(n == 1 ? "" : "s") left" : "wrapping up?") + "\nclick: evening check-in", 10)
        }
        if jobFree && workday && prepPanel == nil && (660..<720).contains(mins) && ud.string(forKey: "staleDay") != day, let (name, d) = staleProject(expeditions(), now: now) { // project nudge, 11:00
            ud.set(day, forKey: "staleDay"); flagUntil = now + 8; say("\(name.count > 34 ? String(name.prefix(33)) + "…" : name)\nhasn't moved in \(d) days", 8) // ponytail: always the stalest; rotate if one stale project keeps coming up
        }
        // The meeting scarf (round 5): knitting while a meeting is on (drawn in tick); 10 minutes or more of it, and it's worn when the meeting ends.
        if meeting && !atHome { if knitFrom == nil { knitFrom = now } } else if let k = knitFrom {
            knitFrom = nil
            if now.timeIntervalSince(k) >= 600 && !atHome && overdueSince == nil && !inMoment && [.idle, .walk, .lounge].contains(state) { knitRows = knitted(k, now); go(.scarf, for: scarfLen) }
        }
        // A missing check-in: Clawd sits on the widget holding an empty clipboard. No bubble; it hops down once you've checked in.
        let h = c.component(.hour, from: now)
        let missing = usesWidget() && ((10..<15).contains(h) && !checkedIn.contains("am") || (17..<20).contains(h) && !checkedIn.contains("pm")) // no check-in widget: no clipboard
        if missing && !meeting && !atHome && !clipboardWait && [.idle, .walk, .lounge].contains(state) { clipboardWait = true; perchAt = widgetPerch(); go(.perch, for: 6 * 3600 * 8) }
        if clipboardWait && (!missing || state != .perch) { clipboardWait = false; if state == .perch { go(.idle) } }
        // One break bubble when it's due (never in a meeting); after that Clawd just wilts until you click it.
        if overdueSince == nil && !meeting && !eveIn && !inMoment && Date() >= snoozeUntil && Date() >= nextBreakAsk && reminderDue(lastBreak, every: breakMins, idle: idle) {
            asking = "break"; askUntil = Date() + 15; overdueSince = Date()
            say(["stand up + stretch?", "\(breakMins) min in. stand up, step away?", "legs want a little wander"].randomElement()!, 8)
        }
        // One water bubble when it's due; unanswered, it asks again one interval later. No wilting for water.
        let breakShowing = overdueSince != nil || (asking != nil && Date() < askUntil)
        if !eveIn && !inMoment && Date() >= nextWaterAsk && waterAskDue(lastWater, every: waterMins, idle: idle, meeting: meeting, breakShowing: breakShowing) {
            asking = "water"; askUntil = Date() + 15; nextWaterAsk = Date() + Double(waterMins) * 60
            say(["sip o'clock? click me after", "glass of water? click me when done", "a little water for the human?"].randomElement()!, 8)
        }
        // While overdue, keep the words up so the wilting isn't a guessing game.
        if overdueSince != nil && !meeting && !inMoment && (view.bubble == nil || view.bubble == wiltLabel) { view.bubble = wiltLabel; bubbleTicks = 2 * 8 }
        if overdueSince != nil && idle >= 120 && !meeting { overdueSince = nil; praiseOnReturn = true; nextBreakAsk = Date() + 1800 } // stepped away
        if praiseOnReturn && idle < 3 && !inMoment { // back after stepping away mid-nag: only you know if that was a break
            praiseOnReturn = false; asking = "break"; askUntil = Date() + 15
            say("welcome back! was that a break? click me if so", 8)
        }
        if state == .sleep && sleptAway && idle < 3 { wake("welcome back!") }
        if state == .idle && idle > 300 && !atHome && !meetingNow { sleptAway = true; sleepTicks = .max; go(.sleep) } // on a call you don't type: Clawd keeps knitting
    }

    @objc func tick() {
        t += 1; st += 1
        if t % 8 == 0 { everySecond() }
        if t % 480 == 1 { refreshSurprise() } // once a minute (and at launch)
        if t % 2 == 0 { pollSurprise() }
        // The house animates only while a star falls (8 fps) or it rains (4 fps); otherwise it redraws once a second at most.
        // ponytail: rain redraws the house for as long as the low-energy check-in stands; cap it if CPU ever shows up
        if wishF >= 0 { wishF += 1; if wishF > 40 { wishF = -1 } }
        if houseF >= 0 { // a round 4/5 house scene: frame by frame; Clawd's lines from its own window, parked over the house
            let sp = houseSpeaker(houseName, houseF, houseView.scene ?? HouseState())
            sceneSay(awayUntil == nil ? houseLine(houseName, houseF, piece: UserDefaults.standard.integer(forKey: "mapShown") + 1, visitor: visitorKind()) : nil)
            if houseParked || atHome { view.shift = CGFloat(sp.centre - 25) * S; view.bob = CGFloat(sp.lift) * S; view.needsDisplay = true }
            houseF += 1; if houseF > houseLens[houseName] ?? 0 { endHouse() }
        } else if !inMoment && !houseQueue.isEmpty && (atHome || awayUntil != nil || [.idle, .walk, .lounge, .sleep, .happy].contains(state)) {
            houseName = houseQueue.removeFirst(); houseF = 0
            houseParked = awayUntil == nil && !atHome && (houseName != "piece") // Clawd pops over to the house for the scene; a map piece it just calls out about
            if houseParked { view.bubble = nil; go(.idle) }
        }
        if wishF >= 0 || houseF >= 0 || (rainy && t % 2 == 0), var sc = houseView.scene {
            sc.wish = wishF; sc.f = t; sc.sapling = saplingShown; houseExtras(&sc)
            houseView.scene = sc; houseView.needsDisplay = true
        }
        if awayUntil != nil { return }
        // The diary is hover-only: macOS skips "mouse left" when Clawd walks out from under the pointer, so check here too.
        if view.diary != nil {
            let m = NSEvent.mouseLocation, f = win.frame
            let sprite = NSRect(x: f.minX + (W - 16 * view.size) / 2, y: f.minY, width: 16 * view.size, height: 12 * view.size)
            if !sprite.contains(m) || Date() > diaryUntil { view.diary = nil; view.needsDisplay = true }
        }
        if state == .sleep && bubbleTicks == 0 && t % 4 != 0 { return } // 2 fps while napping
        if bubbleTicks > 0 { bubbleTicks -= 1; if bubbleTicks == 0 { view.bubble = nil; view.needsDisplay = true } }
        let vf = (win.screen ?? NSScreen.main!).visibleFrame
        // At home: a still house on the desktop layer, raised over apps only while it's saying something.
        let level: NSWindow.Level = (atHome || houseParked) && view.bubble == nil ? NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1) : .floating
        if win.level != level { win.level = level }
        if atHome || houseParked { // Clawd is inside the house (its face is at the window), or in a house scene; its own window sits empty over the house for bubbles
            if win.frame.origin != houseWin.frame.origin { win.setFrameOrigin(houseWin.frame.origin) }
            if !view.rows.isEmpty { view.rows = []; view.above = []; view.prop = []; view.scene = nil; view.bob = 0; view.zzz = -1; view.heartRise = -1; view.confetti = []; view.soap = nil; view.pals = []; view.dots = []; view.needsDisplay = true }
            if houseF < 0 && view.shift != 0 { view.shift = 0; view.bob = 0; view.needsDisplay = true } // a house scene sets its own
            if state != .idle { go(.idle) }
            return
        }
        var f = win.frame.origin
        var rows = sprite("open"), bob: CGFloat = 0, extra: [String] = [], scenery: [String]? = nil // extra = cloud, "?" or sparkles over the head; scenery = a scene's prop
        view.zzz = -1; view.heartRise = -1; view.snack = -1; view.soap = nil; view.wand = false; view.burst = nil; view.spin = 0; view.dots = []; view.flyer = nil; view.shift = 0; view.pals = []
        if blink > 0 { blink -= 1 } else if Int.random(in: 0..<40) == 0 { blink = 2 }
        if snacks > 0 && [.idle, .walk, .lounge].contains(state) { snacks -= 1; go(.snack, for: 12) }
        if let w = congaWaiting, Date().timeIntervalSince(w) > 1800 { congaWaiting = nil } // still waiting after 30 min (a meeting, gone home): let it go
        if (planeWaiting || hideWaiting) && snacks == 0 && congaWaiting == nil && [.idle, .walk, .lounge].contains(state) && momentFree && houseQueue.isEmpty {
            if planeWaiting { planeWaiting = false; go(.plane, for: planeLen) } // every project closed
            else { hideWaiting = false; if UserDefaults.standard.string(forKey: "hideDay") != ymdFormat.string(from: Date()) { go(.hide, for: hideLen) } }
        }
        if pileWaiting && snacks == 0 && [.idle, .walk, .lounge].contains(state) && momentFree && houseQueue.isEmpty && !chats.contains(where: { $0.waiting }) { // round 6: never while a chat waits on you
            pileWaiting = false; pileAt = Date(); pileN = min(6, chats.count); go(.pile, for: pileLen)
        }
        if congaWaiting != nil && snacks == 0 && [.idle, .walk, .lounge].contains(state) && momentFree { // once a day
            congaWaiting = nil
            if UserDefaults.standard.string(forKey: "congaDay") != ymdFormat.string(from: Date()) { dir = congaDir(); go(.conga, for: congaLen) }
        }

        switch state {
        case .idle:
            rows = sprite(blink > 0 ? "closed" : "open")
            if f.y > vf.minY + 1 { vy = 0; go(.fall) }
            else if st > dur {
                let day = Calendar.current.startOfDay(for: Date()).description, h = Calendar.current.component(.hour, from: Date())
                if soapDay != day { soapDay = day; soaps = 0 }
                if (13..<17).contains(h) && soaps < 2 && !meetingNow && overdueSince == nil && Int.random(in: 0..<300) == 0 { // bubble break: now and then, twice an afternoon at most
                    soaps += 1; go(.soap, for: 58)
                } else if place == "home" && overdueSince == nil && Date() >= nextLounge && Int.random(in: 0..<3) == 0 { // off duty at home: a spell in the hammock
                    let secs = Int.random(in: 120...240); nextLounge = Date() + 1800 + Double(secs); go(.lounge, for: secs * 8)
                } else if meetingNow { go(.idle, for: 64) // knitting: stays put
                } else if Date().timeIntervalSince(lastPet) > 900 && Int.random(in: 0..<4) == 0 {
                    sleptAway = false; sleepTicks = Int.random(in: 120...300) * 8; go(.sleep)
                } else if overdueSince == nil && !["office", "unknown", "elsewhere"].contains(place) && Int.random(in: 0..<3) > (mood.lowRun ? 1 : 0) { // wilting: stays put // low-energy run: wanders less
                    dir = Bool.random() ? 1 : -1; go(.walk, for: Int.random(in: 16...80))
                } else { go(.idle, for: Int.random(in: 16...64)) }
            }
        case .walk:
            if f.x + CGFloat(dir) * 3 < vf.minX || f.x + W + CGFloat(dir) * 3 > vf.maxX { dir = -dir }
            f.x += CGFloat(dir) * (lowBattery ? 1 : 3) // low battery: a slow shuffle
            rows = sprite(blink > 0 ? "closed" : "open", look: dir, legs: (t / 2) % 2)
            if st > dur { go(.idle, for: Int.random(in: 16...64)) }
        case .sleep:
            rows = sprite("closed", legs: 2); bob = -S; view.zzz = t
            if st > sleepTicks { wake(Date() < nightcapUntil ? "ok. i'm up. mostly" : "*stretch*") }
        case .happy:
            rows = sprite("happy", blush: true)
            bob = abs(sin(CGFloat(st) * 0.4)) * 14
            view.heartRise = CGFloat(st) * 1.5
            if st > dur { go(.idle) }
        case .held:
            rows = sprite("happy", legs: (t / 2) % 2, blush: true)
        case .fall:
            rows = sprite("open", legs: 1)
            vy -= 3; f.y += vy
            if f.y <= vf.minY { f.y = vf.minY; go(.idle, for: 12) }
        case .perch: // climb over, then sit swinging legs until something else happens
            let dx = perchAt.x - f.x, dy = perchAt.y - f.y
            if abs(dx) + abs(dy) > 2 {
                f.x += max(-14, min(14, dx)); f.y += max(-14, min(14, dy))
                rows = sprite("open", look: dx > 0 ? 1 : -1, legs: (t / 2) % 2)
            } else {
                f = perchAt
                rows = sprite(blink > 0 ? "closed" : "open", legs: (t / 6) % 2)
                if peekThenLap { rows = sprite("happy", legs: (t / 3) % 2, blush: true); peekTicks += 1; if peekTicks > 20 { dir = 1; vy = 0; go(.lap) } }
            }
            if st > dur { go(.idle) } // gives up and drops down
        case .bus: // the Friday bus: drive to the widget, a short stop, then off the right edge until Monday
            let dx = perchAt.x - f.x, dy = perchAt.y - f.y
            if dur == 30 && abs(dx) + abs(dy) > 2 { f.x += max(-16, min(16, dx)); f.y += max(-16, min(16, dy)) }
            else if dur == 30 { dur = st + 24 } // a short stop at the widget
            else if st > dur { f.x += 18; if f.y > vf.minY { f.y = max(vf.minY, f.y - 10) } }
            rows = sprite("happy", look: 1, legs: t % 2, blush: true)
            if f.x >= vf.maxX - W - 1 && st > dur {
                win.orderOut(nil)
                awayUntil = Calendar.current.nextDate(after: Date(), matching: DateComponents(hour: 6, weekday: 2), matchingPolicy: .nextTime)
                go(.idle); return
            }
        case .flip: // rare surprise: crouch, a full backflip, stick the landing
            if st < 4 { rows = sprite("closed", legs: 2); bob = -view.size }
            else if st < 18 { let k = CGFloat(st - 4) / 14; rows = sprite("wide", legs: 1); bob = sin(k * .pi) * (60 - (view.size - S) * 6); view.spin = -k * 2 * .pi } // lower jump when big, so it stays in the window
            else { rows = sprite("happy", blush: true); if st < 32 && st % 2 == 0 { extra = sparkle } }
            if st > dur { go(.idle) }
        case .sneeze: // rare surprise: "ah... ah... choo!", knocked back a step in a puff; the sweet crown goes flying
            let z = view.size, ox = (W - 16 * z) / 2
            if st == 0 { say("ah...", 1) } else if st == 7 { say("ah... ah...", 1) }
            if st < 14 { rows = sprite("closed", blush: st % 4 < 2) } // the build-up, cheeks flushing
            else {
                if st == 14 { say("choo!", 2) }
                rows = sprite("wide", look: st < 22 ? 0 : -1, legs: st < 18 ? 1 : 0)
                if st < 18 { f.x += 4 } else if st >= 34 && st < 42 { f.x -= 2 }
                if st < 26 { for j in 0..<4 { for i in 0..<2 { view.dots.append((x: ox - CGFloat(st - 14) * 3 - CGFloat(j) * 8, y: H - 8 * z + CGFloat(i * 8 + j % 2 * 4), c: i == 0 ? "W" : "B")) } } }
                if ate >= 10 && st < 44 { // the crown's arc into the grass
                    let k = min(1, CGFloat(st - 14) / 10), y0 = H - 13 * z
                    view.flyer = NSPoint(x: W / 2 - 1.5 * z - k * (W / 2 - 1.5 * z - 4), y: y0 + (H - 3 * z - y0) * k - sin(k * .pi) * 30)
                }
            }
            if st > dur { go(.idle) }
        case .dance: // rare surprise: side step, side step, wiggle, music notes floating up
            let beat = (st / 4) % 4, z = view.size
            if st % 4 == 0 { f.x += beat == 0 ? -12 : beat == 2 ? 12 : 0 }
            rows = sprite(beat == 3 ? "happy" : "open", look: beat == 0 ? -1 : beat == 2 ? 1 : 0, legs: (st / 2) % 2, blush: true); bob = st % 4 < 2 ? 6 : 0
            if beat == 3 { view.spin = st % 2 == 0 ? 0.12 : -0.12 }
            for k in 0..<3 { let r = (st + k * 9) % 24
                for (j, row) in note.enumerated() { for (i, ch) in row.enumerated() where ch != "." {
                    view.dots.append((x: W / 2 + 8 * z + CGFloat(k % 2) * 14 - 20 * CGFloat(k / 2) + CGFloat(i) * S, y: H - 12 * z - CGFloat(r) * 2.5 + CGFloat(j) * S, c: ch)) } } }
            if st > dur { go(.idle) }
        case .dizzy: // 5 quick clicks: eyes going round, stars circling its head
            let z = view.size
            rows = sprite(st % 4 < 2 ? "dizzy1" : "dizzy2"); view.spin = sin(CGFloat(st) / 2) * 0.08
            for k in 0..<3 { let a = CGFloat(st) / 3 + CGFloat(k) * 2.1; view.dots.append((x: W / 2 + cos(a) * 7 * z, y: H - 10 * z + S / 2 + sin(a) * S, c: "C")) } // round the top of its head, under the bubble
            if st > dur { go(.idle) }
        case .topple: // 10 quick clicks: falls on its back, legs in the air, sulks, then forgives you
            if st < 6 { rows = sprite("closed"); view.spin = CGFloat(st) / 6 * .pi; bob = sin(CGFloat(st) / 6 * .pi) * 20 }
            else if st < 30 { if st == 6 { say("hmph.", 3) }; rows = sprite("closed", legs: st % 4 < 2 ? 1 : 0); view.spin = .pi }
            else if st < 36 { rows = sprite("open"); view.spin = CGFloat(36 - st) / 6 * .pi; bob = sin(CGFloat(st - 30) / 6 * .pi) * 20 }
            else { if st == 36 { say("ok. i forgive you", 3) }; rows = sprite("happy", blush: true) }
            if st > dur { quick = 0; go(.idle) }
        case .soap: // eyes shut, blow a bubble, watch it drift up and pop into a heart
            let z = view.size, ox = (W - 16 * z) / 2
            if st < 40 {
                let lift = st < 16 ? 0 : CGFloat(st - 16) * 2.2, sway = st < 16 ? 0 : sin(CGFloat(st) / 3) * 6
                view.soap = (x: ox + 16 * z + 4 * S + sway, y: H - 6 * z - lift, r: min(4, 1 + st / 5))
                rows = sprite(st < 16 ? "closed" : "open", look: st < 16 ? 0 : 1); view.wand = st < 16; soapPop = view.soap.map { ($0.x, $0.y) } ?? soapPop
            } else if st < 43 { rows = sprite("happy", blush: true); view.burst = (x: soapPop.0, y: soapPop.1, d: CGFloat(st - 40) * 2 * S + 3 * S) }
            else { rows = sprite("happy", blush: true); view.heartRise = CGFloat(st - 43) * 1.5 }
            if st > dur { go(.idle) }
        case .hop: // on the hour: hop along the widget's clock digits, a happy face on the last one, then drop back down
            if hopLeg < hopPts.count {
                let to = hopPts[hopLeg], n = max(8, Int(hypot(to.x - hopFrom.x, to.y - hopFrom.y) / 40)), k = min(1, CGFloat(st) / CGFloat(n))
                f.x = hopFrom.x + (to.x - hopFrom.x) * k; f.y = hopFrom.y + (to.y - hopFrom.y) * k + sin(k * .pi) * 30
                rows = k < 1 ? sprite("open", look: to.x >= hopFrom.x ? 1 : -1, legs: 1) : sprite(hopLeg == hopPts.count - 1 ? "happy" : "open", blush: hopLeg == hopPts.count - 1)
                if st >= n + (hopLeg == hopPts.count - 1 ? 12 : 2) { hopFrom = to; hopLeg += 1; st = 0 }
            } else { vy = 0; go(.fall) }
        case .lounge:
            rows = sprite("happy"); bob = (t / 12) % 2 == 0 ? -S : -S - 2 // a slow sway
            if st > dur || overdueSince != nil { go(.idle) }
        case .stretch:
            rows = stretchRows((st / 8) % 2 == 0)
            if st > dur { go(.happy, for: 16) }
        case .snack: // the sweet drops onto Clawd's head, a hop to catch it, then munching with pink cheeks
            if st < 5 { view.snack = CGFloat(st) / 5 * (H - 13 * view.size); rows = sprite("wide") }
            else {
                rows = sprite("happy", blush: true); if st % 2 == 1 && st < 11 { rows[5] = "OOOOOOOKKOOOOOOO" }
                if st == 5 { bob = view.size }
            }
            if st > dur {
                ate += 1
                if [3, 6, 10].contains(ate) { say("size up!", 3); growFlash = 8; go(.happy, for: 16) } else { go(.idle) }
                let today = Calendar.current.startOfDay(for: Date()).description
                if ate >= sugarNap && snacks == 0 {
                    if sugarDay != today { sugarDay = today; say("plenty for today. nap time.", 5) }
                    sleptAway = false; sleepTicks = 600 * 8; go(.sleep)
                }
            }
        case .lap: // drop to the floor, sprint to the right edge, back to the left, then confetti
            if f.y > vf.minY { vy -= 3; f.y = max(vf.minY, f.y + vy) }
            f.x += CGFloat(dir) * 14
            rows = sprite("happy", look: dir, legs: t % 2, blush: true); bob = CGFloat(t % 2) * 3
            if dir > 0 && f.x + W >= vf.maxX { dir = -1 }
            else if dir < 0 && f.x <= vf.minX { burst(); go(.happy, for: 40) }
        case .conga: // three to-dos ticked within 15 min: Clawd and two dust bunnies conga along the floor
            let c = congaScene(st, v: view, dir: dir); rows = c.rows; bob = c.bob; f.x += c.dx; sceneSay(sceneLine("conga", st))
            if st > dur { go(.idle) }
        case .hide, .hill, .lunch, .plane, .scarf: // rounds 4 and 5, in Clawd's window
            let name = "\(state)", b = state == .hide ? hideScene(st, v: view) : state == .hill ? hillScene(st, v: view) : state == .lunch ? lunchScene(st, v: view)
                : state == .plane ? planeScene(st, v: view) : scarfScene(st, v: view, rows: knitRows)
            rows = b.rows; extra = b.extra; bob = b.bob; if !b.prop.isEmpty { scenery = b.prop }; sceneSay(sceneLine(name, st))
            if st > dur { go(.idle) }
        case .camp, .pile, .show: // round 6, in Clawd's window
            let b = state == .camp ? campScene(st, v: view) : state == .pile ? pileScene(st, v: view, n: pileN) : showScene(st, v: view, week: showWeek)
            rows = b.rows; extra = b.extra; bob = b.bob; if !b.prop.isEmpty { scenery = b.prop }; sceneSay(state == .show ? showLine(st, showWeek) : sceneLine("\(state)", st))
            if st > dur { go(.idle) }
        }
        if !view.confetti.isEmpty {
            view.confetti = view.confetti.map { (x: $0.x + $0.vx, y: $0.y + $0.vy, vx: $0.vx, vy: $0.vy + 1.2, c: $0.c) }.filter { $0.y < H }
        }
        if state == .idle, let o = overdueSince { let w = wiltStage(overdue: Date().timeIntervalSince(o)); rows = wilted(w, blink: blink > 0); if w == 1 { extra = sigh }; if w >= 3 { bob = -S; extra = (t / 4) % 2 == 0 ? rainCloud : Array(rainCloud.prefix(2)) + [rainCloud[3], rainCloud[2]] } }
        var prop: [String] = [], propX = -3, knitting = false, camping = false
        if state == .lounge { prop = hasMedal ? dress(hammock, medalOnHammock) : hammock }
        if let s = scenery { prop = s; propX = -Int(((W - 16 * S) / 2 + view.shift) / S) } // a scene's prop fills the whole window, from its left edge, wherever Clawd stands
        if state == .idle && overdueSince == nil { // coworker Clawd: the desk at the office, a café table anywhere new
            if meetingNow, let k = knitFrom { rows = sprite(blink > 0 ? "closed" : "open", look: 1, legs: 2); bob = -view.size; knitting = true; knit(view, t: t, rows: knitted(k, Date())) } // round 5: knits through the meeting
            else if let b = campBlock { // round 6: focus camp, still and quiet; only the fire flickers, and the marshmallow toasts as the block goes on
                let m = Calendar.current.component(.hour, from: Date()) * 60 + Calendar.current.component(.minute, from: Date()), g = Double(m - b[0]) / Double(max(1, b[1] - b[0]))
                rows = sprite(blink > 0 ? "closed" : "open", look: -1, legs: 2); bob = -view.size; prop = campProp(t: t / 3, toast: g < 1.0 / 3 ? 0 : g < 2.0 / 3 ? 1 : 2, shh: true); propX = -22; view.shift = campShift; camping = true
            }
            else if place == "office" {
                let typing = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown) < 1
                (rows, prop) = deskScene(typing: typing, nodding: meetingNow, t: t)
                if meetingNow { view.zzz = t; bob = (t / 8) % 2 == 0 ? -2 : 0 }
            } else if place == "unknown" || place == "elsewhere" { (rows, prop) = cafeScene(t: t, blink: blink > 0); propX = 10 }
        }
        f.x = min(max(f.x, vf.minX), vf.maxX - W)
        if state != .held && f != win.frame.origin { win.setFrameOrigin(f) }
        if prepPanel != nil && state == .idle && !camping { rows = wristTap(t) } // jobs: the heads-up, Clawd checking its watch till the note goes
        if Date() < flagUntil && !inMoment { let fl = holdFlag(rows); rows = fl.0; extra = fl.1 + extra } // jobs: carrying the stale project's flag
        if ate >= 6 && rows.count == 10 && rows[4] == "OOOOOOOOOOOOOOOO" { rows[4] = "OOOPOOOOOOOOPOOO" } // sugar cheeks stay on
        chatSpots = [.idle, .walk, .sleep].contains(state) && !inMoment && (view.pals.isEmpty || knitting) && scenery == nil ? chatPals(chats, v: view, t: t, quiet: meetingNow || camping, step: prop.isEmpty && !knitting, side: knitting ? -1 : camping ? 1 : 0, dx: camping ? campShift : 0) : [] // beside the desk and café table too (Anne, 20 Nov: "not seeing any sprites")
        for g in gear() { rows = dress(rows, g) }
        if let s = sticker { rows = dress(rows, s) }
        if !lowBattery && winsToday >= 3 { rows = dress(rows, winsToday >= 6 ? buffBig : buff) }
        if t % 8 == 0 { hasMedal = breaksToday() >= 4 } // once a second; drops off at midnight
        if hasMedal { rows = dress(rows, medal) }
        if clipboardWait && state == .perch { rows = dress(rows, clipboard) }
        if clipboardWait && state == .perch { extra = question }
        if state == .stretch && (st / 8) % 2 == 0 { extra = sparkle }
        if state == .hop && hopLeg == hopPts.count - 1 && st > 8 && st % 2 == 0 { extra = sparkle }
        if growFlash > 0 { growFlash -= 1; if growFlash % 2 == 1 { extra = sparkle } }
        var top = extra + sprout(mood.streak) + (Date() < brainUntil ? brain : []) + (Date() < nightcapUntil ? nightcap : []) + (lowBattery ? battery : []) + (ate >= 10 && !(state == .sneeze && st >= 14 && st < 44) ? crown : [])
        if Date() < flagUntil && !inMoment { top = Array(top.prefix(4)) + poleThrough(Array(top.dropFirst(4))) } // jobs: the flag's pole, unbroken
        if view.scene != nil { view.scene = nil; view.needsDisplay = true }
        // Redraw only when something on screen changed (saves most of Clawd's CPU while it stands still).
        let moving = view.zzz >= 0 || view.heartRise >= 0 || !view.confetti.isEmpty || view.snack >= 0 || view.soap != nil || view.spin != 0 || !view.dots.isEmpty || view.flyer != nil || !view.pals.isEmpty
        let z = sweetSize(ate) + (growFlash == 7 ? 1 : 0) // one frame a size too big, then it settles
        if rows != view.rows || bob != view.bob || top != view.above || prop != view.prop || z != view.size || moving || animated {
            view.rows = rows; view.above = top; view.bob = bob; view.prop = prop; view.propX = propX; view.size = z; view.needsDisplay = true
        }
        animated = moving
    }

    // MARK: menu
    func menu() -> NSMenu {
        let m = NSMenu()
        if overdueSince != nil { m.addItem(withTitle: "Not now (snooze 30 min)", action: #selector(snooze), keyEquivalent: "").target = self; m.addItem(.separator()) }
        m.addItem(withTitle: "Pet", action: #selector(pet), keyEquivalent: "").target = self
        m.addItem(withTitle: state == .sleep ? "Wake up" : "Nap", action: #selector(nap), keyEquivalent: "").target = self
        let b = NSMenu()
        for mins in [0, 25, 50, 90] {
            let i = b.addItem(withTitle: mins == 0 ? "Off" : "Every \(mins) min", action: #selector(setBreak(_:)), keyEquivalent: "")
            i.target = self; i.tag = mins; i.state = mins == breakMins ? .on : .off
        }
        m.addItem(withTitle: "Break reminders", action: nil, keyEquivalent: "").submenu = b
        m.addItem(withTitle: "I just had water", action: #selector(hadWater), keyEquivalent: "").target = self
        m.addItem(withTitle: "I just took a break", action: #selector(tookBreak), keyEquivalent: "").target = self
        m.addItem(withTitle: Date() < snoozeUntil ? "Breaks snoozed" : "Snooze breaks for 30 min", action: #selector(snooze), keyEquivalent: "").target = self
        let h = NSMenu()
        for (title, key) in [("Out and about", "out"), ("At home", "home"), ("Out only in Claude", "claude")] {
            let i = h.addItem(withTitle: title, action: #selector(pickMode(_:)), keyEquivalent: "")
            i.target = self; i.representedObject = key; i.state = key == mode ? .on : .off
        }
        m.addItem(withTitle: "Where's Clawd", action: nil, keyEquivalent: "").submenu = h
        if let w = places.wifi() { // tell Clawd what this network is: office = desk, home = hammock + evenings indoors, unlabelled = café table
            let wm = NSMenu()
            for p in ["home", "office", "elsewhere"] {
                let i = wm.addItem(withTitle: p, action: #selector(pickPlace(_:)), keyEquivalent: ""); i.target = self; i.representedObject = p; i.state = places.known[w] == p ? .on : .off
            }
            m.addItem(withTitle: "This Wi-Fi (\(w)) is", action: nil, keyEquivalent: "").submenu = wm
        }
        m.addItem(.separator())
        m.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
        return m
    }
    @objc func pet() { click() }
    @objc func nap() {
        if state == .sleep { wake("i'm up!") } else { sleptAway = false; sleepTicks = .max; go(.sleep) }
    }
    @objc func pickMode(_ i: NSMenuItem) { setMode(i.representedObject as! String); if !atHome { vy = 0; go(.fall) } }
    @objc func pickPlace(_ i: NSMenuItem) { places.set(i.representedObject as! String); place = places.current() }
    @objc func hadWater() { logged("water") }
    @objc func tookBreak() { logged("break") }
    @objc func snooze() { snoozeUntil = Date() + 1800; overdueSince = nil; say("snoozed. 30 minutes of sitting, guilt-free.") }
    @objc func setBreak(_ i: NSMenuItem) {
        breakMins = i.tag; lastBreak = Date()
        UserDefaults.standard.set(breakMins, forKey: "breakMins")
    }
}

// MARK: round 3 moments (Clawd's workshop, built 30 Oct): the to-do conga.
// Each scene is a function of its frame (8 a second), so `Clawd --render-moment` can draw any frame without the app running.
let congaLen = 96 // 12 seconds
let sceneLines: [String: [(from: Int, to: Int, line: String)]] = [
    "conga": [(0, 24, "three in a row! conga!")],
    // rounds 4 and 5, words as on the mockups
    "hide": [(8, 14, "hide and seek? ok!"), (16, 30, "one... two... three!"), (32, 46, "where did it go?"), (56, 72, "found you!")],
    "hill": [(44, 56, "halfway up the week!"), (60, 72, "wheee"), (80, 98, "downhill from here")],
    "lunch": [(12, 24, "lunch o'clock!"), (36, 50, "hey! that's my rice ball"), (66, 88, "ok. half each")],
    "plane": [(14, 28, "fly, little project"), (52, 64, "bye bye!"), (86, 100, "...it came back"), (104, 120, "worth it")],
    "scarf": [(6, 34, "meeting over. new scarf!")],
    "leave": [(30, 46, "morning, little tree"), (66, 82, "thanks, little one")],
    "visitorOut": [(0, 8, "bye!"), (22, 44, "who's next week, i wonder")],
    "dig": [(36, 60, "a whole jar of sweets")],
    // round 6, words as on the mockups
    "camp": [(6, 30, "one perfect marshmallow")],
    "pile": [(22, 34, "all chats done!"), (72, 82, "so many of you"), (88, 108, "*snores in the pile*")], // the pile sits right of Clawd, clear of the bubble
    "show": [(0, 14, "it's the friday show!"), (48, 60, "ta-da!"), (100, 122, "thank you, thank you")]]
func sceneLine(_ name: String, _ f: Int) -> String? { sceneLines[name]?.first { $0.from <= f && f < $0.to }?.line }
func congaDue(_ ticks: [Date], now: Date) -> Bool { ticks.filter { now.timeIntervalSince($0) < 900 }.count >= 3 }
let dustBunny = ["SSS", "WSW", "SSS"] // a dust bunny, as on the widget: round, black, two white eyes

// Round 6 (Anne, 13 Nov): one dust bunny per active Claude chat, taken over from Waddle. Read from the app's own chat files, so no
// hook is needed: a chat counts while it's working, for 15 min after it last did anything, and while it waits on Anne (a blocked ask
// in ~/.checkin/waiting.jsonl, or a permission ask from hook.py with nothing done in that chat since). Six at most, waiting ones first.
struct ChatSprite: Equatable { let id: String, title: String, link: String, working: Bool, waiting: Bool }
func activeChats(now: Date = Date(), dir: String = NSHomeDirectory() + "/Library/Application Support/Claude/claude-code-sessions",
                 waitingFile: String = NSHomeDirectory() + "/.checkin/waiting.jsonl", needs: [String: Date] = [:]) -> [ChatSprite] {
    let fm = FileManager.default, ls = { (d: String) in (try? fm.contentsOfDirectory(atPath: d)) ?? [] }
    var asks: [String: Double] = [:] // chat id -> when the ask was filed (0: unknown)
    let iso = DateFormatter(); iso.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
    for l in ((try? String(contentsOfFile: waitingFile, encoding: .utf8)) ?? "").split(separator: "\n") {
        if let o = (try? JSONSerialization.jsonObject(with: Data(l.utf8))) as? [String: Any], let id = o["session"] as? String {
            asks[id] = max(asks[id] ?? 0, ((o["at"] as? String).flatMap { iso.date(from: String($0.prefix(19))) })?.timeIntervalSince1970 ?? 0) }
    }
    var out: [(c: ChatSprite, act: Double)] = []
    for a in ls(dir) { for b in ls(dir + "/" + a) { let d = dir + "/" + a + "/" + b
        for f in ls(d) where f.hasPrefix("local_") && f.hasSuffix(".json") {
            let path = d + "/" + f, id = String(f.dropLast(5))
            guard let m = (try? fm.attributesOfItem(atPath: path))?[.modificationDate] as? Date, // only the recently touched files are opened
                  now.timeIntervalSince(m) < 900 || asks[id] != nil || needs[id] != nil,
                  let data = fm.contents(atPath: path), let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                  o["isArchived"] as? Bool != true else { continue }
            let ms = { (k: String) in (o[k] as? NSNumber)?.doubleValue ?? 0 }, act = ms("lastActivityAt") / 1000
            let working = ms("latestUserFrameAt") > ms("lastTurnEdgeAt") // her message came after the last turn ended
            let asked = needs[id].map { act < $0.timeIntervalSince1970 + 5 && now.timeIntervalSince($0) < 1800 } ?? false
            let open = asks[id].map { $0 == 0 || (ms("latestUserFrameAt") / 1000 <= $0 && now.timeIntervalSince1970 - $0 < 7 * 86400) } ?? false // Anne wrote in that chat after the ask: answered, the "!" goes (Anne, 2 Dec: "don't go away when a chat/process is over") // ...and an ask over a week old stays on the waiting list but loses its "!" (Anne, 3 Dec: "yes")
            let waiting = open || asked
            guard waiting || now.timeIntervalSince1970 - act < 900 else { continue }
            out.append((ChatSprite(id: id, title: o["title"] as? String ?? "", link: "claude://claude.ai/epitaxy/" + id, working: working && !waiting, waiting: waiting), act))
        }
    } }
    let rank = { (c: ChatSprite) in c.waiting ? 2 : c.working ? 1 : 0 }
    return Array(out.sorted { (rank($0.c), $0.act) > (rank($1.c), $1.act) }.map(\.c).prefix(6))
}
// The chat sprites stand in a line either side of Clawd, always at the small size so they all fit when Clawd has grown. One whose chat
// needs Anne steps two cells out of the line towards Clawd (a cell short of its arm) and hops under a red "!" outlined in Clawd's dark
// brown, so it shows on any wallpaper (stands still in a meeting). Working ones jiggle, the rest blink now and then. Returns a 24-point
// click area round each resting spot, so a click opens its chat (qc-ui, 19 Nov).
func chatLabel(_ c: ChatSprite) -> String { // the hover and click line: which chat, and whether it needs you
    let t = c.title.isEmpty ? "a chat" : c.title.count > 40 ? String(c.title.prefix(39)) + "…" : c.title
    return c.waiting ? "needs you:\n" + t : c.working ? "working:\n" + t : t
}
func chatPals(_ chats: [ChatSprite], v: PetView, t: Int, quiet: Bool, step: Bool = true, side: Int = 0, dx: CGFloat = 0) -> [(NSRect, String)] { // dx: Clawd moved over (focus camp); side -1: left only (knitting: the wool takes the right); 1: right only (focus camp) // step: false beside the desk or café table, whose legs it would land on
    let ox = (W - 16 * v.size) / 2 + dx, ground = H - 3 * S
    var spots: [(NSRect, String)] = []
    func put(_ rows: [String], _ x: CGFloat, _ y: CGFloat) { for (j, r) in rows.enumerated() { for (i, ch) in r.enumerated() where ch != "." { v.dots.append((x: x + CGFloat(i) * S, y: y + CGFloat(j) * S, c: ch)) } } }
    for (i, c) in chats.enumerated() {
        let right = side == 0 ? i % 2 == 1 : side > 0, k = CGFloat(side == 0 ? i / 2 : i)
        let pad = step ? 0 : S // a pixel clear of the desk or table ends
        var x = right ? ox + 16 * v.size + 3 * S + pad + k * 5 * S : ox - 6 * S - pad - k * 5 * S, y = ground
        guard x >= 0 && x + 3 * S <= W else { continue } // waiting chats come first, so they get the room
        if c.waiting && step { x += right ? -2 * S : 2 * S }
        spots.append((NSRect(x: x - 4, y: H - 60, width: 3 * S + 8, height: 60), c.link)) // the sprite and its "!" (Anne, 20 Nov: clicking the "!" only made Clawd happy)
        if c.waiting {
            if !quiet && (t / 3) % 4 < 2 { y -= 2 * S }
            put(["KKK", "KRK", "KRK", "KRK", "KKK", "KRK", "KKK"], x, y - 9 * S) // the "!", outlined, a cell above the sprite
            put(dustBunny, x, y)
        } else if c.working { put(dustBunny, x, y - CGFloat((t / 2 + i) % 2)) } // busy
        else { put((t + i * 37) % 120 < 3 ? ["SSS", "SSS", "SSS"] : dustBunny, x, y) } // a blink now and then
    }
    return spots
}

// The conga: "conga!" and a hop while two dust bunnies hop in behind, then all three step along (2 points a frame), legs out every fourth beat.
func congaScene(_ st: Int, v: PetView, dir: Int) -> (rows: [String], bob: CGFloat, dx: CGFloat) {
    let z = v.size, ox = (W - 16 * z) / 2, gap = min(5 * z, ox / 2) // drawn at Clawd's size, so a grown Clawd's friends grow too
    let spot = { (n: Int) -> CGFloat in dir > 0 ? ox - CGFloat(n + 1) * gap : ox + 16 * z + CGFloat(n + 1) * gap - 3 * z } // in line behind Clawd
    if st < 16 {
        for n in 0..<2 {
            let k = min(1, CGFloat(st) / CGFloat(12 + n * 4)), from = dir > 0 ? -3 * z - CGFloat(n) * gap : W + CGFloat(n) * gap
            v.pals.append((x: (from + (spot(n) - from) * k).rounded(), y: (H - 3 * z - abs(sin(k * .pi * 3)) * 2 * z).rounded(), rows: dustBunny)) // whole points: crisp pixels
        }
        return (sprite("happy", look: -dir, legs: st < 6 ? 1 : 0, blush: true), st < 6 ? sin(CGFloat(st) / 6 * .pi) * 10 : 0, 0)
    }
    let f = st - 16, kick = (f / 2) % 4 == 3
    var rows = sprite("happy", look: dir, legs: (f / 2) % 2, blush: true)
    if kick { rows[8] = "..O.O......O.O.."; rows[9] = rows[8] } // legs out
    for n in 0..<2 { v.pals.append((x: spot(n), y: H - 3 * z - (kick ? z : 0) - CGFloat((f + n) % 2), rows: dustBunny)) }
    for k in 0..<2 { let g = (f + k * 8) % 16 // music notes, as in the dance
        for (j, row) in note.enumerated() { for (i, ch) in row.enumerated() where ch != "." {
            v.dots.append((x: W / 2 + CGFloat(k == 0 ? -9 : 5) * z + CGFloat(i) * S, y: H - 12 * z - CGFloat(g) * 2.5 + CGFloat(j) * S, c: ch)) } } }
    return (rows, kick ? 1.5 * z : 0, 2 * CGFloat(dir))
}

func stamp(_ c: inout [[Character]], _ art: [String], _ x: Int, _ y: Int) {
    for (j, row) in art.enumerated() { for (i, ch) in row.enumerated() where ch != "." && y + j >= 0 && y + j < c.count && x + i >= 0 && x + i < c[0].count { c[y + j][x + i] = ch } }
}
// MARK: rounds 4 and 5 (Clawd's workshop, picked 10 and 13 Nov, built 13 Nov)
// Clawd's window: hide and seek, hump-day hill, office lunch, the paper plane, the meeting scarf.
// The house: leaving in the morning, the week's visitor, the treasure map and its dig.
// As in round 3, each scene is a function of its frame, so `Clawd --render-moment` can draw any frame.
let hideLen = 90, hillLen = 100, lunchLen = 94, planeLen = 120, scarfLen = 40
let houseLens = ["leave": 124, "visitorIn": 60, "visitorOut": 48, "piece": 20, "dig": 62]
struct Beat { var rows: [String]; var extra: [String] = []; var prop: [String] = []; var bob: CGFloat = 0 }
func blankGrid() -> [[Character]] { [[Character]](repeating: [Character](repeating: ".", count: Int(W / S)), count: Int(H / S)) }
func centred(_ art: [String]) -> [String] { art.map { r in let pad = (16 - r.count) / 2; return String(repeating: ".", count: pad) + r + String(repeating: ".", count: 16 - r.count - pad) } } // art over Clawd's head
let bunnyHat = centred(dustBunny)
let sweetA = ["...CCC...", "F.CWCCC.F", "FFOOOOOFF", "F.CCCCC.F", "...CCC..."], sweetB = ["...COC...", "F.CWOCC.F", "FFCCOCCFF", "F.CCOCC.F", "...COC..."] // the giant sweet, turning
let bento = ["TTTTTTTT", "TWWWgRWT", "TWWWCCWT", "TTTTTTTT"], bentoLid = [".NNNNNN.", "NNNNNNNN"]
let riceBall = ["..WW..", ".WWWW.", "WWWWWW", "WKKKKW"], halfBall = [".WW", "WWW", "KKK"]
let paperPlane = ["KKK......", ".KWKKK...", "..KWWWKKK", ".KWKKK...", "KKK......"] // a dart from above, nose on the right
let sheet = ["WWWWW", "WlllW", "WWWWW", "WlllW", "WWWWW", "WlllW", "WWWWW"], folded = ["KKK", "KWK", "KWK", "KWK", "KWK", "KWK", "KKK"]

// Hide and seek (a Claude chat just finished): a dust bunny pops up, hides behind Clawd, and turns up on its head.
func hideScene(_ st: Int, v: PetView) -> Beat {
    let z = v.size, ox = (W - 16 * z) / 2, floor = H - 3 * z, mid = W / 2 - 1.5 * z, right = ox + 22 * z
    func pal(_ x: CGFloat, _ y: CGFloat) { v.pals.append((x: x.rounded(), y: y.rounded(), rows: dustBunny)) }
    if (2..<14).contains(st) { pal(right, floor + CGFloat(max(0, 8 - st)) * z) } // up out of the floor
    else if (14..<22).contains(st) { let k = CGFloat(st - 14) / 8; pal(right + (ox + 13 * z - right) * k, floor - abs(sin(CGFloat(st))) * 2 * z) }
    if (22..<48).contains(st) && st % 6 < 2 { pal(ox + 16 * z, floor - z) } // a peek round Clawd's side
    if (48..<54).contains(st) { let k = CGFloat(st - 48) / 6; pal(ox + 16 * z + (mid - ox - 16 * z) * k, floor + (H - 13 * z - floor) * k - sin(k * .pi) * 6 * z) } // from its side, up and over
    if (72..<90).contains(st) { let k = CGFloat(st - 72) / 16; pal(mid + (W + 10 - mid) * k, H - 13 * z + k * 10 * z - abs(sin(CGFloat(st))) * 3 * z) }
    let extra = (54..<72).contains(st) ? (st >= 56 && st % 4 < 2 ? bunnyHat + [String(repeating: ".", count: 16)] : bunnyHat) : []
    let rows = (8..<14).contains(st) ? sprite("wide", look: 1) : (14..<30).contains(st) ? sprite("closed") : (30..<46).contains(st) ? sprite("open", look: st < 38 ? -1 : 1)
        : (46..<54).contains(st) ? sprite("wide") : (54..<72).contains(st) ? sprite("happy", blush: true) : sprite(st % 12 == 0 ? "closed" : "open")
    return Beat(rows: rows, extra: extra)
}

// Hump-day hill (Wednesdays 12:00): a hill rises, Clawd pushes a giant sweet up it, cheers, then slides down on its bottom.
func hillHeight(_ x: Double) -> Double { abs(x - 23) > 20 ? 0 : 14 * (1 + cos(.pi * (x - 23) / 20)) / 2 } // in cells: peak at 23, 20 either side
func hillScene(_ st: Int, v: PetView) -> Beat {
    let nx = Int(W / S), ny = Int(H / S), rise = min(1, Double(st) / 6)
    var c = blankGrid()
    for x in 0..<nx { let h = Int((hillHeight(Double(x) + 0.5) * rise).rounded()); for y in max(0, ny - h)..<ny { c[y][x] = "g" } }
    var cx: Double, bx: Double, rows: [String]
    if st < 8 { cx = 9; bx = 19; rows = sprite("wide", look: 1) }
    else if st < 42 { let k = Double(st - 8) / 34; cx = 9 + 5 * k; bx = 19 + 5 * k; rows = sprite("closed", look: 1, legs: (st / 2) % 2) } // pushing, eyes shut
    else if st < 56 { cx = 14; bx = 24; rows = dress(sprite("happy", blush: true), buff) }
    else if st < 74 { let k = Double(st - 56) / 18; cx = 14 + 28 * k; bx = 24 + 40 * k; rows = sprite("happy", look: 1, legs: 2, blush: true) } // on its bottom
    else { cx = 42; bx = 99; rows = sprite(st < 80 ? "wide" : "happy", look: -1, blush: st >= 80) }
    if st >= 6 && bx < Double(nx) + 5 { stamp(&c, ((st >= 56 ? st / 2 : st / 4) % 2 == 0) ? sweetA : sweetB, Int(bx.rounded()) - 4, ny - Int((hillHeight(bx) * rise).rounded()) - 5) }
    let x = cx.rounded(), slope = atan((hillHeight(x + 1) - hillHeight(x - 1)) / 2)
    v.shift = CGFloat(Int(x) - 25) * S
    v.spin = -CGFloat(slope) * (st >= 56 && st < 74 ? 1 : st >= 8 && st < 42 ? 0.6 : 0)
    return Beat(rows: rows, prop: c.map { String($0) }, bob: (CGFloat(hillHeight(x) * rise) * S).rounded()) // whole points: no seams
}

// Office lunch (office Wi-Fi, 12:30): Clawd sets down its lunch box, a dust bunny runs off with the rice ball, Clawd hops after it, they share.
func lunchScene(_ st: Int, v: PetView) -> Beat {
    let ny = Int(H / S), box = 21, k = { (a: Int, b: Int) in Double(st - a) / Double(b - a) }
    var c = blankGrid()
    let cx = st < 10 ? -4 + 16 * k(0, 10) : st < 48 ? 12 : st < 58 ? 12 + 18 * k(48, 58) : st < 66 ? 30 - 18 * k(58, 66) : 12
    let hop = st >= 48 && st < 66 ? sin(.pi * (st < 58 ? k(48, 58) : k(58, 66))) * 8 : 0 // over the lunch box and back
    let x = Int(cx.rounded())
    if st < 10 { stamp(&c, bento, x + 8, ny - 9) } // carried in
    else { stamp(&c, bento, box, ny - 4); stamp(&c, bentoLid, st < 14 ? box : box + 12, st < 14 ? ny - 6 : ny - 2) }
    if (14..<34).contains(st) { stamp(&c, riceBall, box + 1, ny - 8) }
    let sx: Double? = st < 24 ? nil : st < 34 ? 52 - 19 * k(24, 34) : st < 46 ? 33 + 9 * k(34, 46) : st < 58 ? 42 + sin(Double(st) * 1.3) * 1.5 : st < 66 ? 42 - 13 * k(58, 66) : 29
    if let sx {
        let hopS = st < 66 ? abs(sin(Double(st) * 1.2)) * 2 : 0
        v.pals.append((x: CGFloat(Int(sx.rounded())) * S, y: CGFloat(ny - 3) * S - CGFloat(hopS) * S, rows: dustBunny))
        if (34..<66).contains(st) { stamp(&c, riceBall, Int(sx.rounded()) + 3, ny - 6 - Int(hopS)) } // carried off at its side
        if (66..<92).contains(st) { stamp(&c, halfBall, Int(sx.rounded()) + 3, ny - 5) }
    }
    if (66..<92).contains(st) { stamp(&c, halfBall, x + 8, ny - 9) } // Clawd's half, at its arm
    v.shift = CGFloat(x - 25) * S
    let rows = sprite(st < 24 ? "happy" : st < 48 ? "wide" : st < 66 ? "open" : st % 6 < 3 ? "closed" : "happy",
                      look: (24..<58).contains(st) || st >= 66 ? 1 : 0, legs: st < 10 || (48..<66).contains(st) ? (st / 2) % 2 : 0, blush: st >= 66)
    return Beat(rows: rows, extra: st >= 70 && st < 92 && st % 4 < 2 ? centred(heart) : [], prop: c.map { String($0) }, bob: (CGFloat(hop) * S).rounded())
}

// Paper plane (a tracked project closed): folded, thrown, it loops back and bonks Clawd over. Clawd doesn't mind.
func planeScene(_ st: Int, v: PetView) -> Beat {
    var c = blankGrid(); let k = { (a: Int, b: Int) in Double(st - a) / Double(b - a) }
    v.shift = -20 // Clawd at cells 12 to 27, room on the right for the throw
    if st < 12 { stamp(&c, sheet, 30 + Int((sin(Double(st) * 0.9) * 3).rounded()), -7 + Int(29 * k(0, 12))) }
    else if st < 18 { stamp(&c, folded, 31, 18) }
    else if st < 28 { stamp(&c, paperPlane, 28, 25) }
    else if st < 50 { let g = k(28, 50); stamp(&c, paperPlane, 28 + Int(30 * g), 25 - Int(30 * g + sin(g * .pi) * 6)) }
    else if (66..<82).contains(st) { let g = k(66, 82); stamp(&c, paperPlane, -9 + Int(25 * g), 1 + Int(18 * g * g)) }
    let down = (82..<102).contains(st), f: CGFloat = down ? min(1, CGFloat(st - 82) / 3) : (102..<106).contains(st) ? CGFloat(106 - st) / 4 : 0
    v.spin = .pi * f // on its back, legs in the air
    if down || (102..<104).contains(st) { stamp(&c, paperPlane, 31, 30) }
    if down && st < 96 { for (dx, dy) in [(-6, -2), (17, -4), (-3, -7), (14, -8), (5, -10)].enumerated().filter({ ($0.offset + st) % 2 == 0 }).map(\.element) { stamp(&c, ["C"], 12 + dx, 25 + dy) } }
    var rows = sprite(st < 12 ? "wide" : st < 28 ? "closed" : st < 82 ? "open" : down ? (st < 86 ? "wide" : "closed") : "happy", look: (28..<82).contains(st) ? 1 : 0, legs: down && st % 4 < 2 ? 1 : 0, blush: st >= 104)
    if (26..<32).contains(st) || ((50..<64).contains(st) && st % 4 < 2) { rows = dress(rows, buff) }
    return Beat(rows: rows, extra: st >= 104 ? centred(paperPlane) : [], prop: c.map { String($0) })
}

// The meeting scarf: in a meeting Clawd sits and knits, a row for every 10 minutes; when it ends, it puts the scarf on.
func knit(_ v: PetView, t: Int, rows n: Int) { // drawn over the sitting Clawd (bob = -size); the ball of wool shrinks as the scarf grows
    let z = v.size, ox = (W - 16 * z) / 2, oy = H - 9 * z
    v.pals.append((x: ox + 14 * z, y: oy + 2 * z, rows: t % 4 < 2 ? ["T..T", ".TT."] : [".TT.", "T..T"]))
    v.pals.append((x: ox + 15 * z, y: oy + 4 * z, rows: (0..<min(4, n)).map { $0 % 2 == 0 ? "RW" : "WR" }))
    if n > 4 { v.pals.append((x: ox + 17 * z, y: oy + 7 * z, rows: [String("RWRW".prefix((n - 4) * 2))])) }
    let r = max(1, 4 - n / 2), bx = ox + 25 * z, by = H - CGFloat(r) * S // the ball, in loose pixels
    for dy in -r...r { for dx in -r...r where dx * dx + dy * dy <= r * r { v.dots.append((x: bx + CGFloat(dx) * S, y: by + CGFloat(dy) * S - S, c: (dx + dy) % 3 == 0 && r > 1 ? "M" : "R")) } }
    for k in 1..<5 { let g = CGFloat(k) / 5; v.dots.append((x: ox + 17 * z + (bx - ox - 17 * z) * g, y: oy + 4 * z + (by - oy - 4 * z) * g + sin(g * .pi) * 2 * S, c: "R")) } // the thread
}
func scarfCostume(_ n: Int) -> Costume {
    Costume(map: [:], overlay: ["", "", "", "", "", "RWRWRWRWRWRWRWRW"] + (0..<min(4, max(2, n))).map { $0 % 2 == 0 ? ".........RW....." : ".........WR....." }, lines: [])
}
func scarfScene(_ st: Int, v: PetView, rows n: Int) -> Beat {
    Beat(rows: dress(sprite("happy", blush: true), scarfCostume(n)), extra: st < 12 && st % 2 == 0 ? sparkle : [], bob: st < 8 && st % 4 < 2 ? v.size * 2 : 0)
}

// MARK: round 6 (Clawd's workshop, picked 20 Nov, built 20 Nov)
// Clawd's window: focus camp (a solo focus block), the sprite pile-up (the last chat finished), the Friday show (Fridays 16:30).
let campLen = 40, pileLen = 112, showLen = 124
let tent = [".....D.....", "....NNN....", "...NNNNN...", "..NNNKNNN..", ".NNNKKKNNN.", "NNNKKKKKNNN"]
// Today's focus blocks (events with nobody else on them) from the widget's calendar copy, minutes since midnight.
// Only a copy written today counts, so yesterday's blocks never turn up; day-long ones are leave or all-day holds, not a sit by the fire.
func todaysFocus(path: String = NSHomeDirectory() + "/.checkin/cal-cache.json", now: Date = Date()) -> [[Int]] {
    guard let at = (try? FileManager.default.attributesOfItem(atPath: path))?[.modificationDate] as? Date, Calendar.current.isDate(at, inSameDayAs: now),
          let d = FileManager.default.contents(atPath: path), let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] else { return [] }
    return ((o["focus"] as? [[String: Any]]) ?? []).compactMap { f in
        guard let s = (f["s"] as? NSNumber)?.intValue, let e = (f["e"] as? NSNumber)?.intValue, e > s, e - s < 8 * 60 else { return nil }
        return [s, e]
    }
}
// MARK: Clawd jobs (Anne, 20 Nov 2026; built 23 Nov): meeting heads-up with two prep questions, focus guard, breather finder,
// shutdown nudge, project nudge. Unread results skipped: the chat files have no reliable "she's seen it" signal.
struct CalEvent { let s: Int, e: Int, t: String }
// Today's meetings with other people (cal-cache "events"), from a copy written today only, like todaysFocus.
func todaysEvents(path: String = NSHomeDirectory() + "/.checkin/cal-cache.json", now: Date = Date()) -> [CalEvent] {
    guard let at = (try? FileManager.default.attributesOfItem(atPath: path))?[.modificationDate] as? Date, Calendar.current.isDate(at, inSameDayAs: now),
          let d = FileManager.default.contents(atPath: path), let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] else { return [] }
    return ((o["events"] as? [[String: Any]]) ?? []).compactMap { f in
        guard let s = (f["s"] as? NSNumber)?.intValue, let e = (f["e"] as? NSNumber)?.intValue, e > s, e - s < 8 * 60 else { return nil }
        return CalEvent(s: s, e: e, t: f["t"] as? String ?? "meeting")
    }
}
// The meeting starting within 10 minutes that hasn't had its heads-up yet.
func nextHeadsUp(_ evs: [CalEvent], mins: Int, done: Set<String>) -> CalEvent? { evs.first { mins >= $0.s - 10 && mins < $0.s && !done.contains("\($0.s) \($0.t)") } }
// A back-to-back day (5 h or more of meetings between 08:00 and 17:00, no free stretch of 90 min): the breather on offer, (start, end).
// The longest free gap of 20 min or more before 13:00 if there is one (Anne's spec says morning), else the longest gap of 15 min or more.
func breatherGap(_ evs: [CalEvent], from: Int = 480, to: Int = 1020) -> (Int, Int)? {
    var busy = 0, cur = from, gaps: [(Int, Int)] = []
    for e in evs.sorted(by: { $0.s < $1.s }) where e.e > from && e.s < to {
        let s = max(e.s, from), en = min(e.e, to)
        if s > cur { gaps.append((cur, s)) }
        if en > cur { busy += en - max(s, cur); cur = en }
    }
    if to > cur { gaps.append((cur, to)) }
    let len = { (g: (Int, Int)) in g.1 - g.0 }
    guard busy >= 300, (gaps.map(len).max() ?? 0) < 90 else { return nil }
    let morning = gaps.filter { $0.0 < 780 }.map { ($0.0, min($0.1, 780)) }.filter { len($0) >= 20 }.max { len($0) < len($1) }
    return morning ?? gaps.filter { len($0) >= 15 }.max { len($0) < len($1) }
}
func hhmm(_ m: Int) -> String { String(format: "%02d:%02d", m / 60, m % 60) }
// The tracked project that's gone longest without a touch, if that's a week or more: (name, days).
func staleProject(_ ps: [[String: Any]], now: Date = Date()) -> (String, Int)? {
    let cut = ymdFormat.string(from: now - 7 * 86400)
    guard let p = ps.filter({ $0["status"] as? String == "tracked" && ($0["last_touched"] as? String ?? "9") <= cut }).min(by: { ($0["last_touched"] as? String ?? "") < ($1["last_touched"] as? String ?? "") }),
          let d = ymdFormat.date(from: p["last_touched"] as? String ?? "") else { return nil }
    return (p["name"] as? String ?? "a project", Calendar.current.dateComponents([.day], from: d, to: now).day ?? 7)
}
// To-dos planned or due today and not ticked, across the expeditions.
func todosLeft(_ ps: [[String: Any]], now: Date = Date()) -> Int {
    let today = ymdFormat.string(from: now)
    return ps.flatMap { $0["todos"] as? [[String: Any]] ?? [] }.filter { $0["done"] as? Bool != true && ($0["planned"] as? String == today || $0["due"] as? String == today) }.count
}
// Clawd puts its coat on and checks its watch: the right arm raised high with a 2x2 watch, and every other beat the left hand
// comes across to tap it (and leaves its usual spot), so the two frames are clearly different. Rows run 18 wide for the raised arm.
func wristTap(_ t: Int) -> [String] {
    var r = sprite("open", look: 1).map { $0 + ".." }
    func set(_ row: Int, _ col: Int, _ c: Character) { var a = Array(r[row]); a[col] = c; r[row] = String(a) }
    for c in 0..<16 where Array(r[4])[c] == "O" { set(4, c, "N") } // the coat: sleeves,
    for c in 0..<16 where Array(r[5])[c] == "O" { set(5, c, "N") } // body
    for row in 6...7 { for c in 2..<14 { set(row, c, "N") } }      // and hem
    set(4, 15, "N"); set(4, 16, "N"); for row in 2...3 { set(row, 16, "N") } // right sleeve up the side
    for (row, col) in [(0, 16), (0, 17), (1, 16), (1, 17)] { set(row, col, "Y") } // the watch, 2x2
    if (t / 3) % 2 == 0 { set(4, 0, "."); set(1, 14, "N"); set(1, 15, "O") } // the left hand over to tap it
    return r
}
// Clawd holds the stale project's flag out on a pole, the pennant flying over its head: (rows, rows above the head).
func holdFlag(_ rows: [String]) -> ([String], [String]) {
    var r = rows.map { $0.count < 18 ? $0 + String(repeating: ".", count: 18 - $0.count) : $0 }
    func set(_ row: Int, _ col: Int, _ c: Character) { var a = Array(r[row]); a[col] = c; r[row] = String(a) }
    set(4, 16, "O"); for row in 0..<r.count { set(row, 17, "D") }
    return (r, ["...........RRRRRRD", ".............RRRRD", "...............RRD", ".................D"])
}
func poleThrough(_ rows: [String]) -> [String] { rows.map { var a = Array($0.count < 18 ? $0 + String(repeating: ".", count: 18 - $0.count) : $0); a[17] = "D"; return String(a) } } // the pole runs on past the sprout and crown
let shhSign: [String] = { // "sh" on a little board, on a post above the tent pole
    let s5 = [".KK", "K..", ".K.", "..K", "KK."], h5 = ["K..", "K..", "KKK", "K.K", "K.K"] // a round s, so it doesn't read as a 5
    let w = { (x: String) in x.replacingOccurrences(of: ".", with: "W") }
    return ["KKKKKKKKKKK", "KWWWWWWWWWK"] + (0..<5).map { "KW" + w(s5[$0]) + "W" + w(h5[$0]) + "WK" } + ["KWWWWWWWWWK", "KKKKKKKKKKK", ".....D....."]
}()

// The camp, left of a sitting Clawd that sits 5 cells right of centre (cells 22 to 37): the tent (0 to 10), a wide low fire with logs
// (12 to 18, about 15 cells from Clawd's middle) and the toasting stick angled down from Clawd's arm over the fire. 22 cells, ending at Clawd's arm.
let campShift: CGFloat = 28 // 2 cells more than at first, so the tent clears the left edge
func campProp(t: Int, toast: Int, lit: Bool = true, tentUp: Bool = true, stick: Bool = true, shh: Bool = false) -> [String] { // toast: 0 white, 1 golden, 2 toasted
    var c = [[Character]](repeating: [Character](repeating: ".", count: 22), count: 9)
    if tentUp { stamp(&c, tent, 0, 3) }
    stamp(&c, ["TTTTTTT"], 12, 8); stamp(&c, [".A...A."], 12, 7) // the logs, crossed
    if lit { let f = t % 3; stamp(&c, [f == 0 ? ".RRYRR." : f == 1 ? ".RYRRR." : ".RRRYR."], 12, 7); stamp(&c, [f == 2 ? "..RYR.." : "..YRY.."], 12, 6); stamp(&c, ["C"], f == 1 ? 14 : 16, 5) }
    if stick { for (x, y) in [(21, 3), (20, 3), (19, 4), (18, 4)] { stamp(&c, ["T"], x, y) }; let m = toast == 0 ? "WW" : toast == 1 ? "BB" : "AA"; stamp(&c, [m, m], 16, 3) } // hand high, marshmallow low over the flames
    let rows = c.map { String($0) }
    return shh ? shhSign.map { $0 + String(repeating: ".", count: 11) } + rows.dropFirst(3) : rows // focus guard: the sign sits on the tent pole (rows 0 to 2 are empty sky)
}
// The block's over: Clawd eats the marshmallow, the fire goes out and the camp's packed away.
func campScene(_ st: Int, v: PetView) -> Beat {
    var c = blankGrid(); let ny = Int(H / S)
    v.shift = campShift
    if st < 30 { let p = campProp(t: st, toast: 2, lit: st < 8, stick: st < 2); for (j, r) in p.enumerated() { stamp(&c, [r], 0, ny - 9 + j) } } // then all packed away
    if (2..<5).contains(st) { stamp(&c, ["AA", "AA"], 17 + (st - 2) * 2, ny - 6) } // up to its mouth
    if (8..<20).contains(st) { for k in 0..<3 where (st + k) % 3 != 0 { stamp(&c, ["G"], 14 + k, ny - 3 - (st - 8) / 2 - k * 2) } } // smoke from the last of the fire
    let sitting = st < 30
    let rows = sprite((5..<8).contains(st) ? "closed" : st >= 8 ? "happy" : "open", look: -1, legs: sitting ? 2 : 0, blush: st >= 8)
    return Beat(rows: rows, extra: (8..<20).contains(st) && st % 4 < 2 ? sparkle : [], prop: c.map { String($0) }, bob: sitting ? -v.size : 0)
}

// The sprite pile-up: no chat working or waiting any more, so the chat sprites hop over one by one into a pyramid beside Clawd
// (3, then 2, then 1, two cells apart), it wobbles, and they all nap in the pile with Clawd. Drawn at the chat sprites' size (S),
// from where chatPals stands them, so it starts where they already are.
func pileScene(_ st: Int, v: PetView, n: Int) -> Beat {
    let z = v.size, ox = (W - 16 * z) / 2, ground = H - 3 * S, asleep = st >= 80, px = ox + 16 * z + 3 * S
    let wob: CGFloat = (50..<70).contains(st) ? (sin(CGFloat(st) / 2) * 2).rounded() : 0 // the pile sways, not turns, so the pixels stay square
    func put(_ rows: [String], _ x: CGFloat, _ y: CGFloat) { for (j, r) in rows.enumerated() { for (i, ch) in r.enumerated() where ch != "." { v.dots.append((x: x.rounded() + CGFloat(i) * S, y: y.rounded() + CGFloat(j) * S, c: ch)) } } }
    let spot: [(CGFloat, CGFloat)] = [(px - 3 * S, ground), (px + 2 * S, ground), (px + 7 * S, ground), (px - 0.5 * S, ground - 3 * S), (px + 4.5 * S, ground - 3 * S), (px + 2 * S, ground - 6 * S)] // against Clawd's arm, 4 cells from the right edge like the signs
    for i in 0..<min(n, 6) {
        let right = i % 2 == 1, k = CGFloat(i / 2), hx = right ? ox + 16 * z + 3 * S + k * 5 * S : ox - 6 * S - k * 5 * S
        guard hx >= 0 && hx + 3 * S <= W else { continue }
        let hop = 34 + i * 5, row = CGFloat(i < 3 ? 0 : i < 5 ? 1 : 2), tx = spot[i].0 + wob * row, ty = spot[i].1
        var x = hx, y = ground
        if st < hop { y -= abs(sin(CGFloat(st) * 1.1 + CGFloat(i))) * 4 } // done and waiting: a little bounce
        else if st < hop + 5 { let g = CGFloat(st - hop) / 5; x = hx + (tx - hx) * g; y = ground + (ty - ground) * g - sin(g * .pi) * 30 }
        else { x = tx; y = ty }
        put(asleep ? ["SSS", "GGG", "SSS"] : dustBunny, x, y) // asleep: eyes shut, a flat line
    }
    if asleep { v.zzz = st }
    let rows = sprite(asleep ? "closed" : st >= 34 ? "wide" : "happy", look: st >= 34 && !asleep ? 1 : 0, legs: asleep ? 2 : 0)
    return Beat(rows: rows, bob: asleep ? -z : 0)
}

// The Friday show (Fridays 16:30): a cartwheel for three dust bunny fans, who hold up the week: days checked in, to-dos ticked, wins.
let digits3x5 = [["KKK", "K.K", "K.K", "K.K", "KKK"], [".K.", "KK.", ".K.", ".K.", "KKK"], ["KKK", "..K", "KKK", "K..", "KKK"], ["KKK", "..K", ".KK", "..K", "KKK"], ["K.K", "K.K", "KKK", "..K", "..K"],
                 ["KKK", "K..", "KKK", "..K", "KKK"], ["KKK", "K..", "KKK", "K.K", "KKK"], ["KKK", "..K", "..K", ".K.", ".K."], ["KKK", "K.K", "KKK", "K.K", "KKK"], ["KKK", "K.K", "KKK", "..K", "KKK"]]
// A cream board, 7 cells wide whatever the number (99 at most), the number over a little picture saying what it counts:
// a calendar page with two rings and a grid (days), a check mark (to-dos), a cup (wins). The fan holding it stands right under it.
let signIcons = [["RKRKR", "RRRRR", "KBKBK", "BKBKB"], ["....g", "...gB", "gBgBB", "BgBBB"], ["YYYYY", ".YYY.", "..Y..", ".YYY."]]
func showSign(_ n: Int, icon: Int) -> [String] {
    let ds = String(min(99, max(0, n))).compactMap { $0.wholeNumberValue }.map { digits3x5[$0] }
    let num = (0..<5).map { j in ds.map { $0[j] }.joined(separator: ".").replacingOccurrences(of: ".", with: "B") }
    let pad = (7 - num[0].count) / 2, edge = String(repeating: "B", count: 7)
    return [edge] + num.map { String(repeating: "B", count: pad) + $0 + String(repeating: "B", count: 7 - $0.count - pad) } + [edge]
        + signIcons[icon % 3].map { "B" + $0.replacingOccurrences(of: ".", with: "B") + "B" } + [edge]
}
// This week (from Monday): days with a check-in, to-dos ticked (the widget logs each as a win) and missions done.
func weekStats(now: Date = Date()) -> (days: Int, todos: Int, wins: Int) {
    let wk = weekKey(now)
    let rows = { (p: String) in ((try? String(contentsOfFile: p, encoding: .utf8)) ?? "").split(separator: "\n")
        .compactMap { (try? JSONSerialization.jsonObject(with: Data($0.utf8))) as? [String: Any] }.filter { ($0["date"] as? String ?? "") >= wk } }
    let log = rows(logPath)
    return (Set(log.compactMap { $0["date"] as? String }).count, rows(NSHomeDirectory() + "/.checkin/wins.jsonl").count, log.filter { $0["mission_done"] as? String == "done" }.count)
}
func showLine(_ st: Int, _ w: (days: Int, todos: Int, wins: Int)) -> String? {
    if (84..<100).contains(st) { return "\(w.days) days. \(w.todos) to-dos. \(w.wins) wins" } // the signs, left to right, as their pictures show
    return sceneLine("show", st)
}
func showScene(_ st: Int, v: PetView, week: (days: Int, todos: Int, wins: Int)) -> Beat {
    var c = blankGrid(); let ny = Int(H / S), z = v.size
    for (k, sx) in [21, 30, 39].enumerated() { // three signs, the same height, two cells apart, four from the right edge; the first a cell clear of Clawd
        let cheer = (56..<74).contains(st) && (st + k) % 4 < 2, up = 74 + k * 4
        stamp(&c, dustBunny, sx + 2, ny - 3 - (cheer ? 1 : 0))
        if st >= up { let s = showSign([week.days, week.todos, week.wins][k], icon: k); stamp(&c, s, sx, ny - 3 - s.count + (st < up + 4 ? 2 : 0)) }
    }
    var rows = sprite("open", look: 1), bob: CGFloat = 0, extra: [String] = ["", "", ""] // blank rows lift the bubble clear of the signs
    v.shift = -60 // Clawd at cells 2 to 17; the cartwheel ends at 4 to 19, a cell clear of the first sign
    if (14..<22).contains(st) { rows = sprite("closed", look: 1, legs: 2); bob = -z }
    else if (22..<46).contains(st) { let k = CGFloat(st - 22) / 24; v.shift = ((-60 + 8 * k) / S).rounded() * S; v.spin = k * 2 * .pi; bob = (sin(k * .pi) * 22).rounded(); rows = dress(sprite("wide", look: 1, legs: 1), buff) }
    else if st >= 46 {
        v.shift = -52; rows = sprite("happy", look: 1, blush: true); if st < 60 { rows = dress(rows, buff) }
        if (100..<122).contains(st) && st % 12 < 6 { rows = sprite("closed", look: 1, blush: true); bob = -z } // the bow
    }
    if (46..<56).contains(st) && st % 2 == 0 { extra = sparkle + [""] }
    return Beat(rows: rows, extra: extra, prop: c.map { String($0) }, bob: bob)
}


// The house scenes. Coordinates are the house window's cells (50 x 35): house at 17 to 32, its door at 27 to 29, the sapling at 10, the postbox at 35.
func cell(_ x: Int, _ y: Int, _ w: Int = 1, _ h: Int = 1, _ c: NSColor) { c.setFill(); NSRect(x: CGFloat(x) * S, y: CGFloat(y) * S, width: CGFloat(w) * S, height: CGFloat(h) * S).fill() }
func paint(_ rows: [String], _ x: Int, _ y: Int, _ alpha: CGFloat = 1) { for (j, row) in rows.enumerated() { for (i, ch) in row.enumerated() { if let c = colors[ch] { cell(x + i, y + j, 1, 1, c.withAlphaComponent(alpha)) } } } }
func clawdAt(_ rows: [String], centre: Int, lift: Int = 0) { paint(rows, centre - 8, gy - 10 - lift) }
func openDoor() { cell(hx + 10, gy - 5, 3, 5, rgb(0xf3d9a0)); cell(hx + 13, gy - 5, 1, 5, colors["T"]!) }
let wateringCan = ["L..", "LLL", "LLL"], bundle = ["TT", "TT"], mapJar = [".TTT.", "lPCWl", "lCWPl", "lPCWl", ".lll."]
let mapPieces = [["kk", "DD", "kk"], ["kk", "Dk", "kD"], ["kk", "kk", "DD"], ["kk", "kD", "Dk"], ["RkR", "kRk", "RkR"]] // a path across the board; the fifth has the X
func visitorArt(_ kind: Int, eyesShut: Bool = false, walking: Bool = false) -> [String] { // four rows sitting, so the roof spot stays clear of the souvenirs
    switch kind % 4 {
    case 0: return [".LLLLLLLL.", eyesShut ? ".LKKLLKKL." : ".LKLLLLKL.", "LLLLLLLLLL", ".LLLLLLLL."] + (walking ? ["..L.L..L.L"] : []) // Clawd's little cousin
    case 1: return ["..TTTT...K", ".TAAAAT..k", ".TATTAT..k", "kkkkkkkkkk"] // a snail
    case 2: return ["G...G....", "GGGGG...G", eyesShut ? "GDGDG..G." : "GKGKG..G.", "GGGGGGGG."] + (walking ? ["G.G..G.G."] : []) // a kitten
    default: return ["SSS.SSS.SSS", eyesShut ? "SSS.SSS.SSS" : "WSW.WSW.WSW", "SSS.SSS.SSS"] // a dust bunny family
    }
}
let visitorLines = ["cousin! here all week?", "a snail! here all week?", "a kitten! here all week?", "bunny family! all week?"]
func visitorSpot(_ s: HouseState, _ rows: [String]) -> (x: Int, y: Int) { s.visitorRoof ? (18, 27 - rows.count) : (35, 26 - rows.count) } // the roof, or the postbox's top when today's surprise has the roof
func drawBoard(_ n: Int) { // the treasure map's board, right of the postbox: a piece per morning check-in
    cell(46, gy - 8, 1, 8, colors["T"]!); cell(38, gy - 13, 11, 1, colors["T"]!); cell(38, gy - 12, 11, 3, colors["B"]!)
    for k in 0..<min(n, 5) { paint(mapPieces[k], 38 + k * 2, gy - 12) }
}
// Where Clawd (or whoever's talking) stands in a scene, for the bubble: its centre cell and how high it is.
func houseSpeaker(_ name: String, _ f: Int, _ s: HouseState) -> (centre: Int, lift: Int) {
    switch name {
    case "leave": return (f < 84 ? 20 : 20 + (f - 84) / 3, 0)
    case "visitorIn": return (30, 0)
    case "visitorOut": let p = visitorSpot(s, visitorArt(s.visitor)); return f < 8 ? (p.x + 5, gy - p.y - 10 + 4) : (20, 0)
    case "piece": return (20, 0)
    case "dig": return (21, 6)
    default: return (25, 0)
    }
}
func houseLine(_ name: String, _ f: Int, piece: Int, visitor: Int) -> String? {
    if name == "piece" { return (2..<16).contains(f) ? [1: "a map piece? for us?", 3: "three pieces. a path!", 5: "x marks the sapling!"][piece] : nil }
    if name == "visitorIn" { return (18..<34).contains(f) ? visitorLines[visitor % 4] : nil }
    return sceneLine(name, f)
}
func sceneWindow(_ s: HouseState) -> [String]? { // the house window's two rows during a scene (nil: as usual)
    let f = s.hf, face = ["OKO", "OOO"], empty = ["KKK", "KKK"]
    switch s.hs {
    case "leave": return f < 8 ? ["NNN", "NNN"] : f < 16 ? face : empty
    case "visitorIn": return s.clawdHome && (f < 12 || f >= 40) ? face : empty
    case "visitorOut": return (20..<30).contains(f) ? ["KOK", "OKO"] : s.clawdHome ? face : nil
    case "piece": return s.clawdHome && (3..<9).contains(f) ? ["KOK", "OKO"] : nil
    case "dig": return f < 6 && s.clawdHome ? face : ["KKK", "KKK"]
    default: return nil
    }
}
func drawHouseScene(_ s: HouseState) {
    let f = s.hf, k = { (a: Int, b: Int) in Double(f - a) / Double(b - a) }
    func lerp(_ a: Double, _ b: Double, _ g: Double) -> Int { Int((a + (b - a) * min(1, max(0, g))).rounded()) }
    switch s.hs {
    case "leave": // curtains open, out the door, water the sapling, a dust bunny brings the backpack, off to the right
        if (16..<24).contains(f) || (50..<84).contains(f) { openDoor() }
        if (44..<52).contains(f) { for (dx, dy) in [(-2, -3), (2, -4), (0, -6)] where (f + dx) % 2 == 0 { cell(10 + dx, gy - 6 + dy, 1, 1, colors["C"]!) } }
        if f >= 16 {
            let x = f < 26 ? lerp(28, 20, k(16, 26)) : f < 84 ? 20 : lerp(20, 38, k(84, 110)), walking = f < 26 || (84..<110).contains(f)
            var r = sprite(f < 30 ? "closed" : (66..<84).contains(f) ? "happy" : "open", look: f < 66 ? -1 : 1, legs: walking ? (f / 2) % 2 : 0, blush: (66..<84).contains(f))
            if f >= 66 { r = dress(r, backpack) }
            clawdAt(r, centre: x)
            if (52..<82).contains(f) { // the dust bunny brings the backpack out, clear of Clawd's side, then hops back in
                let sx = f < 64 ? lerp(30, 28, k(52, 64)) : f < 70 ? 28 : lerp(28, 30, k(70, 80)), sy = gy - 3 - Int(abs(sin(Double(f) * 1.2)) * 2)
                paint(dustBunny, sx, sy); if f < 66 { cell(sx, sy - 2, 3, 2, colors["N"]!) }
            }
            if (30..<48).contains(f) { paint(wateringCan.map { String($0.reversed()) }, x - 10, gy - 10); for j in 0..<3 where (f + j) % 2 == 0 { cell(9 + j, gy - 7 + (f + j * 2) % 3, 1, 1, rgb(0xd7e6f5)) } } // the can tipped over the sapling
        }
    case "visitorIn": // the visitor walks in with a bundle, Clawd steps out to say hello, the visitor hops up to its spot
        if (12..<40).contains(f) { openDoor() }
        if (12..<40).contains(f) { let x = f < 18 ? lerp(28, 30, k(12, 18)) : f < 34 ? 30 : lerp(30, 28, k(34, 40)); clawdAt(sprite("happy", look: 1, legs: f < 18 || f >= 34 ? (f / 2) % 2 : 0, blush: true), centre: x) }
        let rest = visitorArt(s.visitor), p = visitorSpot(s, rest)
        if f < 28 { let walk = visitorArt(s.visitor, walking: f < 16 && f % 2 == 0); let x = lerp(52, 40, k(0, 16)); paint(walk, x, gy - walk.count); if s.visitor % 4 != 3 { paint(bundle, x - 2, gy - 3) } }
        else if f < 36 { let g = k(28, 36); paint(rest, lerp(40, Double(p.x), g), lerp(Double(gy - rest.count), Double(p.y), g) - Int(sin(g * .pi) * 6)) }
        else { paint(visitorArt(s.visitor, eyesShut: f % 14 == 0), p.x, p.y) }
    case "visitorOut": // Friday: a wave, a hop down, off to the left
        let rest = visitorArt(s.visitor), p = visitorSpot(s, rest)
        if f < 8 { paint(rest, p.x, p.y - (f % 4 < 2 ? 1 : 0)) }
        else if f < 16 { let g = k(8, 16); paint(rest, lerp(Double(p.x), 6, g), lerp(Double(p.y), Double(gy - rest.count), g) - Int(sin(g * .pi) * 5)) }
        else if f < 32 { let walk = visitorArt(s.visitor, walking: f % 2 == 0); paint(walk, lerp(6, -12, k(16, 32)), gy - walk.count) }
    case "piece": // a new piece flutters down onto the board
        drawBoard(s.map)
        let n = min(s.map, 4), sx = 38 + n * 2, sy = gy - 12
        if f < 7 { paint(mapPieces[n], sx + Int((sin(Double(f) * 1.4) * 2 * (1 - k(0, 7))).rounded()), lerp(0, Double(sy), k(0, 7))) }
        else { paint(mapPieces[n], sx, sy); if f < 16 { for (dx, dy) in [(-1, -2), (3, -1), (1, -3)] where (f + dx) % 2 == 0 { cell(sx + dx, sy + dy, 1, 1, colors["C"]!) } } }
    case "dig": // out the door, over to the sapling, dig, and up comes a jar of sweets
        drawBoard(5)
        if f < 10 { openDoor() }
        let x = f < 14 ? lerp(28, 21, k(2, 14)) : 21, digging = (14..<30).contains(f)
        if f >= 16 { cell(11, gy - 1, 3, 1, rgb(0x4a3524)) }
        if digging { for j in 0..<4 where (f + j) % 3 != 0 { cell(10 + (f * 3 + j * 5) % 5, gy - 2 - (f + j * 2) % 4, 1, 1, colors["T"]!) } }
        if (30..<34).contains(f) { paint(mapJar, 10, lerp(Double(gy - 1), Double(gy - 7), k(30, 34))) }
        var r = sprite(digging ? "closed" : f >= 30 ? "happy" : "open", look: -1, legs: f < 14 ? (f / 2) % 2 : 0, blush: f >= 30)
        if f >= 34 { r = dress(r, buff); paint(mapJar, x - 3, gy - 16); if f < 44 { for (dx, dy) in [(-5, -14), (3, -15), (-1, -18)] where (f + dx) % 2 == 0 { cell(x + dx, gy + dy, 1, 1, colors["C"]!) } } }
        clawdAt(r, centre: x + (digging && f % 4 < 2 ? 1 : 0))
    default: break
    }
}
// The full moon, from the date: a mean lunar month from a known new moon (6 Jan 2000, 18:14 UTC). The night nearest full, at 21:00.
// ponytail: mean cycle only, so it can land a night either side of the true full moon; use a proper ephemeris if that ever matters
func fullMoonNight(_ d: Date = Date()) -> Bool {
    guard let nine = Calendar.current.date(bySettingHour: 21, minute: 0, second: 0, of: d) else { return false }
    let age = (nine.timeIntervalSince1970 - 947182440) / 86400
    let phase = age.truncatingRemainder(dividingBy: 29.530588853)
    return abs(phase - 14.765) < 0.5
}
func weekKey(_ d: Date = Date()) -> String { // this week's Monday (yyyy-MM-dd); Saturday and Sunday belong to the week before
    let c = Calendar.current, wd = c.component(.weekday, from: d)
    return ymdFormat.string(from: c.date(byAdding: .day, value: -((wd + 5) % 7), to: c.startOfDay(for: d))!)
}
func amDays(since: String) -> Int { // morning check-ins on different days from `since` on: the map's pieces
    Set(((try? String(contentsOfFile: logPath, encoding: .utf8)) ?? "").split(separator: "\n")
        .compactMap { (try? JSONSerialization.jsonObject(with: Data($0.utf8))) as? [String: Any] }
        .filter { $0["slot"] as? String == "am" }.compactMap { $0["date"] as? String }.filter { $0 >= since }).count
}

// MARK: home scene: when Clawd goes home it becomes the house on your desktop (transparent, no panel), with small
// details around it: a prop for the expedition's current place (same 7-day streak places as the widget's postcards),
// the southern-hemisphere season, moon and smoke for the time of day, where you are (Wi-Fi) and souvenirs on a line.
// Click the house to bring Clawd out.
func rgb(_ h: UInt32) -> NSColor { NSColor(srgbRed: CGFloat(h >> 16 & 255) / 255, green: CGFloat(h >> 8 & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: 1) }
struct HouseState: Equatable { var biome = "mountains", hour = 12.0, month = 10, place = "", t = 0, clawdHome = true, souvenirs: [Int] = []
    var wish = -1, roofStar = false, rain = false, f = 0, surprise: SpriteDraw? = nil // Clawd's workshop: shooting-star frame, star on the chimney, rain; f = 8 fps frame while animating
    var sapling = 0 // the sapling's size: the streak milestone it has grown to (7, 14 or 21)
    var hs = "", hf = -1, visitor = -1, visitorRoof = true, map = 0, jar = false, fullMoon = false } // rounds 4 and 5: a scene and its frame; the week's visitor and its spot; map pieces up; dug today; full-moon night
let gy = Int(H / S), hx = 17, bx = 39 // ground = bottom of Clawd's window; house column; bx = where the rain puddles, right of the postbox (50 x 35 cells)

func drawHome(_ s: HouseState) {
    func px(_ x: Int, _ y: Int, _ w: Int = 1, _ h: Int = 1, _ c: NSColor) { c.setFill(); NSRect(x: CGFloat(x) * S, y: CGFloat(y) * S, width: CGFloat(w) * S, height: CGFloat(h) * S).fill() }
    let season = [12, 1, 2].contains(s.month) ? "summer" : [3, 4, 5].contains(s.month) ? "autumn" : [6, 7, 8].contains(s.month) ? "winter" : "spring"
    let night = s.hour < 5.5 || s.hour >= 20
    // the place's prop, on the left
    switch s.biome {
    case "forest": px(6, gy - 2, 1, 2, rgb(0x6b4a2b)); for (k, w) in [1, 3, 5, 3, 5, 7].enumerated() { px(6 - w / 2, gy - 10 + k, w, 1, rgb(k % 2 == 0 ? 0x2f6b3c : 0x3d8049)) }
    case "desert": px(6, gy - 7, 2, 7, rgb(0x4f8a3a)); px(4, gy - 5, 2, 1, rgb(0x4f8a3a)); px(4, gy - 6, 1, 1, rgb(0x4f8a3a)); px(8, gy - 4, 2, 1, rgb(0x4f8a3a)); px(9, gy - 5, 1, 1, rgb(0x4f8a3a))
    case "snow": px(4, gy - 3, 3, 3, rgb(0xf4f8fc)); px(5, gy - 5, 1, 2, rgb(0xf4f8fc)); px(5, gy - 5, 1, 1, rgb(0x3a2a20)); px(7, gy - 3, 1, 1, rgb(0xd9772b))
    case "coast":
        for k in 0..<7 { px(7 - k / 3, gy - 1 - k, 1, 1, rgb(0x8a6a44)) }
        px(3, gy - 8, 3, 1, rgb(0x3d8049)); px(6, gy - 9, 3, 1, rgb(0x3d8049)); px(4, gy - 9, 2, 1, rgb(0x3d8049)); px(2, gy - 7, 1, 1, rgb(0x3d8049)); px(8, gy - 8, 1, 1, rgb(0x3d8049))
    default: for k in 0..<6 { px(6 - k, gy - 6 + k, 2 * k + 1, 1, rgb(k < 2 ? 0xeef2f7 : 0x6b7a92)) } // a little snow-tipped peak
    }
    // where you are (Wi-Fi), just left of the house
    switch s.place {
    case "home": px(12, gy - 1, 4, 1, rgb(0x8a5a3c)); px(13, gy - 2, 1, 1, rgb(0xf6b7c8)); px(15, gy - 2, 1, 1, rgb(0xf6b7c8)) // mat and slippers
    case "office", "unknown":
        px(14, gy - 5, 1, 5, rgb(0x6b4a2b)); px(12, gy - 8, 5, 3, rgb(0xf1e4c3))
        if s.place == "office" { px(13, gy - 7, 3, 1, rgb(0x3a2a20)) } else { px(14, gy - 7, 1, 1, rgb(0xc33a2e)) } // "gone to work" / "?"
    default: px(12, gy - 4, 4, 4, rgb(0x9b5a2e)); px(13, gy - 5, 2, 1, rgb(0x3a2a20)); px(12, gy - 2, 4, 1, rgb(0xd9a35b)) // suitcase: out and about
    }
    // the sapling, just right of the place's prop: small at 7, bigger at 14, a young tree at 21
    let trunk = rgb(0x5a3a22), leaf = colors["g"]!, light = rgb(0x6fb24f)
    if s.sapling >= 21 { px(10, gy - 6, 1, 5, trunk); px(9, gy - 9, 3, 3, leaf); px(10, gy - 10, 1, 1, light); px(9, gy - 8, 1, 1, light) } // x 9-11: clear of the office sign
    else if s.sapling >= 14 { px(10, gy - 5, 1, 4, trunk); px(9, gy - 7, 3, 2, leaf); px(10, gy - 8, 1, 1, light) }
    else if s.sapling >= 7 { px(10, gy - 4, 1, 3, trunk); px(9, gy - 5, 1, 1, leaf); px(11, gy - 5, 1, 1, leaf); px(10, gy - 6, 1, 1, light) }
    // the house, with Clawd at the window; snow on the roof in winter or in the snowy pass
    let win = sceneWindow(s)
    for (j, row) in house.enumerated() { // Clawd's face at the window when it's in; an empty window (lit after dark) when it's out
        for (i, ch) in row.enumerated() {
            var c: Character = (5...6).contains(j) && (2...4).contains(i) && !s.clawdHome ? (night || s.hour >= 17.5 ? "C" : "K") : ch
            if s.clawdHome && (5...6).contains(j) && (2...4).contains(i) {
                if (12..<22).contains(s.wish) { c = Array(j == 5 ? "KOK" : "OKO")[i - 2] } // a gasp at the shooting star
                else if (22..<28).contains(s.wish) && s.wish % 2 == 0 { c = Array(j == 5 ? "COC" : "CCC")[i - 2] } // the window lights up twice
                else if s.rain && j == 6 { c = "T" } // a mug of cocoa while it rains
            }
            if let w = win, (5...6).contains(j) && (2...4).contains(i) { c = Array(w[j - 5])[i - 2] } // a scene's window: curtains, a gasp, lit
            if let col = colors[c] { px(hx + i, gy - 10 + j, 1, 1, col) }
        }
    }
    for x in stride(from: 1, to: 50, by: 3) where !(hx...hx + 15).contains(x) { // grass tufts along the ground
        px(x, gy - 1, 1, 1, rgb(0x5f9e45)); if x % 2 == 0 { px(x + 1, gy - 2, 1, 2, rgb(0x6fb24f)) }
    }
    if season == "winter" || s.biome == "snow" { px(hx + 6, gy - 10, 4, 1, rgb(0xf4f8fc)); px(hx + 4, gy - 9, 8, 1, rgb(0xf4f8fc)); px(hx + 2, gy - 8, 12, 1, rgb(0xf4f8fc)) }
    if s.hour >= 6 && s.hour < 10 || s.hour >= 17 && s.hour < 22 || season == "winter" || s.rain { // chimney smoke
        for k in 0..<3 { let r = (s.t / 2 + k * 3) % 9; px(hx + 12 + (r / 3) % 2, gy - (s.roofStar || s.wish > 14 ? 15 : 12) - r, 2, 1, NSColor(white: 0.85, alpha: 1 - CGFloat(r) / 10)) }
    }
    if night && s.fullMoon { // full-moon night: the whole moon, with a soft halo
        for dy in -4...4 { for dx in -4...4 where dx * dx + dy * dy <= 16 && dx * dx + dy * dy > 6 { px(47 + dx, gy - 24 + dy, 1, 1, rgb(0xf3eccf).withAlphaComponent(0.22)) } }
        px(46, gy - 26, 3, 1, rgb(0xf3eccf)); px(45, gy - 25, 5, 3, rgb(0xf3eccf)); px(46, gy - 22, 3, 1, rgb(0xf3eccf)); px(46, gy - 24, 1, 1, rgb(0xe0d8b8)); px(48, gy - 23, 1, 1, rgb(0xe0d8b8)) }
    if night { if !s.fullMoon { px(41, gy - 22, 1, 3, rgb(0xf3eccf)); px(40, gy - 21, 3, 1, rgb(0xf3eccf)); px(42, gy - 22, 1, 1, rgb(0xf3eccf)) }; for (x, y) in [(31, gy - 24), (45, gy - 18), (12, gy - 20)] where (x + s.t / 2) % 5 != 0 { px(x, y, 1, 1, rgb(0xfff4c2)) } }
    // souvenirs on a line over the house (newest 12)
    if !s.souvenirs.isEmpty {
        px(0, gy - 18, 50, 1, rgb(0xb8a27a))
        for (k, it) in s.souvenirs.suffix(12).enumerated() {
            let x = 1 + k * 4
            px(x + 1, gy - 17, 1, 1, rgb(0xb8a27a)) // a string, same as the line, so it shows on any wallpaper
            for (j, row) in souvenirArt[it % souvenirArt.count].art.enumerated() { for (i, ch) in row.enumerated() { if let col = colors[ch] { px(x + i, gy - 16 + j, 1, 1, col) } } }
        }
    }
    if s.place == "home" && (s.hour >= 18 || s.hour < 5) { // fireflies round the house on evenings in
        for k in 0..<6 where (s.t + k * 2) % 5 != 0 { px((k * 9 + s.t / 3 + k * k) % 48 + 1, gy - 3 - (k * 5 + s.t / 2) % 9, 1, 1, rgb(0xf9e27a)) }
    }
    // wishing star: a shooting star crosses the night sky, then a little star sits on the chimney till morning
    if s.wish >= 0 && s.wish <= 14 {
        let hx0 = 48 - Double(s.wish) * 2.4, hy0 = Double(gy - 28) + Double(s.wish) * 0.8
        for k in stride(from: 5, through: 0, by: -1) {
            px(Int(hx0 + Double(k) * 2.4), Int(hy0 - Double(k) * 0.8), k == 0 ? 2 : 1, 1, (k == 0 ? NSColor.white : rgb(0xfff4c2)).withAlphaComponent(k == 0 ? 1 : 0.55 - CGFloat(k) * 0.09))
        }
    }
    let landY = s.wish > 14 && s.wish < 19 ? gy - 18 + s.wish - 15 : gy - 14 // drops onto the chimney over 4 frames
    if s.roofStar || s.wish > 14, s.wish > 14 || (s.t + 1) % 6 != 0 { for (j, row) in starSweet.enumerated() { for (i, ch) in row.enumerated() { if let col = colors[ch] { px(hx + 11 + i, landY + j, 1, 1, col) } } } }
    // rainy window: clouds, rain that stops on the roofs, a puddle, steam off Clawd's cocoa
    if s.rain {
        for (x, y, w) in [(4, gy - 31, 14), (26, gy - 33, 18)] { let o = (s.f / 10) % 50; px((x + o) % 50, y + 1, w, 2, rgb(0xd5dae0)); px((x + o + 3) % 50, y, w - 6, 1, rgb(0xe3e7eb)) }
        for k in 0..<22 {
            let x = (k * 23 + 7) % 50, y = ((k * 11) + s.f * (3 + k % 3) / 2) % (gy + 4) - 4
            let stop = (hx + 1...hx + 14).contains(x) ? gy - 10 : gy - 1
            if y < stop - 1 { px(x, y, 1, 2, rgb(0xd7e6f5).withAlphaComponent(0.7)) } else if y < stop + 1 { px(x - 1, stop - 1, 3, 1, rgb(0xd7e6f5).withAlphaComponent(0.7)) }
        }
        let pud = (s.f / 4) % 3; px(bx + 5 - pud, gy - 1, 6 + pud * 2, 1, rgb(0x7fa3c9))
        if s.clawdHome { for k in 0..<3 { let r = (s.f / 2 + k * 3) % 8; px(hx + 3 + r % 2, gy - 6 - r / 2, 1, 1, NSColor(white: 1, alpha: 0.8 - CGFloat(r) / 10)) } }
    }
    // the season, on the right
    switch season {
    case "spring": px(43, gy - 3, 5, 3, rgb(0x4f9a3c)); for (x, y) in [(43, gy - 3), (45, gy - 4), (47, gy - 3), (44, gy - 2), (46, gy - 1)] { px(x, y, 1, 1, rgb(0xf6b7c8)) }
    case "summer": px(45, gy - 6, 1, 6, rgb(0x3f7d2c)); px(44, gy - 8, 3, 2, rgb(0xf5c542)); px(45, gy - 7, 1, 1, rgb(0x6b4a2b))
    case "autumn": px(45, gy - 4, 1, 4, rgb(0x6b4a2b)); px(43, gy - 8, 5, 4, rgb(0xd9772b)); for k in 0..<2 { px(42 + (k * 4 + s.t / 3) % 7, gy - 4 + (s.t + k * 3) % 4, 1, 1, rgb(0xe8a03a)) }
    default: if s.biome != "desert" { for k in 0..<8 { px((k * 13 + s.t / 2) % 50, (k * 7 + s.t) % (gy - 2), 1, 1, rgb(0xffffff)) } } // falling snow
    }
    // the postbox, drawn last so the puddle, rain, leaves and snow stay clear of it
    for (j, row) in postbox.enumerated() { for (i, ch) in row.enumerated() { if let col = colors[ch] { px(pbx + i, gy - postbox.count + j, 1, 1, col) } } }
    if let d = s.surprise, d.alpha > 0 { // today's surprise, in its safe spot; sparkles round it for a moment after a click
        for (j, row) in d.rows.enumerated() { for (i, ch) in row.enumerated() { if let col = colors[ch] { px(d.x + i, d.y + j, 1, 1, col.withAlphaComponent(d.alpha)) } } }
        if d.sparkle >= 0 { let w = d.rows.map(\.count).max() ?? 1, cx = d.x + w / 2, cy = d.y + d.rows.count / 2
            for (k, (dx, dy)) in [(0, -d.rows.count / 2 - 2), (w / 2 + 2, 0), (0, d.rows.count / 2 + 2), (-w / 2 - 2, 0)].enumerated() where (k + d.sparkle) % 4 != 0 {
                let x = cx + dx, y = cy + dy; if !offLimits(x, y) { px(x, y, 1, 1, colors["C"]!) } } }
    }
    // rounds 4 and 5: the map board (and today's dig hole), the week's visitor, then a scene in front of everything
    if s.hs != "piece" && s.hs != "dig" { if s.jar { drawBoard(5); cell(11, gy - 1, 3, 1, rgb(0x4a3524)) } else if s.map > 0 { drawBoard(s.map) } }
    if s.visitor >= 0 && s.hs != "visitorIn" && s.hs != "visitorOut" { let r = visitorArt(s.visitor, eyesShut: (13..<15).contains(Int(s.hour)) || s.t % 9 == 0); let p = visitorSpot(s, r); paint(r, p.x, p.y) } // drowsy after lunch
    if s.hf >= 0 { drawHouseScene(s) }
}

// MARK: daily surprise: one small new thing around the house each workday, written overnight to ~/.claude-pet/surprises/<date>.json.
// It sits in one of three safe spots (sky, roof, doorstep) and never touches the house, postbox, souvenir line, smoke or props: a file
// that breaks a rule is ignored. Hover for its line, click for one small thing, right-click for "more like this" / "not this",
// which adds a line to the Clawd workshop's taste.md. A missed surprise just goes at midnight.
let surpriseDir = NSHomeDirectory() + "/.claude-pet/surprises/"
let tasteFile = NSHomeDirectory() + "/.clawd/taste.md"
let spots: [String: (x: ClosedRange<Int>, y: ClosedRange<Int>)] = ["sky": (1...48, 1...15), "roof": (16...27, 23...26), "doorstep": (32...34, 29...33)]
struct Surprise {
    var name = "", kind = "", spot = "", x = 0, y = 0, art: [String] = [], stages: [Int] = [], stageArt: [[String]] = []
    var hidden = "no", move = "none", hover = "", clickLine = "", clickArt: [String] = [], sparkle = false
    var from = 6 * 60, until = 24 * 60 - 1, needs = ""
}
struct SpriteDraw: Equatable { var x = 0, y = 0, rows: [String] = [], alpha = 1.0, sparkle = -1 }
func parseSurprise(_ o: [String: Any]) -> Surprise {
    let mins = { (k: String, d: Int) -> Int in
        let p = (o[k] as? String ?? "").split(separator: ":").compactMap { Int($0) }; return p.count == 2 ? p[0] * 60 + p[1] : d }
    let click = o["click"] as? [String: Any] ?? [:]
    return Surprise(name: o["name"] as? String ?? "", kind: o["kind"] as? String ?? "", spot: o["spot"] as? String ?? "",
                    x: o["x"] as? Int ?? 0, y: o["y"] as? Int ?? 0, art: o["art"] as? [String] ?? [],
                    stages: o["stages"] as? [Int] ?? [], stageArt: o["stage_art"] as? [[String]] ?? [],
                    hidden: o["hidden"] as? String ?? "no", move: o["move"] as? String ?? "none", hover: o["hover"] as? String ?? "",
                    clickLine: click["line"] as? String ?? "", clickArt: click["art"] as? [String] ?? [], sparkle: click["sparkle"] as? Bool ?? false,
                    from: mins("from", 6 * 60), until: mins("until", 24 * 60 - 1), needs: o["needs"] as? String ?? "")
}
// Cells a surprise may never paint: the house, the postbox, the souvenir line and what hangs on it, the chimney smoke and star, the props.
func offLimits(_ x: Int, _ y: Int) -> Bool {
    if (gy - 18...gy - 14).contains(y) || ((28...31).contains(x) && (12...24).contains(y)) { return true }
    if (hx...hx + 15).contains(x) && (gy - 10...gy - 1).contains(y) && Array(house[y - gy + 10])[x - hx] != "." { return true }
    if (pbx...pbx + 5).contains(x) && (gy - postbox.count...gy - 1).contains(y) { return true }
    return (0...16).contains(x) && y >= gy - 10 || (42...49).contains(x) && y >= gy - 8 || (40...42).contains(x) && (gy - 22...gy - 20).contains(y)
}
// The x and y offsets a surprise's movement can reach, so every position is checked, not just the first.
func reach(_ s: Surprise, width: Int) -> [(Int, Int)] {
    switch s.move {
    case "drift": guard let b = spots[s.spot] else { return [] }; return (b.x.lowerBound...max(b.x.lowerBound, b.x.upperBound - width + 1)).map { ($0 - s.x, 0) }
    case "crawl": return [(0, 0), (1, 0), (2, 0)]
    case "bob": return [(0, 0), (0, 1)]
    default: return [(0, 0)]
    }
}
// nil when the surprise may show; otherwise why not.
func surpriseProblem(_ s: Surprise) -> String? {
    guard let b = spots[s.spot] else { return "unknown spot \(s.spot)" }
    if s.art.isEmpty { return "no art" }
    if !["no", "faint", "invisible"].contains(s.hidden) { return "hidden must be no, faint or invisible" }
    if !["none", "bob", "crawl", "drift"].contains(s.move) { return "unknown move \(s.move)" }
    if s.stages.count != s.stageArt.count { return "stages and stage_art differ" }
    if s.hover.count > 27 || s.clickLine.count > 27 { return "a line is over 27 characters" }
    if s.name.isEmpty { return "no name" }
    for rows in [s.art, s.clickArt] + s.stageArt where !rows.isEmpty {
        if rows.count > 10 || rows.contains(where: { $0.count > 12 }) { return "art bigger than 12 x 10" }
        for (j, row) in rows.enumerated() { for (i, ch) in row.enumerated() where ch != "." {
            if colors[ch] == nil { return "unknown colour \(ch)" }
            for (dx, dy) in reach(s, width: rows.map(\.count).max() ?? 0) {
                let x = s.x + dx + i, y = s.y + dy + j
                if !b.x.contains(x) || !b.y.contains(y) { return "outside the \(s.spot) at \(x),\(y)" }
                if offLimits(x, y) { return "covers the house world at \(x),\(y)" }
            }
        } }
    }
    return nil
}
func loadSurprise(_ path: String) -> Surprise? {
    guard let d = FileManager.default.contents(atPath: path), let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] else { return nil }
    return parseSurprise(o)
}
func logSurprise(_ name: String, _ event: String) {
    let line = (try? JSONSerialization.data(withJSONObject: ["date": ymdFormat.string(from: Date()), "time": DateFormatter.localizedString(from: Date(), dateStyle: .none, timeStyle: .short), "name": name, "event": event])).map { String(decoding: $0, as: UTF8.self) + "\n" } ?? ""
    let p = surpriseDir + "log.jsonl"
    if !FileManager.default.fileExists(atPath: p) { FileManager.default.createFile(atPath: p, contents: nil) }
    if let h = FileHandle(forWritingAtPath: p) { h.seekToEndOfFile(); h.write(Data(line.utf8)); h.closeFile() }
}
// Right-click teaching: one line at the end of the "Daily surprise taste" section of taste.md (made once), nothing else touched.
func teachTaste(_ s: Surprise, more: Bool, file: String = tasteFile) {
    var text = (try? String(contentsOfFile: file, encoding: .utf8)) ?? ""
    let head = "## Daily surprise taste"
    let line = "- \(ymdFormat.string(from: Date())) · \(s.name) (\(s.kind)) · \(more ? "more like this" : "not this")\n"
    if let r = text.range(of: head) {
        let end = text.range(of: "\n## ", range: r.upperBound..<text.endIndex)?.lowerBound ?? text.endIndex
        var section = String(text[r.lowerBound..<end]); while section.hasSuffix("\n") { section.removeLast() }
        text.replaceSubrange(r.lowerBound..<end, with: section + "\n" + line + (end == text.endIndex ? "" : "\n"))
    } else {
        while text.hasSuffix("\n") { text.removeLast() }
        text += "\n\n\(head)\n\nClawd adds a line here each time you right-click a daily surprise, so whatever makes your surprises can read your taste.\n\n" + line
    }
    try? text.write(toFile: file, atomically: true, encoding: .utf8)
}

// MARK: postbox: a red pillar box beside the house (picked 29 Oct). Click it for the album of day postcards
// (~/.checkin/daycards/*.png, newest first, named by that day's format in ideas.jsonl). Rebuilt on every open, so tonight's card shows.
let postbox = [".RRRR.", "RRRRRR", "DDDDDD", "RKKKKR", "RRRRRR", "RRBBRR", "RRRRRR", "RRRRRR", "DDDDDD"], pbx = 35
let postboxRect = NSRect(x: CGFloat(pbx - 1) * S, y: CGFloat(gy - postbox.count - 1) * S, width: CGFloat(postbox[0].count + 2) * S, height: CGFloat(postbox.count + 1) * S)
final class AlbumCloser: NSObject, WKScriptMessageHandler {
    func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) { albumWin?.close() }
}
var albumWin: NSWindow?, albumWeb: WKWebView?
func albumHTML() -> String {
    let dir = NSHomeDirectory() + "/.checkin/daycards/"
    let esc = { (t: String) in t.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;") }
    var formats: [String: String] = [:]
    for l in ((try? String(contentsOfFile: dir + "ideas.jsonl", encoding: .utf8)) ?? "").split(separator: "\n") {
        if let o = (try? JSONSerialization.jsonObject(with: Data(l.utf8))) as? [String: Any], let d = o["date"] as? String, let f = o["format"] as? String { formats[d] = f }
    }
    let days = ((try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []).filter { $0.hasSuffix(".png") }.map { String($0.dropLast(4)) }
        .filter { ymdFormat.date(from: $0) != nil }.sorted(by: >)
    let nice = DateFormatter(); nice.locale = Locale(identifier: "en_GB"); nice.dateFormat = "EEE d MMM"
    let figs = days.map { d -> String in
        let name = nice.string(from: ymdFormat.date(from: d)!).lowercased(), f = formats[d].map { " · " + esc($0) } ?? ""
        return "<figure><figcaption><em>\(name)</em>\(f)</figcaption><div class=\"crop\"><img alt=\"Day postcard for \(name)\" src=\"\(URL(fileURLWithPath: dir + d + ".png").absoluteString)\"></div></figure>"
    }.joined()
    let body = days.isEmpty ? "<div class=\"empty\"><span>no postcards yet. your first one lands after tonight's check-in.</span></div>"
                            : "<div class=\"cards\">\(figs)</div>"
    let rows = postbox.map { "'\($0)'" }.joined(separator: ",")
    return """
    <!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Postcards</title>
    <link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=JetBrains+Mono:wght@400;600;700&display=swap">
    <style>
    :root{--fg:#eef1f6;--muted:#b4bdcc;--clawd:#d97857;--mono:'JetBrains Mono',ui-monospace,Menlo,monospace}
    *{box-sizing:border-box}html,body{margin:0;background:#0d121c;color:var(--fg);font:16px/1.5 var(--mono)}
    .album{padding:36px 20px 20px} /* clear of the window buttons */
    .h{display:flex;align-items:center;gap:12px;margin:0 0 18px;font-weight:600;font-size:18px}
    .h .n{color:var(--muted);font-weight:400}
    .h .x{margin-left:auto;color:#c4b5ff;font-size:16px;cursor:pointer;-webkit-user-select:none}
    canvas.pb{width:24px;height:40px;image-rendering:pixelated;flex:none}
    .cards{display:grid;grid-template-columns:repeat(auto-fill,minmax(min(100%,600px),1fr));gap:20px}
    figure{margin:0;display:flex;flex-direction:column;gap:8px}
    figcaption{font-weight:600;font-size:16px}figcaption em{font-style:normal;color:var(--clawd)}
    .crop{overflow:hidden;border-radius:12px;border:1px solid #263046}
    .crop img{width:100%;height:auto;display:block;margin-top:-7.4%;margin-bottom:-2.5%} /* hides the card's own "postcard · date · close" bar and its pale bottom corners */
    .empty{border:1px dashed #3a4560;border-radius:12px;padding:16px 18px;display:flex;align-items:center;gap:14px}
    </style></head><body><div class="album">
    <div class="h"><canvas class="pb"></canvas><span>postcards</span><span class="n">· \(days.isEmpty ? "none yet" : "\(days.count) so far, newest first")</span><span class="x" onclick="webkit.messageHandlers.album.postMessage('close')">close ✕</span></div>
    \(body)
    </div><script>
    const CL = { R:'#d63833', D:'#54575c', K:'#291f1a', B:'#f0e6c7' }, ART = [\(rows)];
    document.querySelectorAll('canvas.pb').forEach(c => { c.width = 48; c.height = 80; const x = c.getContext('2d'); x.scale(8, 8);
      ART.forEach((row, j) => [...row].forEach((ch, i) => { if (CL[ch]) { x.fillStyle = CL[ch]; x.fillRect(i, j + 1, 1, 1); } })); });
    </script></body></html>
    """
}
func openAlbum() {
    let file = URL(fileURLWithPath: NSHomeDirectory() + "/.claude-pet/postcards.html")
    try? albumHTML().write(to: file, atomically: true, encoding: .utf8)
    if albumWin == nil {
        let cfg = WKWebViewConfiguration(); cfg.userContentController.add(AlbumCloser(), name: "album")
        let web = WKWebView(frame: .zero, configuration: cfg); web.setValue(false, forKey: "drawsBackground")
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1320, height: 860), styleMask: [.titled, .closable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        w.titlebarAppearsTransparent = true; w.titleVisibility = .hidden; w.backgroundColor = rgb(0x0d121c); w.isReleasedWhenClosed = false
        w.contentView = web; w.center(); albumWin = w; albumWeb = web
    }
    albumWeb?.loadFileURL(file, allowingReadAccessTo: URL(fileURLWithPath: NSHomeDirectory()))
    NSApp.activate(ignoringOtherApps: true); albumWin?.makeKeyAndOrderFront(nil)
}

// Where you are, from the Wi-Fi name (readable without location access on this Mac; nothing leaves it).
final class Places {
    var known: [String: String] { UserDefaults.standard.dictionary(forKey: "wifiPlaces") as? [String: String] ?? [:] }
    func wifi() -> String? { CWWiFiClient.shared().interface()?.ssid() }
    func current() -> String {
        guard let w = wifi() else { return "elsewhere" }
        if let p = known[w] { return p }
        return "unknown"
    }
    func set(_ p: String) { guard let w = wifi() else { return }; var k = known; k[w] = p; UserDefaults.standard.set(k, forKey: "wifiPlaces") }
}

// Self-check: `Clawd --check` prints what the log says (point CHECKIN_LOG at a test file).
if let i = CommandLine.arguments.firstIndex(of: "--check-surprise"), i + 1 < CommandLine.arguments.count { // for the nightly drop
    guard let s = loadSurprise(CommandLine.arguments[i + 1]) else { print("surprise rejected: can't read it"); exit(1) }
    if let why = surpriseProblem(s) { print("surprise rejected: \(why)"); exit(1) }
    print("surprise ok"); exit(0)
}
if let i = CommandLine.arguments.firstIndex(of: "--render-surprise"), i + 2 < CommandLine.arguments.count { // draws the house with a surprise to a PNG, to look at it (--clicked, --hidden, --night)
    let a = CommandLine.arguments, s = loadSurprise(a[i + 1]), shown = a.contains("--clicked") ? s?.clickArt ?? [] : []
    let hide = a.contains("--hidden"), d = s.map { SpriteDraw(x: $0.x, y: $0.y, rows: shown.isEmpty ? $0.art : shown, alpha: hide ? ($0.hidden == "faint" ? 0.3 : $0.hidden == "invisible" ? 0 : 1) : 1, sparkle: a.contains("--clicked") && $0.sparkle ? 1 : -1) }
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(W) * 2, pixelsHigh: Int(H) * 2, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSGraphicsContext.current!.cgContext.translateBy(x: 0, y: H * 2); NSGraphicsContext.current!.cgContext.scaleBy(x: 2, y: -2) // flipped, like the house view
    drawHome(HouseState(hour: Double(a.contains("--night") ? 21 : 11), place: "office", souvenirs: [0, 1, 3, 4, 2, 0, 1, 3, 4, 2, 0, 1], surprise: d))
    try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: a[i + 2])); exit(0)
}
if let i = CommandLine.arguments.firstIndex(of: "--render-moment"), i + 3 < CommandLine.arguments.count { // one frame of a moment to a PNG: the moment, the frame (8 a second), the file
    let a = CommandLine.arguments, name = a[i + 1], f = Int(a[i + 2]) ?? 0, streak = readLog().streak
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(W) * 2, pixelsHigh: Int(H) * 2, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let cg = NSGraphicsContext(bitmapImageRep: rep)!.cgContext; cg.translateBy(x: 0, y: H * 2); cg.scaleBy(x: 2, y: -2)
    NSGraphicsContext.current = NSGraphicsContext(cgContext: cg, flipped: true) // flipped, like the views, so the bubble text reads the right way up
    rgb(0x5a6f86).setFill(); NSRect(x: 0, y: 0, width: W, height: H).fill() // a stand-in wallpaper, so pale props and dark dust bunnies both show
    let v = PetView(frame: NSRect(x: 0, y: 0, width: W, height: H)), hat = sprout(streak)
    if a.contains("--big") { v.size = sweetSize(10) } // Clawd at its biggest
    switch name {
    case "conga": let c = congaScene(f, v: v, dir: a.contains("--left") ? -1 : 1); v.rows = c.rows; v.bob = c.bob; v.above = hat
    case "hide", "hill", "lunch", "plane", "scarf": // rounds 4 and 5 in Clawd's window (--rows 1-5 for the scarf)
        let b = name == "hide" ? hideScene(f, v: v) : name == "hill" ? hillScene(f, v: v) : name == "lunch" ? lunchScene(f, v: v) : name == "plane" ? planeScene(f, v: v) : scarfScene(f, v: v, rows: 4)
        v.rows = b.rows; v.above = b.extra + hat; v.bob = b.bob; v.prop = b.prop; v.propX = -Int(((W - 16 * S) / 2 + v.shift) / S)
    case "campEnd", "pile", "show": // round 6 in Clawd's window (pile: --n 1-6 sprites; show: the week as 5 days, 23 to-dos, 3 wins)
        let n = Int(a.firstIndex(of: "--n").flatMap { $0 + 1 < a.count ? a[$0 + 1] : nil } ?? "") ?? 5
        let b = name == "campEnd" ? campScene(f, v: v) : name == "pile" ? pileScene(f, v: v, n: n) : showScene(f, v: v, week: (5, 23, 3))
        v.rows = b.rows; v.above = b.extra + hat; v.bob = b.bob; v.prop = b.prop; v.propX = -Int(((W - 16 * S) / 2 + v.shift) / S)
        v.bubble = name == "show" ? showLine(f, (5, 23, 3)) : sceneLine(name == "campEnd" ? "camp" : name, f); v.draw(v.bounds)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: a[i + 3])); exit(0)
    case "chats": // round 6: five chats, one waiting on you (--quiet: in a meeting, --two: two waiting)
        let c = { (n: String, w: Bool, wait: Bool) in ChatSprite(id: n, title: n, link: "", working: w, waiting: wait) }
        v.rows = sprite("open"); v.above = hat
        if a.contains("--desk") { (v.rows, v.prop) = deskScene(typing: false, nodding: false, t: f); v.propX = -3 }
        if a.contains("--knit") { v.rows = sprite("open", look: 1, legs: 2); v.bob = -v.size; knit(v, t: f, rows: 3) }
        if a.contains("--camp") { v.rows = sprite("open", look: -1, legs: 2); v.bob = -v.size; v.prop = campProp(t: f, toast: f % 3); v.propX = -22; v.shift = campShift } // --camp: toast = frame % 3
        if a.contains("--cafe") { (v.rows, v.prop) = cafeScene(t: f, blink: false); v.propX = 10 }
        _ = chatPals([c("a", false, true), c("b", false, a.contains("--two")), c("c", true, false), c("d", false, false), c("e", true, false)], v: v, t: f, quiet: a.contains("--quiet"), step: v.prop.isEmpty && !a.contains("--knit") && !a.contains("--camp"), side: a.contains("--knit") ? -1 : a.contains("--camp") ? 1 : 0, dx: a.contains("--camp") ? campShift : 0)
    case "jobs": // Clawd jobs: --kind prep | camp | breather | shutdown | stale (prep also writes the note beside the PNG, as <png>-note.png)
        let kind = a.firstIndex(of: "--kind").flatMap { $0 + 1 < a.count ? a[$0 + 1] : nil } ?? "prep"
        v.above = hat; v.rows = sprite("open")
        switch kind {
        case "prep": v.rows = wristTap(f)
            let (nv, _, fld) = prepNote(header: "10:30 team retro & planning", question: prepQuestions[f >= 4 ? 1 : 0], step: f >= 4 ? 2 : 1); fld.stringValue = f >= 4 ? "" : "agree the q1 plan"
            let nr = nv.bitmapImageRepForCachingDisplay(in: nv.bounds)!; nv.cacheDisplay(in: nv.bounds, to: nr)
            try? nr.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: a[i + 3].replacingOccurrences(of: ".png", with: "-note.png")))
        case "camp": v.rows = sprite("open", look: -1, legs: 2); v.bob = -v.size; v.prop = campProp(t: f, toast: 1, shh: true); v.propX = -22; v.shift = campShift
            let c = { (n: String, w: Bool, wait: Bool) in ChatSprite(id: n, title: n, link: "", working: w, waiting: wait) }
            _ = chatPals([c("a", false, true), c("b", true, false), c("c", false, false)], v: v, t: f, quiet: true, step: false, side: 1, dx: campShift)
        case "breather": v.bubble = "busy one today.\nbreather: 10:30 to 11:15"
        case "shutdown": v.bubble = "2 chats working\n3 to-dos left\nclick: evening check-in"
        default: let fl = holdFlag(v.rows); v.rows = fl.0; v.above = fl.1 + poleThrough(hat); v.bubble = "Portfolio site\nhasn't moved in 24 days"
        }
        v.draw(v.bounds); try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: a[i + 3])); exit(0)
    case "knit": let n = Int(a.firstIndex(of: "--rows").flatMap { $0 + 1 < a.count ? a[$0 + 1] : nil } ?? "") ?? 3 // knitting in a meeting
        v.rows = sprite("open", look: 1, legs: 2); v.bob = -v.size; v.above = hat; knit(v, t: f, rows: n)
    case let n where houseLens[n] != nil || n == "week" || n == "board": // the house scenes; "week" = the visitor at rest (--kind 0-3), "board" = map pieces (--pieces 1-5)
        let opt = { (k: String) in a.firstIndex(of: k).flatMap { $0 + 1 < a.count ? a[$0 + 1] : nil } }
        let kind = Int(opt("--kind") ?? "") ?? 0, pieces = Int(opt("--pieces") ?? "") ?? 2, hour = n == "visitorOut" ? 16.9 : 8.6
        var sc = HouseState(biome: opt("--biome") ?? ["mountains", "forest", "desert", "snow", "coast"][(streak / 7) % 5], hour: hour, place: "home", t: f / 8, clawdHome: true,
                            souvenirs: souvenirs().compactMap { Int($0["kind"] ?? "") }, sapling: max(7, UserDefaults.standard.integer(forKey: "sapling")))
        sc.hs = houseLens[n] != nil ? n : ""; sc.hf = houseLens[n] != nil ? f : -1; sc.visitor = n.hasPrefix("visitor") || n == "week" ? kind : -1; sc.visitorRoof = !a.contains("--postbox")
        sc.map = n == "board" ? pieces : n == "piece" ? pieces : 0
        v.scene = sc; v.rows = []
        let sp = houseSpeaker(n, f, sc); v.shift = CGFloat(sp.centre - 25) * S; v.bob = CGFloat(sp.lift) * S
        v.bubble = houseLine(n, f, piece: pieces + 1, visitor: kind); v.draw(v.bounds)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: a[i + 3])); exit(0)
    default: print("moments: chats (--camp --knit --desk --cafe), jobs (--kind prep|camp|breather|shutdown|stale), campEnd, pile, show, conga, hide, hill, lunch, plane, scarf, knit, leave, visitorIn, visitorOut, week, piece, board, dig"); exit(1)
    }
    v.bubble = sceneLine(name, f); v.draw(v.bounds)
    try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: a[i + 3])); exit(0)
}
if CommandLine.arguments.contains("--check") {
    let m = readLog(); print("streak \(m.streak) tier \(m.streak / 7) scruffy \(m.scruffy) lowRun \(m.lowRun)")
    let now = Date(), ago = { (mins: Double) in now - mins * 60 }
    precondition(!reminderDue(ago(30), every: 60, now: now, idle: 5), "not due yet")
    precondition(reminderDue(ago(61), every: 60, now: now, idle: 5), "due while you're at the laptop")
    precondition(!reminderDue(ago(61), every: 60, now: now, idle: 120), "on a call: waits for you")
    precondition(reminderDue(ago(95), every: 90, now: now, idle: 0), "break due after 90 min")
    precondition(!reminderDue(ago(500), every: 0, now: now, idle: 0), "off means off")
    precondition(waterAskDue(ago(46), every: 45, now: now, idle: 5, meeting: false, breakShowing: false), "water due on its own clock")
    precondition(!waterAskDue(ago(46), every: 45, now: now, idle: 5, meeting: true, breakShowing: false), "water: quiet in meetings")
    precondition(!waterAskDue(ago(46), every: 45, now: now, idle: 5, meeting: false, breakShowing: true), "water never over the break bubble")
    let (w0, b0) = (ago(20), ago(40))
    precondition(loggedClocks("break", water: w0, brk: b0, now: now) == (w0, now), "a break leaves lastWater untouched")
    precondition(loggedClocks("water", water: w0, brk: b0, now: now) == (now, b0), "water doesn't count as a break")
    precondition(wiltStage(overdue: 0) == 0 && wiltStage(overdue: 60) == 1 && wiltStage(overdue: 900) == 2 && wiltStage(overdue: 3600) == 3, "wilt stages")
    precondition(inMeeting([[600, 660]], at: 630) && !inMeeting([[600, 660]], at: 660) && !inMeeting([], at: 630), "meetings")
    precondition(sweetSize(0) == S && sweetSize(2) == S && sweetSize(3) == S + 1 && sweetSize(6) == S + 2 && sweetSize(10) == S + 3 && sweetSize(20) == S + 3, "sweet sizes")
    precondition(16 * sweetSize(99) <= W && 10 * sweetSize(99) + 3 * sweetSize(99) <= H, "biggest Clawd fits its window")
    let at = { (d: Int, h: Int) in Calendar.current.date(from: DateComponents(year: 2026, month: 10, day: d, hour: h))! }
    precondition(haulWeek(now: at(23, 18)) == "2026-10-19" && haulWeek(now: at(23, 8)) == "2026-10-12" && haulWeek(now: at(26, 9)) == "2026-10-19", "haul week")
    precondition(congaDue([ago(14), ago(5), now], now: now) && !congaDue([ago(16), ago(5), now], now: now) && !congaDue([ago(1), now], now: now), "conga: three ticks inside 15 min")
    precondition(sceneLine("conga", 8) == "three in a row! conga!" && sceneLine("conga", 30) == nil, "scene lines")
    var d: [String] = [], last = ""
    for _ in 0..<500 { let l = deal(&d, last: last, pool: clickLines); precondition(l != last, "click deck repeated a line"); last = l }
    let sample = { (spot: String, x: Int, y: Int, art: [String], move: String) in Surprise(name: "test", kind: "test", spot: spot, x: x, y: y, art: art, move: move) }
    precondition(surpriseProblem(sample("roof", 17, 23, ["..W..", ".WWW.", "kKkKk", ".kkk."], "none")) == nil, "a nest on the roof is fine")
    precondition(surpriseProblem(sample("roof", 20, 22, ["WWWWW", "WWWWW", "WWWWW", "WWWWW", "WWWWW"], "none")) != nil, "on the house: refused")
    precondition(surpriseProblem(sample("doorstep", 32, 30, ["RXR"], "none")) != nil, "unknown colour: refused")
    precondition(surpriseProblem(sample("sky", 1, 1, [String](repeating: "RRRRRRRRRRRRR", count: 3), "none")) != nil, "too big: refused")
    precondition(surpriseProblem(sample("sky", 5, 14, ["R", "R", "R"], "none")) != nil, "into the souvenir line: refused")
    precondition(surpriseProblem(sample("roof", 26, 23, ["RR"], "crawl")) != nil, "crawling into the chimney smoke: refused")
    precondition(surpriseProblem(sample("sky", 4, 4, [".RRR.", "RRRRR"], "drift")) == nil, "a drifting balloon stays in the sky")
    if let lib = FileManager.default.contents(atPath: surpriseDir + "library.json"), let all = (try? JSONSerialization.jsonObject(with: lib)) as? [[String: Any]] {
        for o in all { let s = parseSurprise(o); precondition(surpriseProblem(s) == nil, "library: \(s.name): \(surpriseProblem(s) ?? "")") }
        print("surprise library: \(all.count) ok")
    }
    let tmp = NSTemporaryDirectory() + "taste-check.md"; try? "# taste\n\n## Round 1\nkeep\n".write(toFile: tmp, atomically: true, encoding: .utf8)
    teachTaste(sample("roof", 0, 0, [], "none"), more: true, file: tmp); teachTaste(sample("roof", 0, 0, [], "none"), more: false, file: tmp)
    let tt = (try? String(contentsOfFile: tmp, encoding: .utf8)) ?? ""
    precondition(tt.hasPrefix("# taste\n\n## Round 1\nkeep\n") && tt.components(separatedBy: "## Daily surprise taste").count == 2 && tt.contains("· more like this") && tt.contains("· not this"), "taste lines go under their own heading")
    // rounds 4 and 5
    let day = { (m: Int, d: Int) in Calendar.current.date(from: DateComponents(year: 2026, month: m, day: d, hour: 12))! }
    precondition(fullMoonNight(day(11, 24)) || fullMoonNight(day(11, 23)) || fullMoonNight(day(11, 25)), "full moon near 24 Nov 2026")
    precondition(!fullMoonNight(day(11, 13)) && !fullMoonNight(day(11, 10)), "no full moon mid-November")
    precondition((1...12).map { m in (1...28).filter { fullMoonNight(day(m, $0)) }.count }.allSatisfy { $0 <= 2 }, "at most two full-moon nights a month")
    precondition(weekKey(day(11, 13)) == "2026-11-09" && weekKey(day(11, 15)) == "2026-11-09" && weekKey(day(11, 16)) == "2026-11-16", "week key: Monday, weekend in the week before")
    precondition(sceneLine("hill", 44) == "halfway up the week!" && houseLine("piece", 4, piece: 3, visitor: 0) == "three pieces. a path!" && houseLine("visitorIn", 20, piece: 1, visitor: 2) == "a kitten! here all week?", "round 4 and 5 lines")
    precondition(visitorArt(0).count <= 4 && visitorArt(1).count <= 4 && visitorArt(2).count <= 4 && visitorArt(3).count <= 4, "visitors sit in four rows, under the souvenirs")
    precondition(hillHeight(23) == 14 && hillHeight(3) < 0.01 && hillHeight(43) < 0.01, "the hill")
    do { // round 6: which chats get a dust bunny
        let d = NSTemporaryDirectory() + "clawd-chats-\(getpid())", ms = now.timeIntervalSince1970 * 1000
        try? FileManager.default.createDirectory(atPath: d + "/a/b", withIntermediateDirectories: true)
        func chat(_ id: String, _ act: Double, user: Double, edge: Double, archived: Bool = false) {
            try? JSONSerialization.data(withJSONObject: ["title": id, "isArchived": archived, "lastActivityAt": ms - act * 1000, "latestUserFrameAt": ms - user * 1000, "lastTurnEdgeAt": ms - edge * 1000])
                .write(to: URL(fileURLWithPath: d + "/a/b/local_\(id).json"))
        }
        chat("work", 5, user: 60, edge: 120); chat("done", 60, user: 120, edge: 60); chat("old", 3600, user: 3700, edge: 3600)
        chat("arch", 5, user: 5, edge: 60, archived: true); chat("ask", 7200, user: 7300, edge: 7200)
        chat("perm", 300, user: 400, edge: 500); chat("answered", 10, user: 400, edge: 500); chat("replied", 30, user: 60, edge: 30); chat("stale", 8 * 86400, user: 9 * 86400, edge: 8 * 86400)
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        try? "{\"session\": \"local_ask\"}\n{\"session\": \"local_replied\", \"at\": \"\(f.string(from: now - 600))\"}\n{\"session\": \"local_stale\", \"at\": \"\(f.string(from: now - 8 * 86400))\"}\n".write(toFile: d + "/w.jsonl", atomically: true, encoding: .utf8)
        let got = activeChats(now: now, dir: d, waitingFile: d + "/w.jsonl", needs: ["local_perm": now - 120, "local_answered": now - 120])
        precondition(got.map(\.id) == ["local_perm", "local_ask", "local_work", "local_answered", "local_replied", "local_done"], "chat sprites: \(got.map(\.id))")
        precondition(got[0].waiting && got[1].waiting && got[2].working && !got[3].waiting && !got[4].working, "chat sprite states")
        precondition(got[0].link == "claude://claude.ai/epitaxy/local_perm", "chat sprite link")
        precondition(chatLabel(got[0]) == "needs you:\n" + got[0].title, "hover names the waiting chat")
        // round 6: focus blocks come only from today's calendar copy, and a day-long one is skipped
        let fc = d + "/cal.json"; try? #"{"events":[],"focus":[{"s":0,"e":1440,"t":"Quarterly planning"},{"s":600,"e":690,"t":"Focus time"}]}"#.write(toFile: fc, atomically: true, encoding: .utf8)
        precondition(todaysFocus(path: fc) == [[600, 690]], "focus blocks from today's copy")
        precondition(todaysFocus(path: fc, now: Date() + 86400).isEmpty, "yesterday's copy never counts")
        precondition([5, 23, 120].allSatisfy { n in showSign(n, icon: 0).allSatisfy { $0.count == 7 } } && showSign(120, icon: 1)[3].contains("KKK") && showSign(23, icon: 2).count == 12, "friday signs: one size, labelled")
        precondition(campProp(t: 0, toast: 0).allSatisfy { $0.count == 22 } && campProp(t: 0, toast: 2)[3].contains("AA"), "the camp is 22 cells, ending at Clawd's arm")
        for n in ["camp", "pile", "show"] { precondition(sceneLines[n] != nil, "lines for \(n)") }
        // Clawd jobs
        let evs = [CalEvent(s: 600, e: 660, t: "retro"), CalEvent(s: 900, e: 930, t: "1:1")]
        precondition(nextHeadsUp(evs, mins: 589, done: []) == nil && nextHeadsUp(evs, mins: 590, done: [])?.t == "retro" && nextHeadsUp(evs, mins: 600, done: []) == nil, "heads-up 10 min before, not after the start")
        precondition(nextHeadsUp(evs, mins: 595, done: ["600 retro"]) == nil, "one heads-up a meeting")
        precondition(breatherGap(evs) == nil, "a normal day: no breather")
        let packed = [CalEvent(s: 480, e: 600, t: "a"), CalEvent(s: 600, e: 720, t: "b"), CalEvent(s: 750, e: 900, t: "c"), CalEvent(s: 920, e: 1020, t: "d")]
        precondition(breatherGap(packed)! == (720, 750), "back to back: a morning gap of 20 min or more first")
        precondition(breatherGap([CalEvent(s: 480, e: 780, t: "a"), CalEvent(s: 800, e: 900, t: "b"), CalEvent(s: 930, e: 1020, t: "c")])! == (900, 930), "no morning gap: the longest of the day")
        precondition(breatherGap([CalEvent(s: 480, e: 1020, t: "x")]) == nil, "no gap at all: nothing to offer")
        let now23 = ymdFormat.date(from: "2026-11-23")!
        let ps: [[String: Any]] = [["name": "fresh", "status": "tracked", "last_touched": "2026-11-20"], ["name": "old", "status": "tracked", "last_touched": "2026-11-02"],
                                   ["name": "older but done", "status": "done", "last_touched": "2026-10-01"], ["name": "x", "status": "tracked", "last_touched": "2026-11-23",
                                   "todos": [["t": "a", "done": false, "planned": "2026-11-23"], ["t": "b", "done": true, "planned": "2026-11-23"], ["t": "c", "done": false, "due": "2026-11-23"], ["t": "d", "done": false, "planned": "2026-11-24"]]]]
        precondition(staleProject(ps, now: now23)?.0 == "old" && staleProject(ps, now: now23)?.1 == 21, "the stalest tracked project, done ones ignored")
        precondition(staleProject([ps[0]], now: now23) == nil, "nothing stale under a week")
        precondition(todosLeft(ps, now: now23) == 2, "to-dos left today: planned or due today, not ticked")
        precondition(campProp(t: 0, toast: 0, shh: true).count == campProp(t: 0, toast: 0).count + 7, "the shh sign on the tent pole")
        try? FileManager.default.removeItem(atPath: d) // the test's own temp folder
    }
    print("reminders ok"); exit(0)
}

// Only one Clawd at a time: a second launch (a double-click while the login agent's copy runs) just quits.
// Counts the others, not itself: a copy started by launchd isn't registered with LaunchServices yet at this point.
// exit(0) is a clean exit, so the login agent's KeepAlive doesn't bring the duplicate back.
if NSRunningApplication.runningApplications(withBundleIdentifier: "local.clawd.pet").contains(where: { $0.processIdentifier != getpid() }) { exit(0) }

let pet = Pet()
NSApplication.shared.delegate = pet
NSApplication.shared.setActivationPolicy(.accessory)
NSApplication.shared.run()
