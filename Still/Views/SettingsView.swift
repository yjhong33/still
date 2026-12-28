import Photos
import SwiftUI

struct SettingsView: View {
    enum Page { case main, privacy, licenses }
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var phase
    @AppStorage(Language.key) private var language = Language.system.rawValue
    @State private var page = Page.main
    @State private var access = PHPhotoLibrary.authorizationStatus(for: .readWrite)

    init(page: Page = .main) { _page = State(initialValue: page) }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Text(title).font(.headline).accessibilityAddTraits(.isHeader)
                if page != .main { HStack { IconButton("chevron.left", tr("뒤로")) { page = .main }; Spacer() } }
            }
            .frame(maxWidth: .infinity, minHeight: 48)
            .padding(.horizontal, 4)
            ScrollView {
                Group {
                    switch page {
                    case .main: main
                    case .privacy: PrivacyPolicy()
                    case .licenses: licenses
                    }
                }
                .padding(16)
            }
            .id(page)
        }
        .onChange(of: phase) { access = PHPhotoLibrary.authorizationStatus(for: .readWrite) }
    }

    private var title: String {
        switch page {
        case .main: tr("설정")
        case .privacy: tr("개인정보 처리방침")
        case .licenses: tr("출처와 라이선스")
        }
    }

    private var main: some View {
        VStack(alignment: .leading, spacing: 24) {
            group {
                row(tr("사진 접근"), "photo.on.rectangle", value: accessText) { if let u = URL(string: UIApplication.openSettingsURLString) { openURL(u) } }
            }
            group {
                VStack(alignment: .leading, spacing: 8) {
                    Label(tr("언어"), systemImage: "globe")
                    Segments(label: tr("언어"), options: [(Language.system, tr("기기 설정")), (.ko, "한국어"), (.en, "English")], value: Language(rawValue: language) ?? .system) { language = $0.rawValue }
                }
                .padding(.horizontal, 16).padding(.vertical, 12)
            }
            VStack(alignment: .leading, spacing: 8) {
                Text(tr("정보")).font(.subheadline).foregroundStyle(Theme.soft).padding(.leading, 4).accessibilityAddTraits(.isHeader)
                group {
                    row(tr("개인정보 처리방침"), "hand.raised") { page = .privacy }
                    line
                    row(tr("출처와 라이선스"), "doc.text") { page = .licenses }
                    line
                    row(tr("문의하기"), "envelope", value: PrivacyPolicy.email, action: write)
                }
            }
            VStack(spacing: 4) {
                Text(tr("Still {0} · 만든 사람 Yongju Hong", version)).font(.subheadline)
                Text("© 2026 Moment Lab. All rights reserved.").font(.footnote)
            }
            .foregroundStyle(Theme.soft).multilineTextAlignment(.center).frame(maxWidth: .infinity)
        }
    }

    /// 메일 앱이 없으면 주소를 복사해 둔다.
    private func write() {
        openURL(PrivacyPolicy.contact) { opened in
            guard !opened else { return }
            UIPasteboard.general.string = PrivacyPolicy.email
            model.say(tr("이메일 주소를 복사했어요"))
        }
    }

    private var licenses: some View {
        VStack(alignment: .leading, spacing: 24) {
            Text(tr("예시 카툰은 Still을 위해 직접 그렸어요. 다른 사람의 그림, 사진, 영상은 쓰지 않았고 실제 인물도 아니에요."))
            VStack(alignment: .leading, spacing: 12) {
                Text(tr("앱")).font(.headline)
                Text(tr("Still은 외부 라이브러리 없이 Apple의 기본 기능만으로 만들었어요.")).font(.subheadline)
            }
        }
    }

    private var version: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "" }
    private var accessText: String {
        switch access {
        case .authorized: tr("전체 허용")
        case .limited: tr("선택한 사진만")
        case .notDetermined: tr("아직 묻지 않음")
        default: tr("꺼짐")
        }
    }

    private var line: some View { Divider().overlay(Theme.line).padding(.leading, 52) }

    private func group(@ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 0) { content() }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.face, in: .rect(cornerRadius: 14))
    }

    private func row(_ name: String, _ icon: String, value: String = "", action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon).frame(width: 24).accessibilityHidden(true)
                Text(name)
                Spacer(minLength: 8)
                Text(value).font(.subheadline).foregroundStyle(Theme.soft).lineLimit(1).minimumScaleFactor(0.7)
                Image(systemName: "chevron.right").font(.footnote).foregroundStyle(Theme.soft).accessibilityHidden(true)
            }
            .padding(.horizontal, 16).frame(minHeight: 52).contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

struct PrivacyPolicy: View {
    static let email = "yongju5138@gmail.com"
    static let contact = URL(string: "mailto:\(email)?subject=Still")!

    private var items: [(String, String)] {
        [(tr("한 줄 요약"), tr("Still은 사진과 영상을 서버로 보내지 않아요. 계정도 없고, 개인정보를 수집하거나 추적하지 않아요.")),
         (tr("수집하는 정보"), tr("없어요. 이름, 연락처, 기기 식별자, 위치를 모으지 않고, 분석이나 광고 도구도 쓰지 않아요.")),
         (tr("사진 접근"), tr("이어 붙일 Live Photo를 앨범별로 보여 주고, 완성한 영상을 저장하기 위해서만 써요. 접근 범위는 iPhone 설정에서 언제든 바꿀 수 있어요.")),
         (tr("얼굴 위치"), tr("포커스를 처음 놓을 자리를 정하려고 iPhone 안에서 얼굴의 위치만 찾아요. 누구인지 알아보지 않고, 얼굴 정보를 따로 저장하지 않아요.")),
         (tr("저장 위치"), tr("고른 Live Photo의 영상 복사본과 편집은 앱 안에 저장돼요. iPhone을 iCloud나 컴퓨터에 백업하면 백업에 포함될 수 있어요. 편집을 지우면 복사본도 지워지고, 앱을 지우면 모두 지워져요.")),
         (tr("기기 밖으로 나가는 경우"), tr("내가 직접 영상을 공유할 때만이에요. iCloud에만 있는 사진은 iOS가 Apple에서 내려받아요.")),
         (tr("바뀌는 경우"), tr("이 방침이 바뀌면 앱에 날짜와 함께 알려 드려요."))]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            Text(tr("시행일 2026년 12월 28일")).font(.footnote).foregroundStyle(Theme.soft)
            ForEach(items, id: \.0) { title, text in
                VStack(alignment: .leading, spacing: 8) {
                    Text(title).font(.headline).accessibilityAddTraits(.isHeader)
                    Text(text).font(.subheadline)
                }
            }
            Link(tr("문의: {0}", PrivacyPolicy.email), destination: PrivacyPolicy.contact).font(.subheadline).frame(minHeight: 48)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
