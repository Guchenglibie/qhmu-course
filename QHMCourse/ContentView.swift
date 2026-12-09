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

struct ContentView: View {
    @EnvironmentObject var store: Store
    @State private var tab = 0

    var body: some View {
        ZStack {
            BackgroundView()
            TabView(selection: $tab) {
                TodayView(tab: $tab)
                    .tabItem { Label("今日", systemImage: "calendar") }
                    .tag(0)
                WeekView()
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

struct TodayView: View {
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

struct WeekView: View {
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
