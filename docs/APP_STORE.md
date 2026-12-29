# App Store 등록

App Store Connect에 옮겨 적을 내용입니다. 심사 결과는 Apple이 정하며, 이 문서는 통과를 보장하지 않습니다.

## 준비 상태

| 항목 | 상태 |
|---|---|
| 개인정보 처리방침 | 앱 안(설정), `https://github.com/yjhong33/still/blob/main/PRIVACY.md` |
| 지원 URL | `https://github.com/yjhong33/still/blob/main/SUPPORT.md` |
| 개인정보 매니페스트 | `Still/PrivacyInfo.xcprivacy`. 수집과 추적 없음, 필요한 API 사유 3개 |
| 사진 권한 문구 | 한국어, 영어 |
| 예시 카툰 | Still을 위해 새로 그림. 외부 자료와 실제 인물 없음 |
| 외부 라이브러리 | 없음 |
| 암호화 신고 | `ITSAppUsesNonExemptEncryption = false` |
| 아이콘 | 1024×1024, 투명 없음 |

## 올리기 전에 할 일

- [ ] README의 ‘실기에서 확인할 것’을 iPhone에서 확인한다
- [ ] Bundle Identifier를 정한다. 등록한 뒤에는 바꿀 수 없다
- [ ] 앱 이름을 쓸 수 있는지 App Store Connect에서 확인한다. `Still`만으로는 이미 쓰이고 있을 수 있다
- [ ] 스크린샷(1206×2622)을 ‘iPhone with Dynamic Island (medium display)’ 칸에 올린다. `docs/store/screens/ko`, `en`에 다섯 장씩 있다. 실제 앱 화면이며 사람 사진 대신 직접 그린 카툰을 넣었다. 화면이 바뀌면 GitHub Actions의 `Store screens`를 돌린 뒤 `docs/store/compose.js`로 다시 만든다
- [ ] Xcode의 Still › General › Identity에서 Version을 `1.0.0`으로 바꾼다. 지금은 `0.1.0`이고 설정 화면에도 이 값이 보인다
- [ ] 새 빌드를 올릴 때마다 Build 번호를 1씩 올린다

이름에는 `Live Photo`를 넣지 않는다. Apple 상표라 이름에 쓰면 거절 사유가 될 수 있다. 설명에서 기능을 가리킬 때는 쓸 수 있다.

## 앱 정보

- 카테고리: 사진 및 비디오
- 가격: 무료, 앱 내 구입 없음
- 저작권: `2026 Moment Lab`
- 앱 개인정보: **데이터를 수집하지 않음**
- 기기: iPhone

## 한국어

**이름**: `Still: 멈춘 한 장`

**부제**: `움직이다가, 딱 멈춘 순간`

**키워드**: `라이브포토,영상편집,이어붙이기,흑백사진,릴스,세로영상,사진영상,필름,브이로그,일상기록`

**설명**

```
움직이던 순간이 딱 멈추고, 그 자리에 흑백 사진 한 장이 놓여요.

Still은 iPhone으로 찍은 Live Photo를 이어 붙여 짧은 세로 영상으로 만드는 앱이에요.

· 앨범에서 Live Photo를 순서대로 고르세요. 한 번에 10장까지 이을 수 있어요
· 멈출 순간을 고르고, 사진이 될 부분을 손가락으로 맞추세요
· 흑백 톤 3가지와 테두리 4가지
· 저장하기 전에 전체를 미리 볼 수 있어요
· 1080×1920 영상으로 사진 앱에 저장해요. 소리는 들어가지 않아요
· 하던 편집은 각각 저장돼서 언제든 다시 열 수 있어요

사진은 iPhone 안에서만 처리해요. 회원가입, 광고, 추적이 없어요.
```

## English

**Name**: `Still: Frozen Moments`

**Subtitle**: `It moves, then it stops`

**Keywords**: `live,photo,video,editor,join,black,white,reels,vertical,film,vlog,freeze,frame,memories`

**Description**

```
A moving moment stops, and a black-and-white photo settles right where it was.

Still joins the Live Photos you took on your iPhone into a short vertical video.

· Choose up to 10 Live Photos from your albums, in the order you want
· Pick the moment to stop and frame the photo with your fingers
· Three black-and-white tones and four borders
· Preview the whole video before you save
· Saves a 1080×1920 video to Photos, without sound
· Every project is kept, so you can open it again anytime

Everything happens on your iPhone. No sign-up, no ads, no tracking.
```

## 심사 메모

```
No account is needed. To test: tap "Choose Live Photos", allow photo access, pick one or more Live Photos (taken with Live turned on in Camera), adjust the focus frame, then tap Save. All processing is on device. The sample cartoon on the home screen was drawn for this app and uses no third-party material.
```
