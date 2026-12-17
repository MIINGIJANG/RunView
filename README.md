# RunView

[![Docs](https://img.shields.io/badge/Docs-GitHub_Pages-1d1d1f?style=flat-square&logo=github&logoColor=white)](https://miingijang.github.io/RunView/)
[![Tests](https://img.shields.io/github/actions/workflow/status/MIINGIJANG/RunView/test.yml?style=flat-square&label=tests)](https://github.com/MIINGIJANG/RunView/actions/workflows/test.yml)

RunView는 아이폰 스탠바이(충전 중 가로 화면)에서 러닝 기록과 아침 날씨를 보여주는 iOS 위젯이에요. 왼쪽 **러닝 거리** 위젯은 뛰기 전엔 이번 달·이번 주 누적 거리를, 오늘 뛴 뒤엔 오늘 거리·시간·페이스·평균 심박을 보여주고, 오른쪽 **러닝 날씨** 위젯은 아침 기온, 체감온도, 바람, 비 확률을 보여줘요. 어두운 방에서는 스탠바이 야간 모드가 위젯을 빨간 단색으로 바꿔요.

**자세한 내용은 [프로젝트 개요 문서](docs/overview.md)를 참고하세요.**

<img src="docs/assets/demo-iphone.webp" width="560">

## 시작하기

> [!NOTE]
> iOS 17 이상 아이폰과 Xcode가 있는 Mac이 필요해요. 무료 Apple ID로도 설치할 수 있지만 7일마다 Xcode에서 다시 설치해야 해요. 이 코드는 아직 Xcode 빌드로 검증하지 못했어요.

1. XcodeGen을 설치하세요:

```bash
brew install xcodegen
```

2. `Config.xcconfig`의 `BUNDLE_ID_PREFIX`를 본인만의 값(예: `com.mingijang.dev`)으로 바꾸고 프로젝트를 만드세요:

```bash
xcodegen generate
open RunStandby.xcodeproj
```

3. 두 타깃(RunStandby, RunStandbyWidget)의 **Signing & Capabilities**에서 Team을 고르고, 아이폰을 연결해 ⌘R로 설치하세요. 앱을 열어 건강·위치 권한을 허용한 뒤 스탠바이 화면 양쪽에 **러닝 거리**와 **러닝 날씨** 위젯을 추가하면 돼요.

서명, 개발자 모드, 7일 재설치 같은 자세한 순서는 [설치하기](docs/overview.md#7-설치하기)를 참고하세요. 브라우저에서 더미 데이터로 위젯을 미리 보려면 `preview/index.html`을 여세요.

## 문서

화면 구성, 시간대 규칙, 구조, 날씨 API, 설치 방법은 [프로젝트 개요](docs/overview.md)에 정리돼 있어요.

## 버그 제보

문제를 발견하면 [GitHub 이슈](https://github.com/MIINGIJANG/RunView/issues)로 알려주세요. 어떤 위젯에서 무엇이 보였는지와 아이폰 모델, iOS 버전을 함께 적어주시면 빨리 고칠 수 있어요.

## 데이터 수집, 사용, 보관

RunView는 위젯에 필요한 최소한의 정보만 다뤄요.

### 데이터를 쓰는 방식

건강 앱의 운동 기록, 거리, 심박, 활동 에너지를 읽기만 하고 쓰지 않아요. 이번 달·이번 주 거리와 오늘 기록을 계산하는 데만 써요. 위치는 킬로미터 단위의 대략적인 값만 받아서 그곳의 아침 날씨를 가져오는 데 써요.

### 개인정보 보호

러닝 기록과 날씨는 앱과 위젯이 같이 쓰는 기기 안의 저장소(App Group)에만 저장돼요. 외부로 나가는 통신은 Open-Meteo에 위도·경도를 보내 날씨를 받아오는 것뿐이고, 위치를 허용하지 않으면 대구 중심 좌표를 써요.

## 소개

러닝 기록과 아침 날씨를 아이폰 스탠바이 화면에 보여주는 위젯. Swift, SwiftUI, WidgetKit, HealthKit으로 만들었어요.

- 문서: [프로젝트 개요](docs/overview.md)
- 개발: 장민기 (mingijang@yu.ac.kr)
