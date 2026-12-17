# RunView 프로젝트 개요

화면 구성, 시간대 규칙, 구조, 날씨 API, 테스트, 설치 방법을 정리한 문서예요. 처음 쓰는 방법은 [README](../README.md)를 보세요.

| No <img width="10%"> | 22212058 <img width="10%"> |
| --- | --- |
| Name | 장민기 |
| E-mail | mingijang@yu.ac.kr |

---

# Revision history

| Revision date <img width="10%"> | Version # <img width="10%"> | Description <img width="10%"> | Author <img width="10%"> |
| --- | --- | --- | --- |
| 2026년 12월 17일 목요일 <img height="50"> | v1.0 | 소스코드 공개 · 문서 정리 | 장민기 |

---


## 1. 프로젝트 개요

RunView는 아이폰 스탠바이(충전 중 가로 화면)에 띄우는 러닝 위젯입니다. 앱이 HealthKit의 러닝 기록을 App Group에 저장하고, 위젯은 그 값과 Open-Meteo 날씨를 받아 보여줍니다.

| 항목 | 내용 |
|------|------|
| 앱 버전 | 1.0 (build 1) |
| 플랫폼 | iOS 17.0+ (iPhone) |
| 언어 | Swift 5 |
| UI | SwiftUI + WidgetKit |
| 데이터 | HealthKit (읽기 전용), App Group UserDefaults |
| 날씨 | Open-Meteo (API 키 없음) |
| 프로젝트 생성 | XcodeGen (`project.yml`, `Config.xcconfig`) |
| 테스트 | XCTest (`Tests/RunLogicTests.swift`) |

> [!NOTE]
> 이 코드는 Linux 환경에서 작성해서 Xcode 빌드로 검증하지 못했어요. 첫 빌드에서 컴파일 오류가 날 수 있어요.

---

## 2. 화면 구성

스탠바이는 작은 위젯 두 개를 좌우로 보여줘요. 그래서 위젯을 둘로 나눴어요.

| 위젯 | 위치 | 내용 |
|---|---|---|
| 러닝 거리 (small) | 왼쪽 | **러닝 전**: 이번 달 누적 km(큰 숫자), 이번 주 km, 횟수 · **러닝 후**(오늘 기록 있음): 오늘 거리, 시간, 페이스, 평균 심박 |
| 러닝 날씨 (small) | 오른쪽 | 아침 기온(큰 숫자), 체감온도, 바람(m/s), 비 확률 + 다른 날 아침 한 줄 |
| 러닝 대시보드 (medium) | 홈 화면용 | 위 둘을 한 장에 |

시간대 규칙

| 시간 | 거리 위젯 | 날씨 위젯 | 색 |
|---|---|---|---|
| 06:00~09:59, 아직 안 뜀 | 누적 | **오늘 아침** 우선 | 기본 |
| 오늘 뛴 뒤 | **오늘 기록** | 내일 아침 우선 | 기본 |
| 10:00 이후 | 누적 또는 오늘 기록 | **내일 아침** 우선 | 기본 |
| 어두운 방 (스탠바이 야간 모드) | 〃 | 〃 | 시스템이 **빨간 단색**으로 바꿈 |
| 자정 | 오늘 기록 → 누적으로 리셋 | | |

- 하루에 여러 번 뛰면 오늘 거리·시간을 더하고 심박은 평균, 제목은 "오늘 러닝 2회"처럼 보여요.
- 날짜는 **운동이 끝난 시각** 기준이에요. 밤 11시 50분에 시작해 자정을 넘겨 끝난 러닝은 다음 날 기록이에요. 같은 기록이 두 번 들어와도 한 번만 세요.
- 앱을 한 번도 안 열었으면 "건강 데이터를 연결해 주세요", 날씨가 없으면 "날씨 정보가 없어요" 안내가 떠요.
- 아침 기준 시각은 기본 7시 (앱에서 4~11시로 변경). 비 확률은 그 시각 -1시간~+2시간 중 최댓값.
- 주는 월요일 시작.
- 빨간 톤은 시간으로 바꾸지 않고 스탠바이 야간 모드에 맡겨요. 어두우면 시스템이 위젯을 vibrant 모드(빨간 단색)로 그리고, 코드는 그때 흰색 밝기 차이만 남겨 읽기 좋게 해요.
- 배경은 `containerBackground` 안에만 있어서 스탠바이에서 시스템이 지워요(검은 화면 위에 글자만).

### 스탠바이 양쪽에 둘 다 쓸 수 있나요?
네. Apple 문서 기준으로 스탠바이 위젯 화면은 작은(systemSmall) 위젯 두 개를 좌우로 보여주고, 왼쪽·오른쪽 스택을 따로 편집해요. '러닝 거리'와 '러닝 날씨' 모두 systemSmall이라 각각 한쪽에 넣으면 돼요. 대시보드(medium)는 스탠바이에는 안 나와요(홈 화면용).

---

## 3. 구조

```
App/       앱: HealthKit 읽기 → App Group 저장, 위치 받기, 설정 화면
Tests/     로직 단위 테스트 (XCTest)
preview/   브라우저용 미리보기 페이지 (더미 데이터)
Widget/    위젯: App Group 값만 읽어서 표시, 날씨는 직접 받아 캐시
Shared/    공용: 모델, 저장소, 날씨 API, 위젯 화면(SwiftUI)
project.yml / Config.xcconfig   XcodeGen 설정
```

- 위젯은 잠금 상태에서 HealthKit을 못 읽어요. 그래서 **앱**이 러닝 기록(이번 달·주 계산에 필요한 기간)을 App Group에 저장하고, 위젯은 저장값만 써요.
- 앱이 거리를 갱신하는 때: ① 앱을 열 때마다 ② 새 운동이 저장됐을 때(HealthKit 백그라운드 전달, 아래 선택 단계) ③ iOS 백그라운드 새로고침(보장 안 됨).
- 날씨는 위젯이 1시간마다 직접 받아요. 위치는 앱이 한 번 받아 저장(없으면 대구 중심 좌표).

---

## 4. 날씨 API: Open-Meteo

**이유: API 키 없이 바로 쓸 수 있고, 체감온도·풍속·강수확률을 위경도로 바로 줘요.**

| | Open-Meteo | 기상청 단기예보 (공공데이터포털) |
|---|---|---|
| 키 | 필요 없음 (비상업) | 서비스키 발급 필요 |
| 위치 | 위도·경도 | 5km 격자 nx, ny로 변환 필요 |
| 체감온도 | `apparent_temperature` 제공 | 문서에 항목 없음 (직접 계산) |
| 제한 | 하루 1만 회 미만, 출처 표기(CC BY 4.0) | 계정별 트래픽 |

사용하는 요청 (문서에서 확인한 필드):
```
https://api.open-meteo.com/v1/forecast?latitude=35.87&longitude=128.60
  &hourly=temperature_2m,apparent_temperature,wind_speed_10m,precipitation_probability,weather_code
  &wind_speed_unit=ms&timezone=auto&forecast_days=3
```
응답의 `hourly.time`(현지시각 문자열)과 각 변수 배열을 같은 인덱스로 읽어요.
나중에 유료 계정이 생기면 `Shared/WeatherClient.swift`만 WeatherKit으로 바꾸면 돼요.

---

## 5. 테스트

`Tests/RunLogicTests.swift`에 러닝 전/후 전환, 자정, 하루 여러 번, 중복 기록, 기록 0, 날씨 고르기, Open-Meteo 응답 해석 테스트가 있어요.
Xcode 맨 위 실행 대상을 **iPhone 시뮬레이터**(예: iPhone 15)로 바꾸고 **⌘U**. 왼쪽 ◇ 탭(테스트)에서 초록 체크가 뜨면 통과예요.

저장소에 푸시하면 GitHub Actions가 macOS에서 `xcodegen generate` 후 iPhone 시뮬레이터로 같은 테스트를 돌려요 (`.github/workflows/test.yml`).

---

## 6. XcodeGen 없이 프로젝트 만들기

1. Xcode > New Project > iOS App (SwiftUI), 이름 `RunStandby`, iOS 17.
2. File > New > Target > **Widget Extension**, 이름 `RunStandbyWidget` (Configuration Intent 체크 해제).
3. 템플릿 파일을 지우고 `App/*.swift`는 앱 타깃, `Widget/*.swift`는 위젯 타깃, `Shared/*.swift`는 **두 타깃 모두**에 체크해서 추가.
4. 두 타깃에 Capability **App Groups** 추가(같은 그룹), 앱 타깃에 **HealthKit**, **Background Modes > Background fetch** 추가.
5. 두 타깃 Info에 `AppGroupID` (String) = 그룹 이름 추가. 앱 Info에 건강·위치 권한 문구와 `BGTaskSchedulerPermittedIdentifiers` = `(앱 번들ID).refresh` 추가.

---

## 7. 설치하기

처음이면 30분~1시간쯤 잡으세요. Xcode 설치 시간이 대부분이에요.

### 무료 계정에서 되는 것 / 안 되는 것
Apple 공식 표(Supported capabilities, iOS)의 무료 "Apple Developer" 열 기준:
- ✅ **App Groups**, ✅ **HealthKit**, ✅ Background Modes → 이 프로젝트에 필요한 건 다 돼요.
- ❌ **WeatherKit** → 유료(연 $99)만. 그래서 Open-Meteo를 써요.
- 설치한 앱은 **7일 후 열리지 않아요** → 아이폰을 연결하고 Xcode에서 다시 ⌘R 하면 7일 연장돼요. 기록은 건강 앱에 있으니 사라지지 않아요.
- 무료 팀은 7일에 App ID 10개까지만 만들 수 있어요. 번들 ID 앞부분을 자꾸 바꾸지 마세요.
- HealthKit **Background Delivery**(새 운동이 저장되면 앱 깨우기)는 무료 계정에서 되는지 확인하지 못했어요. 안 돼도 앱을 열 때마다 동기화돼요.

### 0. 준비물
- Mac (macOS 최신에 가깝게), 아이폰 (iOS 17 이상), 데이터 되는 USB 케이블
- Apple ID (아이폰에 쓰는 것 그대로)

### 1. Xcode 설치
1. Mac **App Store**에서 "Xcode" 검색 → 받기 (용량이 커서 오래 걸려요).
2. Xcode를 한 번 실행 → 추가 구성요소 설치 창이 뜨면 **iOS**에 체크하고 설치.

### 2. XcodeGen 설치 (프로젝트 파일을 자동으로 만드는 도구)
1. **터미널** 앱을 열어요 (Spotlight에서 "터미널").
2. `brew --version`을 입력해 버전이 나오면 3번으로. "command not found"가 나오면 [brew.sh](https://brew.sh) 첫 화면의 설치 명령을 복사해 터미널에 붙여 넣고, 끝날 때 안내하는 줄(PATH 설정)까지 그대로 실행해요.
3. `brew install xcodegen`

### 3. 프로젝트 준비
1. 이 저장소를 Mac에 내려받아요 (`git clone https://github.com/MIINGIJANG/RunView.git`).
2. `Config.xcconfig`를 텍스트 편집기로 열어 `BUNDLE_ID_PREFIX`를 **본인만의 값**으로 바꿔요. 예: `com.mingijang.dev` (영문 소문자·숫자·점만). 다른 사람과 겹치면 서명이 안 돼요.
3. 터미널에서 이 폴더로 이동해 프로젝트를 만들고 열어요.
   ```
   cd (폴더를 터미널 창에 끌어다 놓으면 경로가 입력돼요)
   xcodegen generate
   open RunStandby.xcodeproj
   ```

### 4. Xcode에 Apple ID 등록
Xcode 메뉴 **Xcode > Settings… > Accounts** → 왼쪽 아래 `+` → Apple ID → 로그인. 목록에 "(이름) (Personal Team)"이 보이면 성공이에요.

### 5. 서명 설정 (가장 많이 막히는 곳)
1. 왼쪽 파일 목록 맨 위 파란 아이콘 **RunStandby** 클릭 → 가운데 TARGETS에서 **RunStandby** 선택 → 위쪽 탭 **Signing & Capabilities**.
2. **Automatically manage signing** 체크, **Team** = (이름) (Personal Team).
3. TARGETS에서 **RunStandbyWidget**을 골라 2번을 똑같이.
4. 두 타깃 모두 **App Groups**에 `group.(내 접두사).runstandby`가 체크돼 있는지 확인. 빨간 글씨면 옆의 ↻ 버튼을 눌러요.
5. RunStandby 타깃에 **HealthKit**이 있는지 확인. (선택) Background Delivery를 체크해 보고, 오류가 나면 다시 해제해요.

### 6. 아이폰 연결
1. 케이블로 연결 → 아이폰에 "이 컴퓨터를 신뢰하겠습니까?"가 뜨면 **신뢰** + 암호 입력.
2. 아이폰 **설정 > 개인정보 보호 및 보안 > 개발자 모드** 켜기 → 재시동 → 켜진 뒤 다시 한 번 켤지 묻으면 켜기. (항목이 안 보이면 Xcode에 아이폰을 연결한 채로 잠시 기다렸다가 다시 보세요.)
3. Xcode 창 맨 위 가운데의 실행 대상(기기 이름)을 눌러 **내 아이폰**을 골라요. 처음엔 "준비 중"이 몇 분 걸릴 수 있어요.

### 7. 설치하고 실행 (⌘R)
1. **⌘R** (또는 왼쪽 위 ▶). 빌드가 끝나면 아이폰에 앱이 설치돼요.
2. "신뢰하지 않는 개발자"가 뜨면: 아이폰 **설정 > 일반 > VPN 및 기기 관리** → 내 Apple ID → **신뢰** → 다시 ⌘R.
3. 앱이 열리면 **건강 권한**(운동·걷기+달리기 거리·심박·활동 에너지 읽기)을 **모두 켜기**, **위치 권한**은 "앱을 사용하는 동안 허용".
4. 상태 칸에 이번 달 거리가 나오면 성공. 기록이 없으면 0으로 나와요. 앱 안의 **더미 데이터로 보기**를 켜면 러닝 전/후/밤 화면을 미리 볼 수 있어요.

### 8. 스탠바이에 올리기
1. 아이폰 **설정 > 스탠바이**에서 스탠바이 켜기 (어두울 때 빨갛게 보려면 야간 모드도 켜기).
2. 충전기에 꽂고, 화면을 잠근 뒤 **가로로 눕혀** 세워요. 스탠바이가 뜨면 위젯 화면이 나올 때까지 옆으로 넘겨요.
3. **왼쪽** 위젯을 길게 누르기 → (Face ID로 잠금 해제) → 왼쪽 위 `+` → "러닝 스탠바이" 앱 → **러닝 거리** 추가 → 완료.
4. **오른쪽**도 똑같이 해서 **러닝 날씨** 추가.
5. 위젯 목록에 앱이 안 보이면: 앱을 한 번 열었다 닫고, 그래도 없으면 아이폰을 재시동해요.

### 9. 7일마다 할 일
앱이 "더 이상 사용할 수 없음"이 되면 아이폰을 Mac에 연결하고 Xcode에서 **⌘R** 한 번. 위젯은 그대로 남아 있어요.

### 자주 나는 오류
| 메시지 / 증상 | 해결 |
|---|---|
| Failed to register bundle identifier / 이미 사용 중 | `Config.xcconfig`의 `BUNDLE_ID_PREFIX`를 더 고유하게 바꾸고 `xcodegen generate` 다시 |
| Maximum App ID limit reached | 무료 팀 한도(7일 10개). 접두사를 바꾸지 말고 7일 기다리기 |
| Provisioning profile … doesn't include … application-groups / healthkit | Signing & Capabilities에서 Team을 다시 고르거나 ↻. Background Delivery를 켰다면 해제 |
| Developer Mode disabled | 6-2번 개발자 모드 켜기 |
| Untrusted Developer | 7-2번 신뢰 |
| 위젯에 "앱을 한 번 열어 건강 데이터를 연결해 주세요" | 앱을 열어 건강 권한 확인 (설정 > 건강 > 데이터 접근 및 기기 > 러닝 스탠바이) |
| 위젯에 "날씨 정보가 없어요" | 인터넷 연결 후 앱 열기. 위치를 거부했으면 대구 좌표로 보여줘요 |
| 위젯 숫자가 예전 값 | 위젯은 앱이 저장한 값만 보여줘요. 앱을 한 번 열면 갱신돼요 (24시간 넘게 지나면 위젯에 안내가 떠요) |
| 빌드 오류 (빨간 줄) | 이 코드는 Xcode로 빌드해 보지 못했어요. 오류 메시지를 그대로 알려 주세요 |

---

## 8. 유료 계정으로 넘어갈 때

- 연 $99 Apple Developer Program 가입 → 7일 만료 없음, TestFlight/App Store 가능.
- WeatherKit 사용 시 `WeatherClient`를 교체하고 앱에 Apple 날씨 출처 표기를 넣어야 해요.

---

## 9. 출처 표기

날씨 데이터: [Open-Meteo.com](https://open-meteo.com/) (CC BY 4.0) — 앱 하단에 링크가 있어요.
