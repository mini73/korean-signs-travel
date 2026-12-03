# D02 — iPhone 앱 기반 검증

2026-11-01 (Asia/Seoul). D01 다음 작업이며 D04 이후 기능 구현은 포함하지 않는다.

## 범위

- iOS 17 이상, iPhone 전용 SwiftUI 앱 1개와 독립 TravelCore 패키지.
- 앱 ID `dev.koreansigns.travel.foundation`: 기존 앱과 분리. 사용자 저장소·HTML을 읽거나 변경하는 코드 없음.
- 현재 화면은 앱 이름만 표시한다. 학습·여행·일기 등 제품 기능과 리소스는 후속 작업이다.
- 실제 iPhone 설치·실행을 완료 조건으로 적용한다. 개인 개발 팀 자동 서명은 개발 설치용이며 배포 승인이 아니다.
- 직전 문서 4개는 `history/d01-complete/`에 보존했다.

## TDD와 실행 근거

| 검사 | 결과 | 근거/범위 |
|---|---|---|
| UI red | 실패 확인 | Color.clear 앱에 동일 LaunchTests 실행. 1개 시험, 제목 없음에 따른 2개 assertion 실패 |
| UI green | 통과 | 제목과 접근성 ID만 추가. 동일 1개 시험: 실제 foreground·제목·종료 후 재실행 확인 |
| Core 독립 빌드 | 통과 | Swift package에 앱 프레임워크 의존성 없음. 이 단계는 빈 모듈 |
| 격리 simulator | 통과 | 새 D02 전용 iPhone 17 Pro, iOS 26.4. 기존 simulator 초기화/재사용 없음 |
| 실기기 빌드·설치·실행 | 통과 | iPhone 17 / iOS 27.2. 서명 빌드 성공, 설치 성공, 신뢰 승인 후 devicectl launch 성공, 사용자가 실제 앱 이름 표시 확인 |
| 실기기 자동 UI 시험 | 환경 오류 / 미검증 | 실행기 초기화 중 Timed out while enabling automation mode. 시험 본문 미실행; 앱 assertion 실패로 분류하지 않음 |
| D01 도구 회귀 | 통과 | 6/6, 요구 ID 90·AC 49 연결 및 원본 해시 검사 |

로컬 실행 증거는 `/private/tmp/kst-d01-d03/`의 `D02-red.xcresult`, `D02-green.xcresult`, `d02-red.log`, `d02-green.log`, `d02-device-build.log`에 있다. 원시 장치·서명 로그에는 개인 식별 정보가 포함될 수 있어 저장소에 넣지 않는다. 임시 경로는 영구 보존을 보장하지 않는다.

## 재실행

프로젝트: `ios/KoreanSignsTravel.xcodeproj`, scheme: `TravelApp`.

```sh
swift build --package-path ios/Packages/TravelCore --scratch-path /private/tmp/kst-core-build
xcodebuild -project ios/KoreanSignsTravel.xcodeproj -scheme TravelApp \
  -destination 'platform=iOS Simulator,id=<전용 시험 기기>' \
  -derivedDataPath /private/tmp/kst-simulator-build test CODE_SIGNING_ALLOWED=NO
```

실기기에서는 본인의 개발 팀으로 자동 서명을 사용한다. 인증서·키·프로파일을 소스에 넣지 않는다. `CODE_SIGNING_ALLOWED=NO` 빌드로 실기기 설치 성공을 주장하지 않는다.

## 남은 검증

- iOS 17 런타임·다른 실제 모델·앱 제품 기능·VoiceOver·오프라인 기록 저장은 미검증.
- D02 설치·실행 조건은 충족. 실기기 UI 자동화 환경은 별도 미해결이며 시뮬레이터 결과와 혼합하지 않는다.

## 설치 과정과 한계

첫 launch는 보안상 거부되었다. Mac에서 codesign 검증 성공 후 사용자가 iPhone의 개발자 앱 신뢰를 승인했으며, 이후 launch는 성공했다. 제한된 실행 환경의 최초 codesign 검증은 CSSMERR_TP_NOT_TRUSTED였지만 시스템 인증서 접근을 허용한 동일 검증은 통과했다. 제품 코드 수정으로 해결한 결함이 아니다.

실기기 전체 화면 캡처는 개인 화면·알림 포함 가능성 때문에 자동 승인 검토에서 거절되어 수행하지 않았다. 실제 화면은 사용자의 확인을 근거로 기록한다. 앱 데이터 읽기·삭제·이전은 수행하지 않았다. 개발 인증서·개인 키·프로파일 원문은 커밋하지 않는다.

## 후속 검증

D03 최종 빌드에서 동일한 실기기 자동 UI 시험을 재실행해 1/1 통과했다. 최초 시간 초과는 이력으로 유지하며, 현재 결과는 `D03-COMPOSITION-AND-TESTS.md`를 따른다.
