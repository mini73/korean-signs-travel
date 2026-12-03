# L0 / L1 — Learn 구형 기록 읽기 보호

2026-11-09 (Asia/Seoul). 승인 범위 L0·L1만 구현. L2 이후·Git 커밋·앱 설치·실제 사용자 데이터 변환 없음.

## 완료 범위

- L0: SRS·브리프·설계·계획의 현재 기준을 v0.1.23으로 연결하고 UI 정책 v0.1.22에는 후속 보완 링크를 추가했다. [전환 계약](LEARN-TRANSITION-v0.1.23.md)에 확정 네 정책 및 구현 대기 경계를 명시했다. 기존 요구사항/AC ID는 그대로다.
- 변경 전 미커밋 문서 원문 7개는 `history/v0.1.22-before-l0-l1/`에 보존했다. 기존 변경을 HEAD로 되돌리지 않았다.
- L1: LearningCheckpoint·평가·진도·회차 평가·Undo·이전 회차의 알 수 없는 필드를 거부한다. 기존 알려진 형식은 동일한 규칙으로 읽으며 인코딩 형식은 바꾸지 않는다.
- LearningDocument.decode가 최외곽 버전·중복 studiedSignIDs 등 기본 검증도 수행한다. 기존 이벤트 재생·큐·진도·Undo 일치 검증은 유지한다.
- LearningEngine.restore가 실패하면 이전 snapshot은 보존하되 쓰기를 막는다. 이미 읽었던 기록이 사라진 경우 빈 기록으로 취급하지 않는다. 유효한 재읽기 이후에만 평가/Undo 등 변경을 허용한다.
- 리뷰에서 추가 발견한 LearningHistoryQuery의 미검증 캐시 ID 반환을 보호했다. Quiz는 원본 평가와 일치하는 학습 ID만 읽으며 기록을 쓰지 않는다. 신규 주기나 출제 정책은 아직 구현하지 않았다.

## 변경 파일과 이유

| 파일 | 변경 |
|---|---|
| `ios/Packages/TravelCore/Sources/TravelCore/Application/LearningEngine.swift` | 체크포인트 기본 검증, 실패 후 쓰기 차단, 구형 이벤트·Undo의 필드 검사 |
| `ios/Packages/TravelCore/Sources/TravelCore/Application/ReviewRules.swift` | 기존 규칙 그대로; 진도·평가·Undo 속 이전 회차의 읽기 필드 검사만 추가 |
| `ios/Packages/TravelCore/Sources/TravelCore/Storage/FeatureStores.swift` | 최외곽 필드 검사와 읽기 전용 학습 ID 검증 |
| `Tests/Fixtures/legacy-learning-v1.json` | 현행 구형 v1 형식을 고정한 합성 자료. 실제 기기 덤프 아님. 시계 역행·취소 이벤트·다시 학습 재등장·공개 상태·Undo 포함 |
| `Tests/TravelCoreTests/LegacyLearningReadTests.swift` | 정상 읽기/직렬화 불변, 미지원/손상, 읽기 실패/소실·복구, 학습 ID 캐시 불일치 |
| `Tests/TravelInfrastructureTests/LegacyLearningBackupTests.swift` | 임시 Core Data 저장소·비공개 패키지/격리 검증·재개방·Undo·원문/리비전 보존 |
| `Tests/TravelInfrastructureTests/FeatureStoreTests.swift` | 읽기 전용 조회 시험에 비정상 임시 JSON 대신 고정 구형 fixture 사용. 저장 영역 분리·조회 무변경 검증은 유지 |

새 포트·프레임워크·DB·의존성은 없다. 기존 unknown-field 검사 함수를 재사용했다. LearningView 호출부·백업 payload 검증·학습 조회 포트의 영향을 확인했다. UI 파일·Package.swift는 수정하지 않았다.

## TDD 및 회귀 근거

모든 로그는 `../verification/l0-l1-2026-11-09/`에 있다. 아래 수는 Swift Testing의 시험 함수 수이며 매개변수별 경우의 수와 합산하지 않는다.

| 단계 | 실제 결과 | 근거 |
|---|---|---|
| 최초 실행 준비 | 캐시 경로 쓰기 제한, 다음 시도에서 중첩 실행 제한으로 테스트 시작 실패. 제품 실패/통과로 계산하지 않음 | red-swift.log, red-swift-retry.log |
| 수정 전 TDD | 4개 함수 중 정상 구형 읽기 1개 통과, 보호 시험 3개 실패(17개 assertion issue) | red-tests.log |
| 최소 수정 후 | 위 4개 함수 통과 | green-focused.log |
| 리뷰 후 추가 TDD | 학습 ID 캐시 불일치 조회 시험 실패를 먼저 확인 | red-review-query.log |
| 리뷰 수정 후 | Core 신규 5개 함수 통과 | green-review.log |
| 첫 전체 회귀 | Core 126 통과, Infrastructure 77 중 76 통과/1 실패. OS 백업 제외 속성 검사 실패 | full-regression.log |
| 수정 전 코드 비교 | 임시 복사본에 수정 전 Core 세 파일을 적용해 같은 백업 속성 시험 실패 재현 | baseline-backup-exclusion.log |
| 실행 환경 분리 | 권한 제한 밖에서 같은 백업 속성 시험 1개 통과. 제품 코드·기대값 수정 없음 | backup-exclusion-system-check.log |
| 다음 전체 회귀 | Core 127 통과, Infrastructure 77 중 76 통과/1 실패. 강화된 조회 검증이 기존 비정상 fixture 거부 | final-full-regression.log |
| 최종 전체 회귀 | **Core 127/127 + Infrastructure 77/77 = 204/204 통과** | final-full-regression-2.log |
| Python 도구 시험 | 최초 import 경로 오류 2건 후 PYTHONPATH=scripts로 10/10 통과. 도구 코드 변경 없음 | python-initial.log, python-final.log |
| 요구 추적/경계 | 92개 요구·51개 AC 연결 및 기존 기준 파일 해시 유지, Core 42개 파일 Foundation 전용 import 검사 통과 | contract-initial.log, boundary-initial.log |

새 시험은 6개 함수(매개변수 확장 시 22개 경우)다. 구형 저장소 원문·revision과 백업의 학습 payload 불변, 재개방한 구형 Undo, 저장 실패/응답 소실 재시도·중복 평가·기존 학습/퀴즈/여행/일기/백업 회귀를 확인했다. 소프트웨어 읽기 실패를 빈 데이터로 바꾸지 않는 것이 완료 기준이다.

환경: Apple Swift 6.4.2, macOS 27.2, 호스트 Asia/Seoul. fixture의 평가는 Unix 시각 1700000000→1699999000의 역행과 증가 순번을 포함한다. 새 엔진 시험 시각은 1700000200으로 주입했다. 기존 시험들의 고정 시각은 변경하지 않았다. 백업 manifest 생성 시각은 실행 시각이며 시간대 안전성/최대 성능 시험 근거로 쓰지 않는다. 실제 저장소·사진 대신 테스트가 만든 임시 경로만 사용하고 각 시험이 정리한다. 빌드 산출물도 /private/tmp 아래다.

## 리뷰 및 미완료

- 구형 간격 반복 계산·같은 회차 재등장·완료/언어변경 시 Undo 범위는 변경하지 않았다. 현재 네이티브 앱이 기본 분류를 제공한다고 보고하지 않는다.
- 새 주기·정책 버전/데이터 변환·새 큐·X 저장 중 UI·복원 후 새 정책 상태는 L2 이후 별도 승인 필요다. 기존 resetLearning은 이력을 지우므로 새 주기 시작에 재사용하면 안 된다.
- 알려지지 않은 필드를 가진 자료는 버리지 않고 오류로 거부한다. 향후 새 형식은 명시적인 읽기/전환 계약과 시험이 필요하다.
- 실제 사용자 기록/모든 과거 앱 버전 덤프·실제 백업 파일, iPhone 설치/실행·VoiceOver·새 HTML 연결·성능 최대 규모는 미검증이다. 이번 검증은 합성 v1 자료와 기존 자동 시험 범위다.
- OS 백업 제외 속성의 제한된 실행 실패와 시험용 JSON 오류는 삭제하지 않았다. 최종 권한 조건의 전체 통과와 구분한다. 기존 E/F 등 실기기 실패·대기 기록은 그대로다.

보존 검사 결과는 `preservation-check.json`을 참조한다. Git HEAD·인덱스와 이전 문서 사본, 이번 범위 밖 기존 파일을 대조했다. Git 커밋·브랜치 전환은 하지 않았다.
