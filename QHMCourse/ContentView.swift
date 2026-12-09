import SwiftUI

// MARK: - 动效规范（弹簧参数写成数字，全 app 共用）

enum Motion {
    /// 按压：ω=16, ζ=0.6 → response = 2π/ω ≈ 0.39
    static let press = Animation.spring(response: 0.39, dampingFraction: 0.6)
    /// 页面/周次切换：稍慢一点，带回弹
    static let page = Animation.spring(response: 0.45, dampingFraction: 0.82)
    /// 列表入场：轻快
    static let appear = Animation.spring(response: 0.5, dampingFraction: 0.85)
}

/// 卡片按压：按下去缩小，松手弹簧回弹（一个组件一个动词：按）
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(Motion.press, value: configuration.isPressed)
    }
}

/// 入场：从下方 14pt 处淡入上浮，按序号错峰
struct AppearModifier: ViewModifier {
    let index: Int
    @State private var shown = false
    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : 14)
            .onAppear {
                withAnimation(Motion.appear.delay(Double(index) * 0.05)) {
                    shown = true
                }
            }
    }
}

extension View {
    func appearIn(_ index: Int) -> some View { modifier(AppearModifier(index: index)) }
}

// MARK: - 背景

struct BackgroundView: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.11, green: 0.14, blue: 0.32),
                                    Color(red: 0.06, green: 0.09, blue: 0.22),
                                    Color(red: 0.04, green: 0.18, blue: 0.25)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            Circle().fill(Color.cyan.opacity(0.55)).frame(width: 340, height: 340)
                .blur(radius: 90).offset(x: 150, y: -300)
            Circle().fill(Color.purple.opacity(0.55)).frame(width: 320, height: 320)
                .blur(radius: 90).offset(x: -170, y: -60)
            Circle().fill(Color.teal.opacity(0.45)).frame(width: 300, height: 300)
                .blur(radius: 90).offset(x: 160, y: 260)
            Circle().fill(Color.pink.opacity(0.35)).frame(width: 260, height: 260)
                .blur(radius: 90).offset(x: -140, y: 380)
        }
        .ignoresSafeArea()
    }
}

// MARK: - 主界面

struct LegacyRootView: View {
    @EnvironmentObject var store: Store
    @State private var tab = 0

    var body: some View {
        ZStack {
            BackgroundView()
            TabView(selection: $tab) {
                LegacyTodayView(tab: $tab)
                    .tabItem { Label("今日", systemImage: "calendar") }
                    .tag(0)
                LegacyWeekView()
                    .tabItem { Label("周课表", systemImage: "square.grid.3x3") }
                    .tag(1)
                SettingsView()
                    .tabItem { Label("设置", systemImage: "gearshape") }
                    .tag(2)
            }
        }
    }
}

// MARK: - 今日

struct LegacyTodayView: View {
    @EnvironmentObject var store: Store
    @Binding var tab: Int
    @State private var detail: KBEntry?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    header(now: context.date)
                    if let doc = store.doc {
                        todayContent(doc: doc, now: context.date)
                    } else {
                        emptyCard
                    }
                    if let err = store.errorMessage {
                        Text(err).font(.footnote).foregroundStyle(.orange)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 12)
                .padding(.bottom, 90)
            }
            .refreshable { await store.refresh() }
        }
        .sheet(item: $detail) { CourseDetailView(entry: $0) }
    }

    private func header(now: Date) -> some View {
        let cal = Schedule.calendar
        let week = store.doc.map { Schedule.weekNumber(doc: $0, date: now) } ?? 0
        let wd = Schedule.weekdayIndex(date: now)
        return VStack(alignment: .leading, spacing: 2) {
            Text("第 \(week) 周 · \(weekdayNames[wd]) \(cal.component(.month, from: now))月\(cal.component(.day, from: now))日")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white.opacity(0.75))
            Text("今日课程")
                .font(.system(size: 34, weight: .heavy))
                .foregroundStyle(.white)
        }
    }

    @ViewBuilder
    private func todayContent(doc: KBDoc, now: Date) -> some View {
        let week = Schedule.weekNumber(doc: doc, date: now)
        let wd = Schedule.weekdayIndex(date: now)
        let classes = Schedule.classes(doc: doc, weekday: wd, week: week)
        let nowMin = Schedule.nowMinutes(now)
        let current = classes.first { $0.startMin <= nowMin && nowMin < $0.endMin }
        let next = classes.first { $0.startMin > nowMin }

        if classes.isEmpty {
            glassCard {
                VStack(spacing: 8) {
                    Image(systemName: "cup.and.saucer.fill").font(.title)
                    Text(week < 1 ? "还没开学" : "今日无课").font(.headline)
                }
                .frame(maxWidth: .infinity).padding(.vertical, 26)
                .foregroundStyle(.white)
            }
        } else {
            if let focus = current ?? next {
                Button { detail = focus.entry } label: {
                    heroCard(focus: focus, isCurrent: current != nil, nowMin: nowMin)
                }
                .buttonStyle(PressableStyle())
                .appearIn(0)
            } else {
                glassCard {
                    Text("今日课程已结束").font(.headline).foregroundStyle(.white)
                        .frame(maxWidth: .infinity).padding(.vertical, 18)
                }
            }
            ForEach(Array(classes.enumerated()), id: \.element.id) { i, c in
                Button { detail = c.entry } label: {
                    classRow(c, nowMin: nowMin, isNext: next?.id == c.id && current == nil)
                }
                .buttonStyle(PressableStyle())
                .appearIn(i + 1)
            }
        }
    }

    private func heroCard(focus: DayClass, isCurrent: Bool, nowMin: Int) -> some View {
        let e = focus.entry
        let progress = isCurrent
            ? Double(nowMin - focus.startMin) / Double(max(focus.endMin - focus.startMin, 1))
            : 0
        return VStack(alignment: .leading, spacing: 8) {
            Text(isCurrent ? "正在上课" : "下一节")
                .font(.caption.weight(.bold))
                .padding(.horizontal, 10).padding(.vertical, 4)
                .background(isCurrent ? Color.green.opacity(0.3) : Color.cyan.opacity(0.3),
                            in: Capsule())
                .foregroundStyle(isCurrent ? Color.green : Color.cyan)
            Text(e.course).font(.title2.weight(.heavy)).foregroundStyle(.white)
            Text("\(focus.startText) – \(focus.endText) · \(e.roomShort)\(e.campus.map { "（\($0)）" } ?? "")")
                .font(.subheadline).foregroundStyle(.white.opacity(0.85))
            if let teachers = e.teachers, !teachers.isEmpty {
                Text(teachers.joined(separator: " / "))
                    .font(.subheadline).foregroundStyle(.white.opacity(0.7))
            }
            Text(isCurrent
                 ? "还有 \(focus.endMin - nowMin) 分钟下课"
                 : "还有 \(focus.startMin - nowMin) 分钟上课")
                .font(.subheadline.weight(.semibold)).foregroundStyle(.white)
            if isCurrent {
                ProgressView(value: min(max(progress, 0), 1))
                    .tint(.green)
                    .animation(Motion.page, value: progress)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .glassEffect(.regular.tint(courseColor(e.course).opacity(0.35)),
                     in: .rect(cornerRadius: 26))
    }

    private func classRow(_ c: DayClass, nowMin: Int, isNext: Bool) -> some View {
        let past = c.endMin <= nowMin
        return HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 99)
                .fill(courseColor(c.entry.course))
                .frame(width: 9, height: 46)
            VStack(alignment: .leading, spacing: 1) {
                Text(c.startText).font(.caption.monospacedDigit())
                Text(c.endText).font(.caption.monospacedDigit())
            }
            .foregroundStyle(.white.opacity(0.8))
            VStack(alignment: .leading, spacing: 2) {
                Text(c.entry.course).font(.body.weight(.bold)).foregroundStyle(.white)
                    .lineLimit(1)
                Text("\(c.entry.roomShort)\(c.entry.campus.map { " · \($0)" } ?? "")")
                    .font(.caption).foregroundStyle(.white.opacity(0.75)).lineLimit(1)
            }
            Spacer()
            if isNext {
                Text("下一节").font(.caption2.weight(.bold))
                    .padding(.horizontal, 9).padding(.vertical, 4)
                    .background(.white.opacity(0.2), in: Capsule())
                    .foregroundStyle(.white)
            }
        }
        .padding(14)
        .glassEffect(.regular, in: .rect(cornerRadius: 22))
        .opacity(past ? 0.45 : 1)
    }

    private var emptyCard: some View {
        glassCard {
            VStack(spacing: 12) {
                Image(systemName: "graduationcap.fill").font(.largeTitle)
                Text(store.isLoading ? "正在加载课表…" : "还没有课表数据")
                    .font(.headline)
                if !store.isLoading {
                    Button("去设置填数据地址") { tab = 2 }
                        .buttonStyle(.glassProminent)
                }
            }
            .frame(maxWidth: .infinity).padding(.vertical, 26)
            .foregroundStyle(.white)
        }
    }
}

// MARK: - 周课表

struct LegacyWeekView: View {
    @EnvironmentObject var store: Store
    @State private var week: Int?
    @State private var detail: KBEntry?
    @State private var weekDirection = 1

    var body: some View {
        GeometryReader { geo in
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let doc = store.doc {
                    let current = Schedule.weekNumber(doc: doc, date: Date())
                    let shown = week ?? min(max(current, 1), doc.total_weeks ?? 20)
                    header(doc: doc, shown: shown)
                    grid(doc: doc, week: shown,
                         rowH: max(34, (geo.size.height - 260) / 10))
                        .id(shown)
                        .transition(.asymmetric(
                            insertion: .move(edge: weekDirection > 0 ? .trailing : .leading)
                                .combined(with: .opacity),
                            removal: .move(edge: weekDirection > 0 ? .leading : .trailing)
                                .combined(with: .opacity)))
                } else {
                    Text("还没有课表数据，去「设置」填数据地址")
                        .foregroundStyle(.white.opacity(0.8))
                        .padding(.top, 40)
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, 90)
        }
        }
        .refreshable { await store.refresh() }
        .sheet(item: $detail) { CourseDetailView(entry: $0) }
    }

    private func header(doc: KBDoc, shown: Int) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(doc.semester.map { "\($0) 学期" } ?? "")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.75))
                Text("第 \(shown) 周")
                    .font(.system(size: 32, weight: .heavy)).foregroundStyle(.white)
                    .contentTransition(.numericText(value: Double(shown)))
            }
            Spacer()
            HStack(spacing: 10) {
                Button {
                    weekDirection = -1
                    withAnimation(Motion.page) { week = max(shown - 1, 1) }
                } label: {
                    Image(systemName: "chevron.left").frame(width: 38, height: 38)
                }
                .buttonStyle(.glass)
                Button {
                    weekDirection = 1
                    withAnimation(Motion.page) { week = min(shown + 1, doc.total_weeks ?? 20) }
                } label: {
                    Image(systemName: "chevron.right").frame(width: 38, height: 38)
                }
                .buttonStyle(.glass)
            }
            .foregroundStyle(.white)
        }
    }

    private func grid(doc: KBDoc, week: Int, rowH: CGFloat) -> some View {
        VStack(spacing: 4) {
            weekdayHeader(doc: doc, week: week)
            HStack(alignment: .top, spacing: 4) {
                periodLabels(rowH: rowH)
                ForEach(0..<7, id: \.self) { wd in
                    dayColumn(doc: doc, weekday: wd, week: week, rowH: rowH)
                }
            }
        }
    }

    private func weekdayHeader(doc: KBDoc, week: Int) -> some View {
        let todayWd = Schedule.weekdayIndex(date: Date())
        let isCurrentWeek = week == Schedule.weekNumber(doc: doc, date: Date())
        let monday = Schedule.mondayOfWeek(doc: doc, week: week)
        let names = ["一", "二", "三", "四", "五", "六", "日"]
        return HStack(spacing: 4) {
            Color.clear.frame(width: 20, height: 34)
            ForEach(0..<7, id: \.self) { wd in
                weekdayCell(name: names[wd],
                            day: dayNumber(monday: monday, offset: wd),
                            highlighted: isCurrentWeek && wd == todayWd)
            }
        }
    }

    private func dayNumber(monday: Date?, offset: Int) -> String {
        guard let monday,
              let date = Schedule.calendar.date(byAdding: .day, value: offset, to: monday)
        else { return "" }
        return "\(Schedule.calendar.component(.day, from: date))"
    }

    private func weekdayCell(name: String, day: String, highlighted: Bool) -> some View {
        let bg: Color = highlighted ? .white : .clear
        let fg: Color = highlighted
            ? Color(red: 0.09, green: 0.13, blue: 0.29)
            : .white.opacity(0.85)
        return VStack(spacing: 0) {
            Text("周\(name)").font(.caption2)
            Text(day).font(.subheadline.weight(.bold))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
        .background(bg, in: RoundedRectangle(cornerRadius: 10))
        .foregroundStyle(fg)
    }

    private func periodLabels(rowH: CGFloat) -> some View {
        VStack(spacing: 0) {
            ForEach(0..<10, id: \.self) { u in
                Text("\(u + 1)").font(.caption2)
                    .foregroundStyle(.white.opacity(0.6))
                    .frame(width: 20, height: rowH)
            }
        }
    }

    private func dayColumn(doc: KBDoc, weekday: Int, week: Int, rowH: CGFloat) -> some View {
        let classes = Schedule.classes(doc: doc, weekday: weekday, week: week)
        return ZStack(alignment: .top) {
            Color.clear.frame(height: rowH * 10)
            ForEach(classes) { c in
                classBlock(c, rowH: rowH)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func classBlock(_ c: DayClass, rowH: CGFloat) -> some View {
        let height: CGFloat = rowH * CGFloat(c.entry.units.count) - 4
        let offsetY: CGFloat = rowH * CGFloat(c.entry.firstUnit) + 2
        let tint: Color = courseColor(c.entry.course).opacity(0.45)
        return VStack(alignment: .leading, spacing: 2) {
            Text(c.entry.shortName)
                .font(.caption2.weight(.bold)).lineLimit(3)
            Text(c.entry.roomShort)
                .font(.system(size: 9)).opacity(0.85).lineLimit(2)
        }
        .foregroundStyle(.white)
        .padding(4)
        .frame(maxWidth: .infinity, minHeight: height, maxHeight: height, alignment: .topLeading)
        .glassEffect(.regular.tint(tint), in: .rect(cornerRadius: 12))
        .offset(y: offsetY)
        .onTapGesture { detail = c.entry }
    }

}

// MARK: - 设置

struct SettingsView: View {
    @EnvironmentObject var store: Store
    @State private var draft = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("设置").font(.system(size: 32, weight: .heavy)).foregroundStyle(.white)
                ThemePickerView()
                glassCard {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("课表数据地址").font(.headline).foregroundStyle(.white)
                        TextField("https://…", text: $draft)
                            .textFieldStyle(.plain)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                            .keyboardType(.URL)
                            .padding(12)
                            .background(.white.opacity(0.14),
                                        in: RoundedRectangle(cornerRadius: 14))
                            .foregroundStyle(.white)
                        Button {
                            store.dataURL = draft
                            Task { await store.refresh() }
                        } label: {
                            Text(store.isLoading ? "刷新中…" : "保存并刷新")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.glassProminent)
                        Text("服务器每天自动抓取教务课表，app 打开即是最新数据，不用登录。")
                            .font(.footnote).foregroundStyle(.white.opacity(0.7))
                    }
                    .padding(16)
                }
                if let doc = store.doc {
                    glassCard {
                        VStack(alignment: .leading, spacing: 8) {
                            row("学期", doc.semester ?? "—")
                            row("数据更新", doc.fetched ?? "—")
                            row("课程条目", "\(doc.entries.count) 条")
                        }
                        .padding(16)
                    }
                }
                if let err = store.errorMessage {
                    Text(err).font(.footnote).foregroundStyle(.orange)
                }
                glassCard {
                    VStack(alignment: .leading, spacing: 8) {
                        row("版本", appVersion)
                        HStack {
                            Text("仓库").foregroundStyle(.white.opacity(0.7))
                            Spacer()
                            Link("github.com/Guchenglibie/qhmu-course",
                                 destination: URL(string: "https://github.com/Guchenglibie/qhmu-course")!)
                                .fontWeight(.semibold)
                        }
                        .font(.subheadline)
                    }
                    .padding(16)
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 12)
            .padding(.bottom, 90)
        }
        .onAppear { draft = store.dataURL }
    }

    private var appVersion: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "—"
        return "\(v) (\(b))"
    }

    private func row(_ k: String, _ v: String) -> some View {
        HStack {
            Text(k).foregroundStyle(.white.opacity(0.7))
            Spacer()
            Text(v).foregroundStyle(.white).fontWeight(.semibold)
        }
        .font(.subheadline)
    }
}

// MARK: - 课程详情

struct CourseDetailView: View {
    let entry: KBEntry
    @Environment(\.dismiss) var dismiss

    var body: some View {
        ZStack {
            BackgroundView()
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    RoundedRectangle(cornerRadius: 99)
                        .fill(courseColor(entry.course)).frame(width: 10, height: 52)
                    Text(entry.course).font(.title2.weight(.heavy)).foregroundStyle(.white)
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").frame(width: 36, height: 36)
                    }
                    .buttonStyle(.glass)
                    .foregroundStyle(.white)
                }
                glassCard {
                    VStack(alignment: .leading, spacing: 10) {
                        detailRow("时间", "\(weekdayNames[entry.weekday]) 第\(entry.firstUnit + 1)-\(entry.lastUnit + 1)节")
                        detailRow("周次", entry.weeksText)
                        detailRow("教室", entry.room)
                        if let t = entry.teachers, !t.isEmpty {
                            detailRow("教师", t.joined(separator: " / "))
                        }
                        if let code = entry.code {
                            detailRow("课程代码", code)
                        }
                    }
                    .padding(16)
                }
                Spacer()
            }
            .padding(20)
        }
        .presentationDetents([.medium])
    }

    private func detailRow(_ k: String, _ v: String) -> some View {
        HStack(alignment: .top) {
            Text(k).foregroundStyle(.white.opacity(0.7)).frame(width: 72, alignment: .leading)
            Text(v).foregroundStyle(.white).fontWeight(.semibold)
            Spacer()
        }
        .font(.subheadline)
    }
}

// MARK: - 通用玻璃卡片

@ViewBuilder
func glassCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
    content()
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular, in: .rect(cornerRadius: 24))
}

// MARK: - 主题

enum AppTheme: String, CaseIterable {
    case glass, ink, paper, thangka, glacier, forest
    var name: String {
        switch self {
        case .glass: return "玻璃"
        case .ink: return "深青墨"
        case .paper: return "宣纸"
        case .thangka: return "唐卡"
        case .glacier: return "冰川"
        case .forest: return "墨绿"
        }
    }
}

struct Palette {
    let bg: Color, text: Color, sub: Color, accent: Color
    let tabOnBg: Color, tabOnFg: Color
    let soil: Color, english: Color, policy: Color, mao: Color, career: Color
}

func palette(for theme: AppTheme) -> Palette {
    func c(_ r: Double, _ g: Double, _ b: Double) -> Color { Color(red: r, green: g, blue: b) }
    switch theme {
    case .ink:
        return Palette(bg: c(0.05,0.10,0.14), text: c(0.93,0.95,0.94), sub: c(0.56,0.66,0.63),
                       accent: c(0.85,0.64,0.25), tabOnBg: c(0.93,0.95,0.94), tabOnFg: c(0.05,0.10,0.14),
                       soil: c(0.48,0.61,0.34), english: c(0.36,0.56,0.73), policy: c(0.54,0.42,0.66),
                       mao: c(0.72,0.45,0.30), career: c(0.31,0.56,0.55))
    case .paper:
        return Palette(bg: c(0.96,0.95,0.92), text: c(0.13,0.13,0.11), sub: c(0.45,0.44,0.40),
                       accent: c(0.70,0.23,0.18), tabOnBg: c(0.13,0.13,0.11), tabOnFg: c(0.96,0.95,0.92),
                       soil: c(0.37,0.48,0.27), english: c(0.24,0.42,0.56), policy: c(0.45,0.35,0.56),
                       mao: c(0.66,0.38,0.22), career: c(0.25,0.48,0.46))
    case .thangka:
        return Palette(bg: c(0.11,0.14,0.25), text: c(0.94,0.91,0.85), sub: c(0.62,0.64,0.72),
                       accent: c(0.89,0.70,0.30), tabOnBg: c(0.89,0.70,0.30), tabOnFg: c(0.11,0.14,0.25),
                       soil: c(0.79,0.37,0.29), english: c(0.50,0.69,0.79), policy: c(0.62,0.48,0.74),
                       mao: c(0.85,0.55,0.30), career: c(0.35,0.66,0.60))
    case .glacier:
        return Palette(bg: c(0.91,0.94,0.95), text: c(0.09,0.14,0.18), sub: c(0.40,0.48,0.53),
                       accent: c(0.12,0.48,0.55), tabOnBg: c(0.09,0.14,0.18), tabOnFg: c(0.91,0.94,0.95),
                       soil: c(0.42,0.56,0.35), english: c(0.29,0.50,0.71), policy: c(0.48,0.39,0.62),
                       mao: c(0.70,0.42,0.25), career: c(0.20,0.52,0.54))
    case .forest:
        return Palette(bg: c(0.07,0.14,0.11), text: c(0.90,0.94,0.91), sub: c(0.55,0.66,0.59),
                       accent: c(0.79,0.66,0.42), tabOnBg: c(0.90,0.94,0.91), tabOnFg: c(0.07,0.14,0.11),
                       soil: c(0.62,0.72,0.45), english: c(0.48,0.65,0.74), policy: c(0.58,0.47,0.68),
                       mao: c(0.76,0.50,0.32), career: c(0.38,0.62,0.55))
    case .glass:
        return palette(for: .ink)
    }
}

func themedCourseColor(_ name: String, _ pal: Palette) -> Color {
    switch name {
    case "土壤科学与土地管理": return pal.soil
    case "综合英语3", "英语视听说3": return pal.english
    case "公共政策学": return pal.policy
    case "毛泽东思想和中国特色社会主义理论体系概论": return pal.mao
    case "职业能力提升规划": return pal.career
    default:
        var hash: UInt64 = 5381
        for b in name.utf8 { hash = hash &* 33 &+ UInt64(b) }
        return Color(hue: Double(hash % 360) / 360.0, saturation: 0.45, brightness: 0.65)
    }
}

struct ThemePickerView: View {
    @AppStorage("appTheme") private var themeRaw = AppTheme.glass.rawValue
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("主题").font(.headline)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 86), spacing: 10)], spacing: 10) {
                ForEach(AppTheme.allCases, id: \.rawValue) { t in
                    Button {
                        withAnimation(Motion.page) { themeRaw = t.rawValue }
                    } label: {
                        VStack(spacing: 7) {
                            swatch(t)
                            Text(t.name).font(.subheadline.weight(themeRaw == t.rawValue ? .bold : .regular))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(themeRaw == t.rawValue
                                    ? Color.primary.opacity(0.14) : Color.primary.opacity(0.05),
                                    in: RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(PressableStyle())
                }
            }
        }
        .padding(16)
        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 24))
    }

    @ViewBuilder
    private func swatch(_ t: AppTheme) -> some View {
        if t == .glass {
            ZStack {
                LinearGradient(colors: [.blue, .purple, .teal],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                RoundedRectangle(cornerRadius: 6)
                    .fill(.white.opacity(0.35))
                    .frame(width: 30, height: 18)
            }
            .frame(width: 46, height: 32)
            .clipShape(RoundedRectangle(cornerRadius: 9))
        } else {
            let pal = palette(for: t)
            ZStack(alignment: .bottomLeading) {
                pal.bg
                Circle().fill(pal.accent).frame(width: 11, height: 11).padding(5)
            }
            .frame(width: 46, height: 32)
            .clipShape(RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).stroke(Color.primary.opacity(0.15)))
        }
    }
}

// MARK: - 主入口：玻璃主题走原界面，其余走新版式

struct ContentView: View {
    @AppStorage("appTheme") private var themeRaw = AppTheme.glass.rawValue
    var body: some View {
        if AppTheme(rawValue: themeRaw) == .glass {
            LegacyRootView()
        } else {
            ThemedRootView(theme: AppTheme(rawValue: themeRaw) ?? .ink)
        }
    }
}

struct ThemedRootView: View {
    let theme: AppTheme
    @State private var tab = 0
    var body: some View {
        let pal = palette(for: theme)
        ZStack(alignment: .bottom) {
            pal.bg.ignoresSafeArea()
            Group {
                switch tab {
                case 1: ThemedWeekView(pal: pal)
                case 2: ThemedSettingsView(pal: pal)
                default: ThemedTodayView(pal: pal, tab: $tab)
                }
            }
            .transition(.opacity)
            HStack(spacing: 4) {
                tabButton(0, "今日", pal)
                tabButton(1, "周课表", pal)
                tabButton(2, "设置", pal)
            }
            .padding(5)
            .background(pal.text.opacity(0.08), in: Capsule())
            .padding(.horizontal, 44)
            .padding(.bottom, 10)
        }
        .foregroundStyle(pal.text)
        .animation(Motion.page, value: tab)
    }

    private func tabButton(_ i: Int, _ label: String, _ pal: Palette) -> some View {
        Button { tab = i } label: {
            Text(label)
                .font(.subheadline.weight(tab == i ? .bold : .regular))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(tab == i ? pal.tabOnBg : Color.clear, in: Capsule())
                .foregroundStyle(tab == i ? pal.tabOnFg : pal.sub)
        }
        .buttonStyle(PressableStyle())
    }
}

struct ThemedTodayView: View {
    @EnvironmentObject var store: Store
    let pal: Palette
    @Binding var tab: Int
    @State private var detail: KBEntry?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header(now: context.date)
                    if let doc = store.doc {
                        content(doc: doc, now: context.date)
                    } else {
                        VStack(alignment: .leading, spacing: 12) {
                            Text(store.isLoading ? "正在加载课表…" : "还没有课表数据")
                                .font(.headline)
                            if !store.isLoading {
                                Button("去设置填数据地址") { tab = 2 }
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(pal.accent)
                            }
                        }
                        .padding(.top, 30)
                    }
                    if let err = store.errorMessage {
                        Text(err).font(.footnote).foregroundStyle(.orange).padding(.top, 14)
                    }
                }
                .padding(.horizontal, 22)
                .padding(.top, 16)
                .padding(.bottom, 96)
            }
            .refreshable { await store.refresh() }
        }
        .sheet(item: $detail) { ThemedDetailView(entry: $0, pal: pal) }
    }

    private func header(now: Date) -> some View {
        let cal = Schedule.calendar
        let week = store.doc.map { Schedule.weekNumber(doc: $0, date: now) } ?? 0
        let wd = Schedule.weekdayIndex(date: now)
        return VStack(alignment: .leading, spacing: 2) {
            Text("第 \(week) 周")
                .font(.footnote.weight(.semibold)).kerning(2)
                .foregroundStyle(pal.sub)
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text("\(cal.component(.day, from: now))")
                    .font(.system(size: 68, weight: .heavy))
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(cal.component(.month, from: now))月 · \(weekdayNames[wd])")
                        .font(.body.weight(.semibold))
                    Text("青海民族大学").font(.subheadline).foregroundStyle(pal.sub)
                }
            }
            Rectangle().fill(pal.text.opacity(0.14)).frame(height: 1)
                .padding(.vertical, 18)
        }
    }

    @ViewBuilder
    private func content(doc: KBDoc, now: Date) -> some View {
        let week = Schedule.weekNumber(doc: doc, date: now)
        let wd = Schedule.weekdayIndex(date: now)
        let classes = Schedule.classes(doc: doc, weekday: wd, week: week)
        let nowMin = Schedule.nowMinutes(now)
        let current = classes.first { $0.startMin <= nowMin && nowMin < $0.endMin }
        let next = classes.first { $0.startMin > nowMin }

        if classes.isEmpty {
            Text(week < 1 ? "还没开学" : "今日无课")
                .font(.title3.weight(.bold)).padding(.top, 12)
        } else {
            if let focus = current ?? next {
                Button { detail = focus.entry } label: {
                    focusBlock(focus, isCurrent: current != nil, nowMin: nowMin)
                }
                .buttonStyle(PressableStyle())
                .appearIn(0)
            } else {
                Text("今日课程已结束").font(.title3.weight(.bold)).padding(.bottom, 8)
            }
            ForEach(Array(classes.enumerated()), id: \.element.id) { i, c in
                Button { detail = c.entry } label: {
                    row(c, nowMin: nowMin, isNext: next?.id == c.id && current == nil)
                }
                .buttonStyle(PressableStyle())
                .appearIn(i + 1)
            }
        }
    }

    private func focusBlock(_ focus: DayClass, isCurrent: Bool, nowMin: Int) -> some View {
        let e = focus.entry
        let progress = isCurrent
            ? Double(nowMin - focus.startMin) / Double(max(focus.endMin - focus.startMin, 1)) : 0
        return HStack(alignment: .top, spacing: 14) {
            Rectangle().fill(pal.accent).frame(width: 3)
            VStack(alignment: .leading, spacing: 4) {
                Text(isCurrent ? "正在上课" : "下一节")
                    .font(.footnote.weight(.bold)).kerning(1.5)
                    .foregroundStyle(pal.accent)
                Text(e.course).font(.system(size: 27, weight: .heavy))
                    .multilineTextAlignment(.leading)
                Text("\(focus.startText) – \(focus.endText) · \(e.roomShort)\(e.campus.map { "（\($0)）" } ?? "")")
                    .font(.subheadline).foregroundStyle(pal.sub)
                if let teachers = e.teachers, !teachers.isEmpty {
                    Text(teachers.joined(separator: " / "))
                        .font(.subheadline).foregroundStyle(pal.sub)
                }
                if isCurrent {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(pal.text.opacity(0.14))
                            Capsule().fill(pal.accent)
                                .frame(width: geo.size.width * min(max(progress, 0), 1))
                        }
                    }
                    .frame(height: 4).padding(.top, 8)
                    .animation(Motion.page, value: progress)
                }
                Text(isCurrent ? "还有 \(focus.endMin - nowMin) 分钟下课"
                               : "还有 \(focus.startMin - nowMin) 分钟上课")
                    .font(.footnote).foregroundStyle(pal.sub).padding(.top, 2)
            }
            Spacer(minLength: 0)
        }
        .padding(.bottom, 22)
        .contentShape(Rectangle())
    }

    private func row(_ c: DayClass, nowMin: Int, isNext: Bool) -> some View {
        let past = c.endMin <= nowMin
        return VStack(spacing: 0) {
            Rectangle().fill(pal.text.opacity(0.09)).frame(height: 1)
            HStack(alignment: .top, spacing: 12) {
                Circle().fill(themedCourseColor(c.entry.course, pal))
                    .frame(width: 8, height: 8).padding(.top, 6)
                VStack(alignment: .leading, spacing: 1) {
                    Text(c.startText).font(.caption.monospacedDigit())
                    Text(c.endText).font(.caption.monospacedDigit())
                }
                .foregroundStyle(pal.sub).frame(width: 46, alignment: .leading)
                VStack(alignment: .leading, spacing: 2) {
                    Text(c.entry.course).font(.body.weight(.bold))
                        .multilineTextAlignment(.leading)
                    Text("\(c.entry.roomShort)\(c.entry.campus.map { " · \($0)" } ?? "")\(isNext ? " · 下一节" : "")")
                        .font(.caption).foregroundStyle(pal.sub)
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 13)
            .contentShape(Rectangle())
        }
        .opacity(past ? 0.38 : 1)
    }
}

struct ThemedWeekView: View {
    @EnvironmentObject var store: Store
    let pal: Palette
    @State private var week: Int?
    @State private var detail: KBEntry?
    @State private var weekDirection = 1

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let doc = store.doc {
                        let current = Schedule.weekNumber(doc: doc, date: Date())
                        let shown = week ?? min(max(current, 1), doc.total_weeks ?? 20)
                        header(doc: doc, shown: shown)
                        grid(doc: doc, week: shown,
                             rowH: max(36, (geo.size.height - 250) / 10))
                            .id(shown)
                            .transition(.asymmetric(
                                insertion: .move(edge: weekDirection > 0 ? .trailing : .leading)
                                    .combined(with: .opacity),
                                removal: .move(edge: weekDirection > 0 ? .leading : .trailing)
                                    .combined(with: .opacity)))
                    } else {
                        Text("还没有课表数据，去「设置」填数据地址")
                            .foregroundStyle(pal.sub).padding(.top, 40)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 96)
            }
        }
        .refreshable { await store.refresh() }
        .sheet(item: $detail) { ThemedDetailView(entry: $0, pal: pal) }
    }

    private func header(doc: KBDoc, shown: Int) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text("第 \(shown) 周")
                .font(.system(size: 32, weight: .heavy))
                .contentTransition(.numericText(value: Double(shown)))
            Spacer()
            Text(doc.semester.map { "\($0) 学期" } ?? "")
                .font(.footnote).foregroundStyle(pal.sub)
            HStack(spacing: 8) {
                Button {
                    weekDirection = -1
                    withAnimation(Motion.page) { week = max(shown - 1, 1) }
                } label: {
                    Image(systemName: "chevron.left")
                        .frame(width: 36, height: 36)
                        .background(pal.text.opacity(0.08), in: Circle())
                }
                .buttonStyle(PressableStyle())
                Button {
                    weekDirection = 1
                    withAnimation(Motion.page) { week = min(shown + 1, doc.total_weeks ?? 20) }
                } label: {
                    Image(systemName: "chevron.right")
                        .frame(width: 36, height: 36)
                        .background(pal.text.opacity(0.08), in: Circle())
                }
                .buttonStyle(PressableStyle())
            }
        }
    }

    private func grid(doc: KBDoc, week: Int, rowH: CGFloat) -> some View {
        VStack(spacing: 4) {
            weekdayHeader(doc: doc, week: week)
            HStack(alignment: .top, spacing: 4) {
                VStack(spacing: 0) {
                    ForEach(0..<10, id: \.self) { u in
                        Text("\(u + 1)").font(.caption2)
                            .foregroundStyle(pal.sub.opacity(0.7))
                            .frame(width: 18, height: rowH)
                    }
                }
                ForEach(0..<7, id: \.self) { wd in
                    dayColumn(doc: doc, weekday: wd, week: week, rowH: rowH)
                }
            }
        }
    }

    private func weekdayHeader(doc: KBDoc, week: Int) -> some View {
        let todayWd = Schedule.weekdayIndex(date: Date())
        let isCurrentWeek = week == Schedule.weekNumber(doc: doc, date: Date())
        let monday = Schedule.mondayOfWeek(doc: doc, week: week)
        let names = ["一", "二", "三", "四", "五", "六", "日"]
        return HStack(spacing: 4) {
            Color.clear.frame(width: 18, height: 36)
            ForEach(0..<7, id: \.self) { wd in
                let highlighted = isCurrentWeek && wd == todayWd
                VStack(spacing: 0) {
                    Text("周\(names[wd])").font(.caption2)
                    Text(dayNumber(monday: monday, offset: wd))
                        .font(.subheadline.weight(.bold))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
                .background(highlighted ? pal.accent : Color.clear,
                            in: RoundedRectangle(cornerRadius: 10))
                .foregroundStyle(highlighted ? pal.tabOnFg : pal.sub)
            }
        }
    }

    private func dayNumber(monday: Date?, offset: Int) -> String {
        guard let monday,
              let date = Schedule.calendar.date(byAdding: .day, value: offset, to: monday)
        else { return "" }
        return "\(Schedule.calendar.component(.day, from: date))"
    }

    private func dayColumn(doc: KBDoc, weekday: Int, week: Int, rowH: CGFloat) -> some View {
        let classes = Schedule.classes(doc: doc, weekday: weekday, week: week)
        return ZStack(alignment: .top) {
            Color.clear.frame(height: rowH * 10)
            ForEach(classes) { c in
                classBlock(c, rowH: rowH)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func classBlock(_ c: DayClass, rowH: CGFloat) -> some View {
        let height: CGFloat = rowH * CGFloat(c.entry.units.count) - 4
        let offsetY: CGFloat = rowH * CGFloat(c.entry.firstUnit) + 2
        return VStack(alignment: .leading, spacing: 2) {
            Text(c.entry.shortName).font(.caption2.weight(.bold)).lineLimit(3)
            Text(c.entry.roomShort).font(.system(size: 9)).opacity(0.85).lineLimit(2)
        }
        .foregroundStyle(.white)
        .padding(4)
        .frame(maxWidth: .infinity, minHeight: height, maxHeight: height, alignment: .topLeading)
        .background(themedCourseColor(c.entry.course, pal),
                    in: RoundedRectangle(cornerRadius: 10))
        .offset(y: offsetY)
        .onTapGesture { detail = c.entry }
    }
}

struct ThemedSettingsView: View {
    @EnvironmentObject var store: Store
    let pal: Palette
    @State private var draft = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("设置").font(.system(size: 32, weight: .heavy))
                ThemePickerView()
                VStack(alignment: .leading, spacing: 12) {
                    Text("课表数据地址").font(.headline)
                    TextField("https://…", text: $draft)
                        .textFieldStyle(.plain)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .keyboardType(.URL)
                        .padding(12)
                        .background(pal.text.opacity(0.08),
                                    in: RoundedRectangle(cornerRadius: 14))
                    Button {
                        store.dataURL = draft
                        Task { await store.refresh() }
                    } label: {
                        Text(store.isLoading ? "刷新中…" : "保存并刷新")
                            .font(.subheadline.weight(.bold))
                            .frame(maxWidth: .infinity).padding(.vertical, 12)
                            .background(pal.tabOnBg, in: Capsule())
                            .foregroundStyle(pal.tabOnFg)
                    }
                    .buttonStyle(PressableStyle())
                    Text("服务器每周自动抓取教务课表，app 打开即是最新数据，不用登录。")
                        .font(.footnote).foregroundStyle(pal.sub)
                }
                .padding(16)
                .background(pal.text.opacity(0.05), in: RoundedRectangle(cornerRadius: 24))
                if let doc = store.doc {
                    VStack(alignment: .leading, spacing: 8) {
                        row("学期", doc.semester ?? "—")
                        row("数据更新", doc.fetched ?? "—")
                        row("课程条目", "\(doc.entries.count) 条")
                        row("版本", appVersion)
                    }
                    .padding(16)
                    .background(pal.text.opacity(0.05), in: RoundedRectangle(cornerRadius: 24))
                }
                if let err = store.errorMessage {
                    Text(err).font(.footnote).foregroundStyle(.orange)
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 16)
            .padding(.bottom, 96)
        }
        .onAppear { draft = store.dataURL }
    }

    private var appVersion: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "—"
        return "\(v) (\(b))"
    }

    private func row(_ k: String, _ v: String) -> some View {
        HStack {
            Text(k).foregroundStyle(pal.sub)
            Spacer()
            Text(v).fontWeight(.semibold)
        }
        .font(.subheadline)
    }
}

struct ThemedDetailView: View {
    let entry: KBEntry
    let pal: Palette
    @Environment(\.dismiss) var dismiss

    var body: some View {
        ZStack {
            pal.bg.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top) {
                    Rectangle().fill(themedCourseColor(entry.course, pal))
                        .frame(width: 4, height: 54)
                    Text(entry.course).font(.title2.weight(.heavy))
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .frame(width: 36, height: 36)
                            .background(pal.text.opacity(0.08), in: Circle())
                    }
                    .buttonStyle(PressableStyle())
                }
                VStack(alignment: .leading, spacing: 10) {
                    detailRow("时间", "\(weekdayNames[entry.weekday]) 第\(entry.firstUnit + 1)-\(entry.lastUnit + 1)节")
                    detailRow("周次", entry.weeksText)
                    detailRow("教室", entry.room)
                    if let t = entry.teachers, !t.isEmpty {
                        detailRow("教师", t.joined(separator: " / "))
                    }
                    if let code = entry.code {
                        detailRow("课程代码", code)
                    }
                }
                Spacer()
            }
            .padding(22)
            .foregroundStyle(pal.text)
        }
        .presentationDetents([.medium])
    }

    private func detailRow(_ k: String, _ v: String) -> some View {
        HStack(alignment: .top) {
            Text(k).foregroundStyle(pal.sub).frame(width: 72, alignment: .leading)
            Text(v).fontWeight(.semibold)
            Spacer()
        }
        .font(.subheadline)
    }
}
