import SwiftUI

enum Theme {
    static let background = Color(red: 0.082, green: 0.090, blue: 0.098)
    static let face = Color(red: 0.125, green: 0.137, blue: 0.153)
    static let raised = Color(red: 0.169, green: 0.184, blue: 0.204)
    static let ink = Color(red: 0.957, green: 0.945, blue: 0.922)
    static let soft = Color(red: 0.663, green: 0.678, blue: 0.694)
    static let film = Color(red: 0.863, green: 0.776, blue: 0.627)
    static let line = Color.white.opacity(0.11)
    static let ease = Animation.timingCurve(0.32, 0.72, 0, 1, duration: 0.32)
}

/// 화면마다 하나뿐인 주 버튼
struct MainButton: ButtonStyle {
    var compact = false
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(compact ? .subheadline.weight(.semibold) : .body.weight(.semibold))
            .frame(maxWidth: compact ? nil : .infinity, minHeight: compact ? 48 : 52)
            .padding(.horizontal, 16)
            .foregroundStyle(enabled ? Theme.background : Theme.soft)
            .background(enabled ? Theme.ink : Theme.face, in: .rect(cornerRadius: 14))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(Theme.ease, value: configuration.isPressed)
    }
}

struct QuietButton: ButtonStyle {
    var color = Theme.soft
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline)
            .foregroundStyle(color)
            .frame(maxWidth: .infinity, minHeight: 48)
            .contentShape(.rect)
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

struct IconButton: View {
    let icon: String, label: String
    var action: () -> Void
    @Environment(\.isEnabled) private var enabled

    init(_ icon: String, _ label: String, action: @escaping () -> Void) { self.icon = icon; self.label = label; self.action = action }

    var body: some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 18, weight: .regular)).frame(width: 48, height: 48).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1 : 0.34)
        .accessibilityLabel(label)
    }
}

/// 여러 개 중 하나를 고르는 칸
struct Segments<Value: Hashable>: View {
    let label: String
    let options: [(Value, String)]
    let value: Value
    let choose: (Value) -> Void

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.0) { v, name in
                Button { choose(v) } label: {
                    Text(name).font(.subheadline).lineLimit(1).minimumScaleFactor(0.6).padding(.horizontal, 6)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .foregroundStyle(v == value ? Theme.ink : Theme.soft)
                        .background(v == value ? Theme.raised : .clear, in: .rect(cornerRadius: 10))
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(v == value ? .isSelected : [])
                .accessibilityLabel("\(label) \(name)")
            }
        }
        .padding(2)
        .background(Theme.face, in: .rect(cornerRadius: 12))
    }
}

/// 이름, 막대, 값이 한 줄에 있는 조절
struct ValueSlider: View {
    let label: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step = 1.0
    let text: String
    let done: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text(label).foregroundStyle(Theme.soft).frame(minWidth: 40, alignment: .leading)
            Slider(value: $value, in: range, step: step) { editing in if !editing { done() } }
                .accessibilityLabel(label).accessibilityValue(text)
            Text(text).monospacedDigit().frame(minWidth: 48, alignment: .trailing)
        }
        .font(.subheadline)
        .frame(minHeight: 48)
    }
}

struct ToastView: View {
    @Environment(AppModel.self) private var model
    let toast: Toast
    var body: some View {
        HStack {
            Text(toast.text).font(.subheadline)
            Spacer(minLength: 8)
            if toast.undo {
                Button(tr("되돌리기")) { model.undo(); model.hideToast() }
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.film).frame(minHeight: 48)
            }
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 48)
        .background(Theme.raised, in: .rect(cornerRadius: 14))
        .shadow(color: .black.opacity(0.4), radius: 14, y: 6)
        .padding(.horizontal, 16)
        .padding(.top, 60)
        .transition(.move(edge: .top).combined(with: .opacity))
    }
}

/// 아래에서 올라오는 창
struct BottomSheet<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.6).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 12) { content }
                .padding(.horizontal, 16).padding(.top, 24).padding(.bottom, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.face, in: UnevenRoundedRectangle(topLeadingRadius: 22, topTrailingRadius: 22))
                .background(alignment: .bottom) { Theme.face.frame(height: 60).offset(y: 60) }
        }
        .accessibilityAddTraits(.isModal)
    }
}

struct ImportSheet: View {
    @Environment(AppModel.self) private var model
    let job: AppModel.ImportJob
    var body: some View {
        BottomSheet {
            Text(job.fromCloud ? tr("iCloud에서 받고 있어요") : tr("Live Photo를 가져오고 있어요")).font(.headline)
            Text(tr("{0}개 중 {1}번째", job.count, job.index + 1)).font(.subheadline).foregroundStyle(Theme.soft).monospacedDigit()
            ProgressView(value: min((Double(job.index) + job.fraction) / Double(job.count), 1)).tint(Theme.film)
            Button(tr("취소")) { model.cancelImport() }.buttonStyle(QuietButton())
        }
    }
}

func seconds(_ frames: Int) -> String { tr("{0}초", String(format: "%.1f", Double(frames) / Double(fps))) }
