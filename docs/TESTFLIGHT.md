# TestFlight 외부 테스트

외부 테스터에게는 링크 하나만 보내면 됩니다. 테스터는 Apple의 TestFlight 앱에서 Still을 설치합니다. 첫 빌드는 Apple의 베타 심사를 거쳐야 링크로 설치할 수 있습니다.

준비물: Apple Developer Program 가입, **Xcode 26 이상**(2026년 4월 28일부터 필수). 빌드 하나는 90일 동안 쓸 수 있고, 외부 테스터는 1만 명까지 초대할 수 있습니다.

## 1. 앱 등록 (한 번만)

1. [App Store Connect](https://appstoreconnect.apple.com) › 앱 › **+** › 새로운 앱
2. 플랫폼 iOS, 이름 `Still: 멈춘 한 장`, 기본 언어 한국어, SKU `still`
3. 번들 ID는 Xcode의 Signing & Capabilities에 적힌 값과 **같은 것**을 고른다

이름이 이미 쓰이고 있으면 다른 이름으로 바꾼다. iPhone 화면에 보이는 이름은 `Still` 그대로다. 번들 ID는 빌드를 올린 뒤에는 바꿀 수 없다.

## 2. 빌드 올리기

1. Xcode › Still 타깃 › General: **Version** `1.0.0`, **Build** `1`. 다시 올릴 때마다 Build를 1씩 올린다
2. 위쪽 기기 선택을 **Any iOS Device (arm64)** 로 바꾼다
3. 메뉴 **Product › Archive**
4. 창이 열리면 **Distribute App › App Store Connect › Distribute**. ‘TestFlight Internal Only’를 고르면 외부 테스트에 쓸 수 없다
5. App Store Connect의 TestFlight 탭에서 처리가 끝나기를 기다린다

## 3. 내 iPhone에서 먼저 확인

TestFlight › 내부 테스트 › **+** 로 그룹을 만들어 본인을 넣는다. 심사 없이 바로 설치된다. 아래를 한 번씩 해 본 뒤 외부에 연다.

- [ ] Live Photo 두 장을 골라 이어 붙인다
- [ ] 포커스를 옮기고, 모서리로 키우고, 두 손가락으로 확대·축소한다
- [ ] 저장하기를 눌러 사진 앱에서 영상을 본다
- [ ] 앱을 완전히 닫았다 열어 최근 편집을 다시 연다
- [ ] 사진 접근을 ‘허용 안 함’으로 하고도 고를 수 있다

## 4. 외부 테스트 열기

1. TestFlight › **테스트 정보**에 아래 내용을 넣는다
2. 외부 테스트 › **+** › 그룹 이름 `친구들`
3. 그룹의 빌드 › **+** › 올린 빌드를 고르고 심사에 제출한다
4. 승인되면 그룹에서 **공개 링크**를 켜고 인원을 제한한다(처음에는 20~30명)

### 베타 앱 설명 (한국어)

```
Still은 iPhone으로 찍은 Live Photo를 이어 붙여 짧은 세로 영상으로 만드는 앱이에요. 움직이던 순간이 딱 멈추고, 그 자리에 흑백 사진 한 장이 놓여요.

사진은 iPhone 안에서만 처리하고 서버로 보내지 않아요. 가입도 필요 없어요.
```

### Beta App Description (English)

```
Still joins the Live Photos you took on your iPhone into a short vertical video. A moving moment stops, and a black-and-white photo settles right where it was.

Your photos are processed on your iPhone and never sent to a server. No sign-up needed.
```

### 테스트할 내용

```
1. Live Photo를 2~3장 골라 영상 하나를 끝까지 만들어 저장해 주세요.
2. 포커스 화면에서 사진이 될 부분을 원하는 대로 맞출 수 있었나요?
3. 막히거나 무엇을 눌러야 할지 몰랐던 순간이 있었나요?
4. 완성한 영상을 누군가에게 보내거나 올리고 싶었나요?

화면을 캡처하면 TestFlight에서 바로 의견을 보낼 수 있어요. 캡처에는 고른 사진이 보일 수 있으니 확인하고 보내 주세요.
```

### What to Test

```
1. Pick 2–3 Live Photos and save one finished video.
2. Could you frame the photo the way you wanted in Focus?
3. Was there a moment you got stuck or didn’t know what to tap?
4. Would you send or post the video you made?

Take a screenshot to send feedback through TestFlight. It may show the photos you chose, so check it before sending.
```

### 나머지 항목

| 항목 | 값 |
|---|---|
| 피드백 이메일 | yongju5138@gmail.com |
| 개인정보 처리방침 URL | `https://github.com/yjhong33/still/blob/main/PRIVACY.md` |
| 로그인 필요 | 아니요 |
| 연락처 | 본인 이름, 전화번호, 이메일. 심사에만 쓰인다 |
| 심사 메모 | [APP_STORE.md](APP_STORE.md)의 ‘심사 메모’ |

## 5. 테스터에게 보낼 말

```
Live Photo를 이어 붙여 짧은 영상으로 만드는 앱 Still을 테스트하고 있어요.
아래 링크를 iPhone에서 열고 TestFlight로 설치하면 돼요. iOS 17 이상이면 됩니다.
영상 하나를 끝까지 만들어 보고, 막힌 곳이 있으면 화면을 캡처해 보내 주세요. 5분이면 돼요!

[공개 링크]
```

## 무엇을 볼지

기능보다 **처음 쓰는 사람이 설명 없이 영상 하나를 저장하는지**를 먼저 본다. Still에는 추적 도구가 없으므로 직접 물어야 한다.

| 질문 | 다음 단계로 갈 기준 |
|---|---|
| 도움 없이 저장까지 했나 | 10명 중 8명 이상 |
| 앱이 꺼지거나 저장에 실패했나 | 0건 |
| 만든 영상을 실제로 보내거나 올렸나 | 10명 중 3명 이상 |

숫자는 출발점으로 정한 값이다. 첫 5명의 의견을 보고 고친다.
