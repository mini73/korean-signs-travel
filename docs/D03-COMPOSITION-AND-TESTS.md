# D03 — 구성 지점·주입 경계·테스트 대역

2026-11-01 (Asia/Seoul). D02 `3bc19c6` 다음의 승인된 기반 작업. D04 이후는 미착수.

## 구현 범위

- 앱 생성 시 `AppCompositionRoot` 한 곳에서 `CheckStorage`와 실제 시각/무작위 UUID 생성 함수를 구성한다. 전역 싱글턴·서비스 검색·외부 DI 의존성 없음.
- Core의 읽기 전용 `StorageReadinessChecking` 포트와 `CheckStorage` 유스케이스. `.notConfigured`를 `.ready`와 구분하고 실패를 그대로 전달한다. 저장 호출 전후의 취소는 성공으로 반환하지 않는다.
- 시각·무작위 ID는 작은 함수로 주입한다. 시험에서는 고정 시각·고정 UUID, actor Fake 저장소를 동일 유스케이스에 주입한다. 퀴즈 순열 난수나 복습 엔진은 아직 구현하지 않았다.
- 실제 저장 어댑터는 D06 전까지 연결하지 않는다. 앱의 어댑터는 `.notConfigured`만 반환하며 파일/DB/사용자 데이터를 열지 않는다. 이번 구성 객체는 앱에서 생성하지만 저장소 점검을 제품 화면 동작으로 호출·표시하지 않는다. 화면은 D02의 제목만 유지한다.
- `StorageCheck`의 시각·ID는 읽기 전용 점검 결과이며 여행·학습·영속 모델이 아니다. 저장소 단위 쓰기·원자성·초안·백업 등의 계약은 D06 이후 해당 기능에서 구현한다.

## TDD 및 결과

| 항목 | 최초 실패 | 최종 결과 |
|---|---|---|
| Core 계약 | 타입 미구현으로 컴파일 실패. 실행 실패 건수와 구분 | 성공·미연결·오류 전달/재시도·시각/ID 주입·구성 격리 검증 |
| 취소 계약 | 최소 구현에서 6개 중 2개 시험 실패(3 assertion): 취소 전 저장소 호출, 취소 중 성공 반환 | 같은 시험 유지, 호출 전후 Task.checkCancellation 추가 후 6/6 통과 |
| Core 경계 검사 도구 | 모듈 미구현 import 실패 | Foundation 허용, UI/DB/네트워크 모듈·조건부/속성/범위 import 거부, 주석 제외 4/4 |
| D01 도구 회귀 | 기존 시험 유지 | 6/6. 총 Python 시험 10/10 |
| 기준·추적 검사 | 기존 기준 유지 | 요구 ID 90·AC 49 연결, 원본 해시 일치. 제품 AC 실제 통과를 뜻하지 않음 |
| simulator 회귀 | D02와 동일 시험 | 전용 iPhone 17 Pro / iOS 26.4에서 실행·제목·종료 후 재실행 1/1 통과 |
| 실제 iPhone 회귀 | D02 최초 자동화 모드 초기화 시간 초과(시험 본문 미실행) | 신뢰 승인 이후 최종 빌드에서 동일 UI 시험 1/1 통과. iPhone 17 / iOS 27.2, 8.657초 |
| 최종 실기기 실행 | 서명·설치 완료 | 시험 후 devicectl launch 성공. 최소 앱을 실행해 둠 |

첫 실기기 시험의 직접 오류는 `Timed out while enabling automation mode`였다. 후속 실행에서는 앱 assertion 수정 없이 시험이 통과했다. 환경 준비 단계의 실패로 분류하지만, 신뢰 승인 시점이 유일한 원인이었는지는 입증하지 않았다. 재실행 통과로 최초 실패 이력을 삭제하지 않는다.

## 실행 방법과 근거

```sh
PYTHONPATH=scripts python3 -m unittest discover -s scripts/tests -v
python3 scripts/verify_contracts.py
python3 scripts/verify_core_boundary.py
swift test --package-path ios/Packages/TravelCore --scratch-path /private/tmp/kst-core-build
```

앱 시험은 D02 문서의 scheme/destination 방법을 따른다. 실기기는 자동 서명과 연결/승인이 필요하다. 테스트 조건: Xcode 27.2, Swift 6.4.2, SDK 27.2, 최소 deployment target 17.0. Core 시험 시각은 epoch 1700000000 및 +86400초, 무작위 UUID는 고정 대역이다. 제품 날짜 정책 시험은 D05이며 이번 범위에 포함하지 않는다.

로컬 근거: `/private/tmp/kst-d01-d03/` 아래 `d03-red.log`, `d03-cancellation-red.log`, `d03-green.log`, `d03-boundary-red.log`, `D03-simulator.xcresult`, `D03-device.xcresult`, `d03-device-test.log`, `d03-final-launch.json`. 임시 경로는 영구 보존을 보장하지 않는다. 개인 기기·계정 정보가 포함될 수 있는 원시 로그는 커밋하지 않는다.

Core import 검사는 작은 소스 검사이며 Swift 전체 문법·Foundation API 호출의 효과를 증명하는 분석기는 아니다. 독립 패키지 컴파일 및 리뷰와 함께 사용한다. 현재 Core는 Foundation의 Date/UUID 값과 Swift concurrency만 사용한다.

## 보존·미검증

- 최초 여행 프로젝트 588개 파일 중 변경은 승인된 SRS·설계서·계획서·CHANGELOG 4개뿐이며 누락 없음. HTML·관련 의존 파일 전체 해시 유지. 이전 문서 버전은 history에 보존.
- 레거시 추적 파일 31개 해시 및 Git 상태 일치. 상위 저장소의 기존 staging 항목도 유지.
- 사용자 데이터에 접근하는 앱/이전/초기화 코드는 없음. 사용자 저장소 내용을 열어 대조한 것은 아니다.
- 실제 iPhone 설치·실행·최소 UI 시험은 완료. iOS 17 런타임, 다른 기종, VoiceOver, 제품 기능·실제 오프라인 영속 저장·사진·알림·복원은 미검증.
- D04 이후는 사용자 승인 전 진행하지 않는다. 1MD는 공수 계획 단위이며 실제 8시간을 썼다고 기록하지 않는다.
