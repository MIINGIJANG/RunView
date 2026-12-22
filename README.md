# RunView

[![Docs](https://img.shields.io/badge/Docs-GitHub_Pages-1d1d1f?style=flat-square&logo=github&logoColor=white)](https://miingijang.github.io/RunView/)
[![Tests](https://img.shields.io/github/actions/workflow/status/MIINGIJANG/RunView/test.yml?style=flat-square&label=tests)](https://github.com/MIINGIJANG/RunView/actions/workflows/test.yml)

RunView는 건강 앱에 쌓인 러닝 기록을 아이폰 스탠바이와 홈 화면, 아이패드, 맥 위젯으로 보여주는 앱이에요. 러닝을 측정하지 않고, 나이키 런 클럽·스트라바·애플 운동 앱 등이 건강 앱에 남긴 기록을 읽기만 해요. **누적 러닝** 위젯은 이번 달 누적 거리와 달린 날 달력을, **지난 러닝** 위젯은 가장 최근 러닝의 거리·페이스·시간과 GPS 경로를 별자리처럼 보여줘요. 경로가 없는 실내 러닝은 선을 잇지 않은 별 다섯 개로 보여요. 어두운 방에서는 스탠바이 야간 모드가 위젯을 빨간 단색으로 바꿔요.

**자세한 내용은 [프로젝트 개요 문서](docs/overview.md)를 참고하세요.**

<img src="docs/assets/demo-iphone.webp" width="560">

## 최신 개발 기록 (2026-12-23)

이번 달 달력을 요일에 맞춰 일요일부터 보여주고, 큰 위젯과 특대형 위젯의 크기와 여백을 다듬었어요. 분기 테스트 29개도 추가했어요. 그 전 v1.1에서는 날씨와 위치 기능을 빼고 위젯을 누적 러닝, 지난 러닝, RunView로 개편하고, GPS 경로를 별자리로 보여주기 시작했어요.

## 위젯

| 위젯 | 크기 | 내용 |
|---|---|---|
| 누적 러닝 | 작은 · 큰 | 이번 달 누적 km와 달린 날 달력 |
| 지난 러닝 | 작은 · 큰 | 가장 최근 러닝의 거리·페이스·시간과 별자리 경로 (경로가 없으면 별 다섯 개) |
| RunView | 중간 · 특대형 | 누적과 지난 러닝을 한 위젯에 (중간은 좌우, 특대형은 위아래) |

잠금 화면 위젯과 위치 위젯은 다음 업데이트에서 추가할 예정이에요.

## 시작하기

> [!NOTE]
> iOS 17 이상 아이폰과 Xcode가 있는 Mac이 필요해요. 무료 Apple ID로도 설치할 수 있지만 7일마다 Xcode에서 다시 설치해야 해요. 빌드와 테스트는 GitHub Actions의 아이폰 시뮬레이터에서 확인해요.

1. XcodeGen을 설치하세요:

```bash
brew install xcodegen
```

2. `Config.xcconfig`의 `BUNDLE_ID_PREFIX`를 본인만의 값(예: `com.mingijang.dev`)으로 바꾸고 프로젝트를 만드세요:

```bash
xcodegen generate
open RunStandby.xcodeproj
```

3. 두 타깃(RunStandby, RunStandbyWidget)의 **Signing & Capabilities**에서 Team을 고르고, 아이폰을 연결해 ⌘R로 설치하세요. 앱을 열어 건강 권한을 허용한 뒤 스탠바이 화면 왼쪽에 **누적 러닝**, 오른쪽에 **지난 러닝** 위젯을 추가하면 돼요.

서명, 개발자 모드, 7일 재설치 같은 자세한 순서는 [프로젝트 개요의 설치 안내](docs/overview.md)를 참고하세요. 브라우저에서 예시 데이터로 위젯을 미리 보려면 `preview/index.html`을 여세요.

## 문서

지원 기기, 위젯과 화면 구성, 경로 그리기, 구조, 테스트, 설치 방법은 [프로젝트 개요](docs/overview.md)에 정리돼 있어요.

## 버그 제보

문제를 발견하면 [GitHub 이슈](https://github.com/MIINGIJANG/RunView/issues)로 알려주세요. 어떤 위젯에서 무엇이 보였는지와 아이폰 모델, iOS 버전을 함께 적어주시면 빨리 고칠 수 있어요.

## 데이터 수집, 사용, 보관

RunView는 위젯에 필요한 최소한의 정보만 다뤄요.

### 데이터를 쓰는 방식

건강 앱의 운동 기록, 걷기+달리기 거리, 운동 경로를 읽기만 하고 쓰지 않아요. 이번 달 누적 거리와 가장 최근 러닝을 보여주는 데만 써요. 위치 권한은 쓰지 않아요.

### 개인정보 보호

러닝 기록과 경로는 앱과 위젯이 같이 쓰는 기기 안의 저장소(App Group)에만 저장돼요. 경로는 위경도 대신 출발점 기준 미터 좌표로, 최근 러닝 3개만 최대 120점으로 줄여 저장해요. 외부로 나가는 통신은 없어요.

## 소개

건강 앱의 러닝 기록을 애플 기기 위젯으로 보여주는 앱. Swift, SwiftUI, WidgetKit, HealthKit으로 만들었어요.

- 문서: [프로젝트 개요](docs/overview.md)
- 개발: 장민기 (min030415y11@icloud.com)
