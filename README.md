# Still

Live Photo를 이어 붙이는 iPhone 앱입니다. 컬러 영상이 움직이다가 고른 순간에 딱 멈추고, 그 자리에 흑백 사진이 1초 뜬 뒤 다음 장면으로 넘어갑니다. 결과는 1080×1920, 30fps, 소리 없는 MP4입니다.

모든 처리는 iPhone 안에서 합니다. 계정, 광고, 추적, 서버 업로드가 없습니다.

## 내 iPhone에 설치하기

준비물: Xcode 16 이상이 있는 Mac, iOS 17 이상 iPhone, Apple ID (유료 개발자 등록은 필요 없습니다)

1. 저장소를 내려받고 `Still.xcodeproj`를 엽니다.
2. 왼쪽 맨 위의 **Still**을 누르고 **TARGETS → Still → Signing & Capabilities**에서 **Team**을 내 Apple ID로 고릅니다.
3. Bundle Identifier 오류가 나면 `com.내영문이름.still`처럼 겹치지 않는 이름으로 바꿉니다.
4. iPhone을 연결하고, iPhone의 **설정 → 개인정보 보호 및 보안 → 개발자 모드**를 켭니다.
5. 위쪽 기기 목록에서 내 iPhone을 고르고 **▶**를 누릅니다.
6. ‘신뢰하지 않는 개발자’가 나오면 **설정 → 일반 → VPN 및 기기 관리**에서 신뢰를 누른 뒤 다시 실행합니다.

무료 Apple ID로 설치한 앱은 7일 뒤 열리지 않습니다. 다시 연결해 ▶를 누르면 되고, 편집하던 내용은 남습니다.

### 새 버전 받기

`git pull` 후 Xcode에서 ▶를 누릅니다. 앱을 지우지 않으면 편집 내용이 유지됩니다.

편집은 여러 개가 각각 저장됩니다. 화면 문구는 한국어와 영어가 있고, 앱의 설정에서 바꿀 수 있습니다.

## 구조

| 위치 | 하는 일 |
|---|---|
| `Still/Core` | 장면 값, 시간과 위치 계산, 인화 곡선, 실행 취소. Apple SDK 없이 테스트됩니다 |
| `Still/Media` | 사진 보관함, Live Photo 영상 꺼내기, 합성, 저장 |
| `Still/Views` | 화면 |
| `CoreTests` | `swift test` |
| `StillTests` | 시뮬레이터에서 합성, 저장, 화면을 확인 |

편집 미리보기, 이어보기, 저장은 모두 `Renderer`를 씁니다.

## 실기에서 확인할 것

시뮬레이터로는 확인할 수 없는 항목입니다. 확인한 뒤에만 표시합니다.

- [x] 실제 Live Photo를 골라 편집 화면까지 가져온다
- [ ] 여러 장면이 고른 순서대로 이어진다
- [ ] 포커스 사각형을 모서리로 키우고, 가운데로 옮기고, 두 손가락으로 확대·축소할 때 매끄럽다
- [ ] iPhone에서 만든 앨범이 목록에 나온다
- [ ] iCloud에만 있는 Live Photo를 받고, 받는 중 취소가 된다
- [ ] 사진 앱에서 편집한 Live Photo, HDR로 찍은 Live Photo의 색이 자연스럽다
- [ ] 접근을 ‘선택한 사진만’, ‘허용 안 함’으로 했을 때 고를 수 있다
- [ ] 사진이 뜰 때 배경이 튀지 않고 얼굴이 원래 자리와 맞는다
- [ ] 저장한 영상이 사진 앱에 있고, 미리보기와 같다
- [ ] 10장면 저장 중 앱이 꺼지거나 심하게 뜨거워지지 않는다
- [ ] VoiceOver와 큰 글자로 고르기부터 저장까지 할 수 있다

## 예시 카툰

`Still/demo.mp4`는 Still을 위해 새로 그린 카툰입니다. 다른 사람의 그림, 사진, 영상을 쓰지 않았고 실제 인물도 아닙니다. 그림은 모두 `docs/demo/cartoon.js`에 있고, `node docs/demo/make.js Still/demo.mp4`로 다시 만들 수 있습니다. 앱의 실제 화면이 아니라 연출을 설명하는 그림입니다.

App Store 등록 내용은 [docs/APP_STORE.md](docs/APP_STORE.md), 개인정보 처리방침은 [PRIVACY.md](PRIVACY.md), 지원 안내는 [SUPPORT.md](SUPPORT.md), 외부 테스트 순서는 [docs/TESTFLIGHT.md](docs/TESTFLIGHT.md)에 있습니다.
