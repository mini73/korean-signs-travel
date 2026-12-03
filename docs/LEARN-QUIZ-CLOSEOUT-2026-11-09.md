# Learn·Quiz 마무리 검수 — 2026-11-09 KST

## 후속 구현 — 이 검수 이후 달라진 상태

이 문서 아래 표는 코드 수정 전 검수 결과로 보존한다. 이후 사용자 묶음 승인으로 사용 불가 수, Undo 썸네일, Q22 카드 진입, Q18 결과 진입 효과를 구현·검증했다. 발음은 자료 부족으로 미완료다. 실제 최신 상태와 새 시험은 [Learn·Trip 묶음 보고](../verification/learn-trip-bundle/REPORT.md)를 따른다. HTML 목록 내 필터/자동 팝업 등 시안 차이를 임의로 새 기능에 포함하지 않았다.

## 결론

기본 분류·이어하기·새 주기·Quiz ID 연결·내부 백업 및 주요 화면 흐름에는 기존 실행 근거가 있다. **기능 적용 및 제한적 시뮬레이터 검증 완료 / 디자인 잔여 있음 / 최종 사용자 시각 승인·실기기 인수 대기**로 구분한다. 전체 Learn·Quiz 요구를 모두 완료로 처리하지 않는다.
이번에는 현재 소스, HTML, 기존 시험 로그·보고·캡처를 읽고 문서만 갱신했다. 앱/브라우저를 새로 실행하거나 테스트하지 않았다. Trip 구현·Git 커밋·실제 데이터 접근 없음.

## 기준과 확인 범위

- 기능: [SRS](../PRD-SRS.md), [UI 정책](UI-UX-POLICY-v0.1.22.md), [Learn 전환 계약](LEARN-TRANSITION-v0.1.23.md), 이후 사용자 승인.
- 화면: Learn v3 및 [최신 통합 후보](../Claude%20outputs/v0.1.22-ink-layer-harmony-v2/). 후보 전체를 최종 승인본으로 간주하지 않는다.
- 후속 확정: 진행률은 0/N 완료 장수, 저장 후 증가·Undo 복원. Quiz는 밝은 빨강 × Wrong / 초록 ✓ Correct, 사진 아래 힌트·최종 판정, Try again→이전 설정→Start. 기존 Q8의 문제 아래 힌트는 후속 승인으로 대체한다.
- 코드: [LearningView](../ios/TravelApp/App/LearningView.swift), [QuizView](../ios/TravelApp/App/QuizView.swift), [LearningEngine](../ios/Packages/TravelCore/Sources/TravelCore/Application/LearningEngine.swift), [QuizCandidates](../ios/Packages/TravelCore/Sources/TravelCore/Application/QuizCandidates.swift), [QuizBuilder](../ios/Packages/TravelCore/Sources/TravelCore/Application/QuizBuilder.swift).
- Quiz의 source-hashes.json에 기록된 QuizView·번역·성공음·UI 시험 파일 4개의 현재 SHA-256이 모두 일치했다. 기존 시험 이후 변경이 없는 근거이며 새 시험 결과가 아니다.

## 기능·화면 대조

| 항목 | 현재 확인 | 상태 / 남은 차이 |
|---|---|---|
| Learn 기본 분류 | 고유 최대 10장, 다시 학습 다음 회차 우선, 알아요 자동 제외, 구형 진행 회차 보존 | 기존 Learn 최종·저장 회귀 근거 재사용 |
| 상태 수·진행률·Q21 | 현재 주기 상태 수, 저장된 완료 장수 0/N, 회차별 선택 횟수 분리 | 진행 숫자 오류 수정 후 final.log 2건 확인 |
| X·이어하기·새 주기·Undo | 저장 중 차단, 실패·재시도, 공개 상태/Undo 보존, 주기 경계만 새로 저장 | 기존 L4 및 Learn 최종 근거. 과거 이벤트/Quiz 범위 초기화 아님 |
| Learn 화면 | Known/Study again/New, 다음 장수·Start, 공개 뒤 평가 버튼, 회전·퇴장, 오류 영역, 목록·상세 | 주요 화면 적용. Undo는 사진 대신 이름, 상세 발음 미연결. Q22 대기 카드 상승·확대·안착 연출은 아직 충분히 구현되지 않음 |
| 사용 불가 콘텐츠 | 현재 사용 가능한 cards로 홈 집계. 로딩/사진/번역 관련 안내 경로 존재 | 승인 계약의 **사용 불가 개수 별도 표시가 없음**. LearningView.refreshCards/learnHome 대조. 기능 잔여로 유지; 임의로 승인 기준 완화 금지 |
| HTML의 부가 표현 | 공개 전 탭 단서, 모아보기 검색/필터, 전체 학습 완료 안내 | SwiftUI는 정적 탭 단서·홈에서 상태 필터 진입, 한국어/뜻 검색. 목록 안 필터 전환·Undo 썸네일·자동 완료 팝업은 HTML과 다름. 새 주기 버튼+확인창은 구현. 이 차이를 새 정책 승인으로 처리하지 않음 |
| Quiz 설정·판정 | 설정 시트, 2/4지, 최대 5문제, 4지 힌트 후 재도전, 2지 즉시 판정 | 채점 모델 유지. 부족하면 안내하며 범위 밖 보충/자동 2지 전환 없음 |
| Quiz 사진·피드백 | 2열·전체 비율, 집중 보기, 롱프레스 일시 확대/아이콘 지속 확대/X, 사진 아래 피드백, 수동 Continue | 주요 조작 근거 있음. 실제 햅틱·무음·VoiceOver 미검증 |
| Quiz 결과 | 세 건수, 상세 접기/펼치기, 하단 Done/Try again, 재시작 전 설정 확인 | HTML 가로 3열 요약과 달리 현재 세로 행. Q18 결과 카드 확대·페이드 연출은 미완료. 시각 수용 여부 별도 |
| 콘텐츠 연결 | 네이티브 Sign.id / Question.signID, 이름 변경에도 학습 범위 유지 | 기존 ID 시험 근거 있음. HTML 이름 기반 연결 문제를 네이티브에 옮기지 않음 |
| 백업·다른 기록 | 기존/새 학습 형식·평가·정책·주기·큐·공개·Undo·Quiz 대상과 다른 기록 보존 | 기존 임시 저장소 검증 재사용. 외부 백업 UI 완료 또는 실제 사용자 데이터 전환을 뜻하지 않음 |

## 기존 시험 근거 — 이번 새 실행 0건

| 근거 | 실제 기록 | 재사용 해석 |
|---|---|---|
| [Learn 최종](../verification/learn-final/REPORT.md), core-3.log | Core 141 + Infrastructure 77 = 218 통과 | 저장·구형 호환·주기·Quiz ID·백업. 전체 앱 UI 218건 아님 |
| [L4](../verification/l4-simulator/REPORT.md) | run-3 5/5 | 저장 중·실패·취소·재진입 근거. 이후 UI 관련 경로는 Learn design에서 추가 확인됨 |
| [Learn 화면](../verification/learn-design/REPORT.md) | green-3 9/9, 진행 표시 수정 후 final 2/2 | 2건은 중복 재검증이며 11개 고유 시험 아님. 나머지는 이전 유효 근거 |
| [Quiz 화면](../verification/quiz-design/REPORT.md) | final-1~4에 걸친 고유 9개 시나리오 통과 | 최종 파일에서 9건 일괄 재실행 아님. 마지막 접근성 언어 수정 경로는 final-4 확인 |

Quiz 보고의 패키지별 77/141 뒤바뀐 표기만 원본 로그에 맞게 정정했다. 실패·0건 실행·시험 준비 오류 기록은 삭제하거나 통과로 바꾸지 않았다.
작은 화면 근거는 iOS 26.4 시뮬레이터 내 **320×480 / 375×560 / 390×720 콘텐츠 영역**이다. 실제 320×568 등의 기종 전체 화면, iOS 17/18 실행과 구분한다.

## 기존 화면 캡처 검수

- [Learn 홈](../verification/learn-design/screens/Learn-home-390x720.png): 세 상태·다음 5장·시작·Trip 진입 확인. 합성 자료 안내와 외곽 흰 영역은 시험 조건이며 출시 화면 승인 근거가 아니다.
- [Quiz 긴 설명](../verification/quiz-design/screens/feedback-320.png): 설명 마지막 문장 아래 Continue가 분리돼 보임. 정적 캡처만으로 전체 스크롤을 통과 처리하지 않고 기존 조작 로그를 함께 사용.
- [Quiz 결과 상세](../verification/quiz-design/screens/results-390.png): 요약은 세로 배치. 상세/버튼 스크롤 도달은 기존 시험 근거. 캡처에서 일부 버튼이 화면 밖이라는 이유만으로 조작 불가로 단정하지 않음.

네이티브 시스템 서체·상단 이동·단순화한 풍경을 사용하며 HTML 낮/노을/밤과 픽셀 단위 일치는 아니다. 최종 모습은 실제 검수 콘텐츠로 사용자 확인이 필요하다. 시험 통과가 디자인 승인은 아니다.

## 다음 순서와 작업 경계

1. Learn 사용 불가 개수 표시와 발음·Undo 썸네일·Q22, Quiz Q18 등의 잔여 항목을 작은 보완 범위로 정한다. 확정 요구를 삭제하는 대안은 사용자 결정 없이는 적용하지 않는다.
2. 대표 Learn/Quiz 화면의 최종 시각 검토를 진행한다. 전체 기존 시험을 다시 돌리기보다 변경 경로만 재검증한다.
3. 별도 승인 뒤 Trip 대표 사진·휴지통 데이터 보호 → Trip 화면으로 이동한다. 이번 검수는 Trip 착수 승인이 아니다.

실기기·전체 VoiceOver/Dynamic Type/언어·실제 대량 사진·iOS 17/18 및 최종 통합 인수는 미검증으로 유지한다. 검수 완료 콘텐츠도 부족하다. 외부 백업 UI/암호화 보류 정책은 유지한다.

## 문서 보존

이번 변경 직전의 기존 미커밋 문서까지 [보존 폴더](history/2026-11-09-before-learn-quiz-closeout/)에 SHA-256과 함께 복사했다. 현재 상태 안내를 위에 추가하고 과거 작업 이력은 보존했다. 요구사항/AC 식별자·기존 데이터 정책을 삭제하지 않았다. 코드·HTML·시험 로그는 변경하지 않았다.
