import SwiftUI

struct ContentView: View {
    @State private var model = PomodoroModel()
    @State private var showSettings = false
    @Environment(\.scenePhase) private var scenePhase
    @Namespace private var modeNamespace

    var body: some View {
        ZStack {
            background
            GeometryReader { proxy in
                ScrollView {
                    VStack(spacing: 20) {
                        header
                        modePicker
                        timerSection(diameter: ringDiameter(for: proxy.size))
                        cycleProgress
                        statsCard
                        controls
                        footer
                    }
                    .frame(maxWidth: 532)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 22)
                    .frame(maxWidth: .infinity, minHeight: proxy.size.height)
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .animation(.easeInOut(duration: 0.4), value: model.kind)
        .preferredColorScheme(.dark)
        .task(id: model.isRunning) {
            guard model.isRunning else { return }
            while model.isRunning, !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(200))
                guard !Task.isCancelled, model.isRunning else { break }
                model.tick()
            }
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                model.refresh()
            }
        }
        .onChange(of: model.completionCount) { _, _ in
            CompletionChime.shared.play()
        }
        .sensoryFeedback(.success, trigger: model.completionCount)
        .sheet(isPresented: $showSettings) {
            SettingsView(model: model)
        }
    }

    // MARK: - Palette

    private var palette: SessionPalette {
        SessionPalette.palette(for: model.kind)
    }

    private func ringDiameter(for size: CGSize) -> CGFloat {
        let available = min(size.width, size.height) - 104
        return min(max(available, 210), 300)
    }

    // MARK: - Background

    private var background: some View {
        ZStack {
            LinearGradient(
                colors: [palette.top, palette.bottom],
                startPoint: .top,
                endPoint: .bottom
            )
            RadialGradient(
                colors: [palette.accent.opacity(0.28), Color.clear],
                center: .topTrailing,
                startRadius: 10,
                endRadius: 460
            )
            RadialGradient(
                colors: [palette.secondary.opacity(0.16), Color.clear],
                center: .bottomLeading,
                startRadius: 20,
                endRadius: 420
            )
        }
        .ignoresSafeArea()
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [palette.accent.opacity(0.28), palette.secondary.opacity(0.16)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                Image(systemName: "timer")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(palette.accent)
            }
            .frame(width: 44, height: 44)
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
            )

            VStack(alignment: .leading, spacing: 2) {
                Text("番茄钟")
                    .font(.system(size: 24, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Text("专注当下，张弛有度")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.55))
            }

            Spacer(minLength: 8)

            Button {
                showSettings = true
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
                    .frame(width: 42, height: 42)
                    .background(Color.white.opacity(0.08), in: Circle())
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
                    .contentShape(Circle())
            }
            .buttonStyle(PressableButtonStyle())
            .accessibilityLabel("设置")
        }
    }

    // MARK: - Mode picker

    private var modePicker: some View {
        HStack(spacing: 4) {
            ForEach(SessionKind.allCases) { kind in
                let isSelected = model.kind == kind
                Button {
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.82)) {
                        model.select(kind: kind)
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: kind.icon)
                            .font(.system(size: 12, weight: .semibold))
                        Text(kind.title)
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                    }
                    .foregroundStyle(isSelected ? Color(red: 0.10, green: 0.07, blue: 0.10) : Color.white.opacity(0.62))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background {
                        if isSelected {
                            Capsule(style: .continuous)
                                .fill(
                                    LinearGradient(
                                        colors: [palette.accent, palette.secondary],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .matchedGeometryEffect(id: "modeSelection", in: modeNamespace)
                                .shadow(color: palette.accent.opacity(0.32), radius: 10, y: 4)
                        }
                    }
                    .contentShape(Capsule(style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Color.white.opacity(0.07), in: Capsule(style: .continuous))
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
        )
    }

    // MARK: - Timer ring

    private func timerSection(diameter: CGFloat) -> some View {
        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [palette.accent.opacity(0.20), Color.white.opacity(0.03)],
                        center: .center,
                        startRadius: 10,
                        endRadius: diameter * 0.52
                    )
                )

            Circle()
                .stroke(Color.white.opacity(0.08), lineWidth: 20)

            Circle()
                .trim(from: 0, to: model.progress)
                .stroke(
                    AngularGradient(
                        colors: [palette.accent, palette.secondary, palette.accent],
                        center: .center
                    ),
                    style: StrokeStyle(lineWidth: 20, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .shadow(color: palette.accent.opacity(0.45), radius: 12)
                .animation(.easeInOut(duration: 0.25), value: model.progress)

            VStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: model.isRunning ? "bolt.fill" : model.kind.icon)
                        .font(.system(size: 10, weight: .semibold))
                    Text(model.statusText)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                }
                .foregroundStyle(palette.accent)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(palette.accent.opacity(0.12), in: Capsule(style: .continuous))

                Text(model.formattedTime)
                    .font(.system(size: diameter * 0.22, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .contentTransition(.numericText(countsDown: true))
                    .animation(.easeInOut(duration: 0.2), value: model.remainingSeconds)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)

                Text("共 \(model.totalSeconds / 60) 分钟")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.45))
            }
            .padding(.horizontal, 24)
        }
        .frame(width: diameter, height: diameter)
        .padding(.vertical, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(model.kind.title)，剩余 \(model.formattedTime)，\(model.statusText)")
    }

    // MARK: - Cycle progress

    private var cycleProgress: some View {
        VStack(spacing: 10) {
            HStack {
                Text("本轮进度")
                Spacer()
                Text("\(model.completedInCycle) / \(model.sessionsBeforeLongBreak)")
                    .monospacedDigit()
            }
            .font(.system(size: 12, weight: .semibold, design: .rounded))
            .foregroundStyle(.white.opacity(0.6))

            HStack(spacing: 8) {
                ForEach(0..<model.sessionsBeforeLongBreak, id: \.self) { index in
                    Capsule(style: .continuous)
                        .fill(
                            index < model.completedInCycle
                                ? AnyShapeStyle(
                                    LinearGradient(
                                        colors: [palette.accent, palette.secondary],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                : AnyShapeStyle(Color.white.opacity(0.12))
                        )
                        .frame(height: 6)
                        .frame(maxWidth: .infinity)
                }
            }
            .animation(.spring(response: 0.4, dampingFraction: 0.8), value: model.completedInCycle)
            .animation(.easeInOut(duration: 0.35), value: model.sessionsBeforeLongBreak)
        }
    }

    // MARK: - Daily statistics

    private var statsCard: some View {
        HStack(spacing: 0) {
            statItem(
                icon: "checkmark.seal.fill",
                title: "今日番茄",
                value: "\(model.completedToday)",
                unit: "个"
            )
            Rectangle()
                .fill(Color.white.opacity(0.10))
                .frame(width: 1, height: 46)
            statItem(
                icon: "flame.fill",
                title: "专注时长",
                value: "\(model.focusMinutesToday)",
                unit: "分钟"
            )
        }
        .padding(.vertical, 16)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
        )
    }

    private func statItem(icon: String, title: String, value: String, unit: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(palette.accent)
                .frame(width: 34, height: 34)
                .background(palette.accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.55))
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(value)
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .contentTransition(.numericText())
                    Text(unit)
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.55))
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 10)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Controls

    private var controls: some View {
        HStack(spacing: 12) {
            Button {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                    model.reset()
                }
            } label: {
                Image(systemName: "arrow.counterclockwise")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
                    .frame(width: 54, height: 54)
                    .background(Color.white.opacity(0.08), in: Circle())
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
                    .contentShape(Circle())
            }
            .buttonStyle(PressableButtonStyle())
            .disabled(!model.canReset)
            .opacity(model.canReset ? 1 : 0.35)
            .accessibilityLabel("重置")

            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    model.toggleRunning()
                }
            } label: {
                HStack(spacing: 9) {
                    Image(systemName: model.primaryActionIcon)
                        .font(.system(size: 16, weight: .bold))
                    Text(model.primaryActionTitle)
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                }
                .foregroundStyle(Color(red: 0.10, green: 0.07, blue: 0.10))
                .frame(maxWidth: .infinity)
                .frame(height: 58)
                .background(
                    LinearGradient(
                        colors: [palette.accent, palette.secondary],
                        startPoint: .leading,
                        endPoint: .trailing
                    ),
                    in: Capsule(style: .continuous)
                )
                .shadow(color: palette.accent.opacity(0.35), radius: 16, y: 8)
                .contentShape(Capsule(style: .continuous))
            }
            .buttonStyle(PressableButtonStyle())
            .keyboardShortcut(.space, modifiers: [])
            .accessibilityLabel(model.primaryActionTitle)

            Button {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                    model.skip()
                }
            } label: {
                Image(systemName: "forward.end.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
                    .frame(width: 54, height: 54)
                    .background(Color.white.opacity(0.08), in: Circle())
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
                    .contentShape(Circle())
            }
            .buttonStyle(PressableButtonStyle())
            .accessibilityLabel("跳过当前阶段")
        }
    }

    // MARK: - Footer

    private var footer: some View {
        Group {
            #if os(macOS)
            HStack(spacing: 6) {
                Image(systemName: "keyboard")
                Text("按空格键 开始 / 暂停")
            }
            #else
            Text("专注当下，拒绝分心")
            #endif
        }
        .font(.system(size: 11, weight: .medium, design: .rounded))
        .foregroundStyle(.white.opacity(0.35))
        .padding(.top, 2)
    }
}

// MARK: - Settings

private struct SettingsView: View {
    @Bindable var model: PomodoroModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            settingsBackground
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        heading
                        durationSection
                        rhythmSection
                        note
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 26)
                    .padding(.bottom, 12)
                }
                .scrollIndicators(.hidden)

                doneButton
                    .padding(.horizontal, 24)
                    .padding(.top, 8)
                    .padding(.bottom, 22)
            }
        }
        .preferredColorScheme(.dark)
        .modifier(SettingsPresentationModifier())
    }

    private var settingsBackground: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.12, green: 0.10, blue: 0.15),
                    Color(red: 0.05, green: 0.05, blue: 0.09)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            RadialGradient(
                colors: [SettingsPalette.focus.opacity(0.20), Color.clear],
                center: .topTrailing,
                startRadius: 10,
                endRadius: 340
            )
        }
        .ignoresSafeArea()
    }

    private var heading: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                Text("设置")
                    .font(.system(size: 26, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Text("按自己的节奏安排专注与休息")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.5))
            }
            Spacer(minLength: 8)
            ZStack {
                Circle()
                    .fill(Color.white.opacity(0.07))
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.8))
            }
            .frame(width: 42, height: 42)
            .overlay(Circle().strokeBorder(Color.white.opacity(0.10), lineWidth: 1))
        }
        .padding(.top, 6)
    }

    private var durationSection: some View {
        section(title: "时长") {
            DurationSettingRow(
                title: "专注时长",
                subtitle: "每个番茄的专注时间",
                icon: "brain.head.profile",
                value: $model.focusMinutes,
                range: PomodoroModel.focusRange,
                tint: SettingsPalette.focus
            )
            rowDivider
            DurationSettingRow(
                title: "短休息",
                subtitle: "普通番茄之间的短暂休息",
                icon: "cup.and.saucer.fill",
                value: $model.shortBreakMinutes,
                range: PomodoroModel.shortBreakRange,
                tint: SettingsPalette.mint
            )
            rowDivider
            DurationSettingRow(
                title: "长休息",
                subtitle: "完成一轮番茄后的恢复时间",
                icon: "leaf.fill",
                value: $model.longBreakMinutes,
                range: PomodoroModel.longBreakRange,
                tint: SettingsPalette.indigo
            )
        }
    }

    private var rhythmSection: some View {
        section(title: "节奏") {
            DurationSettingRow(
                title: "每轮番茄数",
                subtitle: "完成后进入长休息",
                icon: "repeat",
                value: $model.sessionsBeforeLongBreak,
                range: PomodoroModel.cycleRange,
                unit: "个",
                tint: SettingsPalette.amber
            )
            rowDivider
            HStack(spacing: 12) {
                Image(systemName: "arrow.triangle.2.circlepath")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(SettingsPalette.mint)
                    .frame(width: 34, height: 34)
                    .background(
                        SettingsPalette.mint.opacity(0.16),
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                    )
                VStack(alignment: .leading, spacing: 2) {
                    Text("自动开始下一阶段")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                    Text("一个阶段结束后无需手动点击")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.45))
                }
                Spacer(minLength: 8)
                Toggle(isOn: $model.autoStartNext) {
                    EmptyView()
                }
                .labelsHidden()
                .toggleStyle(.switch)
                .tint(SettingsPalette.focus)
                .accessibilityLabel("自动开始下一阶段")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
        }
    }

    private var note: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(SettingsPalette.mint)
            Text("设置会自动保存，下次打开时继续使用。")
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.45))
        }
        .padding(.horizontal, 4)
    }

    private var doneButton: some View {
        Button {
            dismiss()
        } label: {
            Text("完成")
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(Color(red: 0.10, green: 0.07, blue: 0.10))
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .background(
                    LinearGradient(
                        colors: [SettingsPalette.focus, SettingsPalette.amber],
                        startPoint: .leading,
                        endPoint: .trailing
                    ),
                    in: Capsule(style: .continuous)
                )
                .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(PressableButtonStyle())
    }

    private var rowDivider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.08))
            .frame(height: 1)
            .padding(.leading, 60)
    }

    private func section<Content: View>(
        title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.45))
                .padding(.leading, 4)
            VStack(spacing: 0) {
                content()
            }
            .padding(.vertical, 4)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.09), lineWidth: 1)
            )
        }
    }
}

private struct DurationSettingRow: View {
    let title: String
    let subtitle: String
    let icon: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    var unit: String = "分钟"
    let tint: Color

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 34, height: 34)
                .background(tint.opacity(0.16), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                Text(subtitle)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.45))
            }
            Spacer(minLength: 8)
            HStack(spacing: 10) {
                StepButton(
                    systemName: "minus",
                    tint: tint,
                    disabled: value <= range.lowerBound
                ) {
                    value -= 1
                }
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text("\(value)")
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .contentTransition(.numericText())
                        .animation(.easeOut(duration: 0.16), value: value)
                        .frame(minWidth: 28, alignment: .trailing)
                    Text(unit)
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.45))
                }
                StepButton(
                    systemName: "plus",
                    tint: tint,
                    disabled: value >= range.upperBound
                ) {
                    value += 1
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }
}

private struct StepButton: View {
    let systemName: String
    let tint: Color
    let disabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(disabled ? Color.white.opacity(0.2) : Color.white.opacity(0.9))
                .frame(width: 30, height: 30)
                .background(Color.white.opacity(disabled ? 0.04 : 0.09), in: Circle())
                .overlay(
                    Circle()
                        .strokeBorder(
                            disabled ? Color.white.opacity(0.05) : tint.opacity(0.35),
                            lineWidth: 1
                        )
                )
                .contentShape(Circle())
        }
        .buttonStyle(PressableButtonStyle())
        .disabled(disabled)
        .accessibilityLabel(systemName == "plus" ? "增加" : "减少")
    }
}

private struct SettingsPresentationModifier: ViewModifier {
    func body(content: Content) -> some View {
        #if os(macOS)
        content.frame(width: 440, height: 660)
        #else
        #if os(iOS)
        content
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        #else
        content
        #endif
        #endif
    }
}

private struct PressableButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .opacity(configuration.isPressed ? 0.88 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

// MARK: - Colors

private struct SessionPalette {
    let accent: Color
    let secondary: Color
    let top: Color
    let bottom: Color

    static func palette(for kind: SessionKind) -> SessionPalette {
        switch kind {
        case .focus:
            return SessionPalette(
                accent: Color(red: 1.00, green: 0.40, blue: 0.33),
                secondary: Color(red: 1.00, green: 0.68, blue: 0.36),
                top: Color(red: 0.20, green: 0.09, blue: 0.12),
                bottom: Color(red: 0.07, green: 0.05, blue: 0.09)
            )
        case .shortBreak:
            return SessionPalette(
                accent: Color(red: 0.30, green: 0.85, blue: 0.69),
                secondary: Color(red: 0.35, green: 0.72, blue: 0.95),
                top: Color(red: 0.07, green: 0.16, blue: 0.17),
                bottom: Color(red: 0.04, green: 0.07, blue: 0.10)
            )
        case .longBreak:
            return SessionPalette(
                accent: Color(red: 0.58, green: 0.66, blue: 1.00),
                secondary: Color(red: 0.78, green: 0.58, blue: 1.00),
                top: Color(red: 0.11, green: 0.11, blue: 0.24),
                bottom: Color(red: 0.05, green: 0.05, blue: 0.11)
            )
        }
    }
}

private enum SettingsPalette {
    static let focus = Color(red: 1.00, green: 0.40, blue: 0.33)
    static let mint = Color(red: 0.30, green: 0.85, blue: 0.69)
    static let indigo = Color(red: 0.58, green: 0.66, blue: 1.00)
    static let amber = Color(red: 1.00, green: 0.68, blue: 0.36)
}

#Preview {
    ContentView()
}

#Preview("设置") {
    SettingsView(model: PomodoroModel())
}
