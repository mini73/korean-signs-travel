# Korean Signs Travel — iPhone 구현 설계 보완서

## 2026-11-10 — 실제 후보 미리보기·4언어 연결·작은 화면 보완

기존 ContentManifest/ID/해시/저장/백업 형식을 유지한다. DEBUG에서만 별도 `.contentreview` 번들+명시 플래그 또는 UUID 시험 저장소+시험 플래그로 후보 미리보기를 허용한다. 원본의 testOnly/미검수 상태는 수정하지 않고 메모리에서만 시험 적격 상태를 만든다. 발음은 이 경로에서 제외한다. 정식 로더와 Release는 기존 검수 경계를 유지한다. 별도 검토 앱은 별도 저장 컨테이너를 사용한다.

UI 문자열의 일본어·간체·번체 누락을 needs_review 초안으로 보완하고 영문 포함 4언어의 서식 인자를 검사했다. 후보 배너까지 앱 locale을 적용한다. 정식 언어 검수 레지스트리 승인은 변경하지 않는다. Diary 저장 버튼 하단 간격을 보완하며 저장 동작은 유지한다.

야간 ZIP은 이번에 로컬에서 확보·무결성 확인했다. 아래 '첨부 대기'는 이전 시점 기록이다. 정식 콘텐츠 편입·음성 생성은 진행하지 않았다. 상세 근거와 남은 경고: [실행 보고서](verification/app-readiness/REPORT.md). 이전 문서/해시는 `docs/history/2026-11-10-before-app-readiness/`에 보존했다.


## 2026-11-10 — 후보 콘텐츠·로컬 발음·품질 보완

기존 ContentManifest/ContentPackLoader의 ID·경로·파일 해시 검사를 재사용하고 optional pronunciation 메타데이터만 추가했다. 원문/kor/콘텐츠 버전/검수/승인 근거가 일치하는 로컬 파일만 기존 Learn 카드·모아보기에서 재생한다. 파일 누락·변조는 발음만 이용 불가로 처리하며 기존 간판 ID·사용자 저장/백업 형식은 유지한다. 앱의 Typecast 직접 호출은 없다.

앱 밖 Typecast 도구는 미호출 계획, 공식 SDK attribution, 정확한 나윤 목록 검증, 요청 전 중단 기록과 중복 방지, WAV/해시 검사를 제공한다. 실제 생성은 별도 승인 대상이며 아직 0회다. 기존 9간판·selection40은 후보 검수표/출처 그룹으로만 정리했다. 야간 ZIP은 첨부 대기이며 확보·OCR 완료로 추정하지 않는다.

Diary의 긴 글·큰 글자에서 저장 버튼 접근 결함을 재현하여 기존 저장 호출은 그대로 두고 하단 안전 영역·키보드 닫기를 보완했다. 최종 관련 UI 4/4 통과와 별도 큰 글자 시험 근거를 확보했으며 frame 실행 경고의 영향은 후속 확인 대상으로 남긴다. 구현·시험 결과와 남은 한계는 [묶음 보고서](verification/content-typecast-quality/REPORT.md) 기준이다. 정식 콘텐츠·사람 검수·디자인 승인·실기기 완료를 의미하지 않는다. 이전 문서 원본/해시는 `docs/history/2026-11-10-before-content-typecast-quality/`에 보존했다.

## 2026-11-09 구현 보완 — 일기 열람과 출력 표현 분리

DiaryEngine/MediaFiles/BookInput/BookRecordPage 및 기존 저장·파일 출력 포트를 재사용했다. DiaryModel은 저장 기록 열람 상태를 편집 초안과 분리한다. Edit는 기존 openSaved 경로로 초안을 이어받고 X는 기존 flush/실패 보호를 유지한다. 저장 모델·백업 형식을 변경하지 않았다.

Core BookPagination의 magazinePages는 기존 메타데이터/원문 페이지 함수를 재사용하고 승인 HTML의 사진 묶음과 사진→원문 순서를 적용한다. UIKit 렌더러가 실제 글자/이미지 크기를 계산하고 비율을 유지한다. 미리보기와 내보내기는 같은 png 함수를 사용하며 실제 결과 해시/크기를 시험한다. 공유 확인 문구는 앱 선택 locale로 읽는다. 오류 시 로딩/빈 기록/과거 출력 성공 표시와 구분한다. [직접 시험·출력·한계](verification/diary-recap-bundle/REPORT.md).

## 2026-11-09 구현 보완 — 계획 사진·휴지통 원자적 저장

기존 PlanningRepository / VisitPlanDeletion / SnapshotStore와 LocalRestoreStore의 배타적 저장·복원 경계를 재사용했다. 새 구조/DI 프레임워크는 추가하지 않았다. PlanBook v1은 원래 필드 그대로 엄격히 읽고, v2는 휴지통 전체 계획·계획 ID별 대표 사진·파일 정리 대기 목록·마지막 생성순을 보존한다. 새 필드 누락/미지원 버전을 허용해 검증을 약화하지 않는다. 기존 ID·일기·학습 형식은 유지한다.

사진은 별도 앱 소유 파일을 먼저 준비하고 원자적 커밋 후 교체한다. 준비 중 취소·종료 시 journal을 통해 미참조 후보만 정리한다. 삭제/교체 후 파일 정리는 모든 기록의 참조와 경로·체크섬을 확인한 뒤 수행하며 실패 시 대기 목록으로 재시도한다. 일기 사진 처리 중에는 정리를 보류한다. 완전 삭제는 남은 계획 편집 초안의 복원용 사본도 닫고 비운다. 일기 초안/사진은 보존한다. 저장 응답 재시도는 같은 operation ID를 재사용한다.

완료 여행 복원도 여행 완료 상태를 변경하지 않으며 기존 NotificationSchedule이 예약을 제외한다. Book은 기존 일기와 삭제 출처로 구성하고 대표 사진은 자동 포함하지 않는다. 과거 백업과 복구 사본은 그대로 둔다. [검증·한계](verification/learn-trip-bundle/REPORT.md), [백업 상세](docs/D78-BACKUP-CONTRACT.md). 아래 과거 미연결/승인 범위는 당시 이력이다.

## 2026-11-09 — Learn・Quiz 마무리 검수 (현재 상태)

Learn 기본 분류·저장 전환·X 이어하기·새 주기 및 Quiz 새 화면은 구현되어 기존 제한적 시뮬레이터 검증 근거가 있다. 아래 L0/L1/L2의 “미연결·후속 승인 전” 문장은 **해당 작업 당시 이력**이며 현재 전체 상태가 아니다. 전체 디자인 최종 승인·실기기 인수 완료로 해석하지 않는다.

현재 기준과 차이: [Learn·Quiz 검수 기록](docs/LEARN-QUIZ-CLOSEOUT-2026-11-09.md). 진행 숫자는 사용자 확정대로 0/N부터 시작하는 **저장된 평가 완료 장수**다. Quiz 힌트와 최종 판정은 사진 선택지 아래로 통일한다(이전 Q8 배치 대체). Try again은 이전 설정 시트→Start 순서이며 Start 전 새 회차를 만들지 않는다.

이 검수에서는 기존 시험·캡처·현재 소스를 대조했으며 새 시험이나 앱 실행은 하지 않았다. 디자인 잔여 사항·사용 불가 콘텐츠 수 표시·실기기 미검증은 검수 기록에 남겼다. Trip 구현과 Git 커밋은 진행하지 않는다. 이전 문서 작업본은 `docs/history/2026-11-09-before-learn-quiz-closeout/`에 보존했다.


## 후속 승인 — 2026-11-09 / L2 전환 데이터 계약

L1 보고 뒤 사용자가 다음 전환 단계를 승인했다. 이번 L2 산출물은 **읽기 전용 전환 후보 계산**이다. 검증된 구형 checkpoint를 그대로 보유하고, 순번 기준 마지막 유효 평가·전체 기간 Quiz 학습 ID·진행 중 구형 회차의 정책을 구분한다. 새 주기 후보는 평가 원문을 삭제하지 않고 분류 범위만 분리한다.

기존 앱의 저장/출제 경로에는 아직 연결하지 않았다. 새 저장 형식·실제 마이그레이션·기본 분류 회차 실행·UI 연결을 완료했다고 표시하지 않는다. L3 이후와 Git 커밋은 별도 승인 전 진행하지 않는다. 기존 네 정책과 기능/AC ID, 실패·미검증 이력은 유지한다. [L2 작업 범위 및 검증](docs/L2-LEARN-TRANSITION.md). 직전 작업본은 `docs/history/v0.1.23-before-l2/`에 보존했다.

## 이전 승인 범위 — 2026-11-09 v0.1.23 / L0·L1

L1은 기존 Checkpoint/Document와 주입된 저장 포트를 재사용한다. 알 수 없는 필드의 조용한 소실과 읽기 실패 후 오래된 상태의 쓰기를 차단한다. 기존 스키마와 간격 반복 규칙은 그대로이며 새 데이터 계약/변환은 L2 이후다.

- 네 가지 확정 정책과 검증 계약: [Learn 전환 v0.1.23](docs/LEARN-TRANSITION-v0.1.23.md). 새 주기, 순번 기반 순서, 가용 콘텐츠 집계, 저장 중 X 정책은 더 이상 미정이 아니다.
- v0.1.22 UI/UX 정책은 이 보완 및 이후 사용자 승인 사항과 함께 읽는다. 이번 변경은 해당 네 정책과 L1에 한정하며 다른 HTML 디자인의 최종 승인을 뜻하지 않는다.
- 문서의 목표 동작과 실제 구현을 구분한다. L1은 구형 읽기 보호이며 기본 분류·주기·마이그레이션·UI는 구현 대기다. 실적은 [작업 보고](docs/L0-L1-LEARN-READ-PROTECTION.md) 참조.
- 기존 미커밋 문서 원문: `docs/history/v0.1.22-before-l0-l1/`. 과거 승인·실패·미검증 이력은 보존한다.

## 이전 승인 이력 — 2026-11-07 v0.1.22 / 당시 문서 갱신만

- **정책 기준:** [Q1~Q29·Learn·대표 사진·휴지통 계약](docs/UI-UX-POLICY-v0.1.22.md). 아래 과거 시점 요약과 최초 설계/시험 기록은 이력이며 충돌 시 이번 계약을 따른다. 이전 5개 문서 원문과 해시는 docs/history/v0.1.21/에 보존했다.
- **Learn:** 새 회차는 기본 분류(고유 최대 10장·회차당 한 평가), 다시 학습 우선·알아요 자동 제외. X는 보존/이어하기. 홈 상태 수·진행률·Q21 횟수 구분. 구버전 진행 회차는 기존 규칙으로 완료 후 전환; 저장 정책 버전으로 분기, 모드 선택 없음. 기존 간격 반복 코드는 과거 검증용 보존.
- **Q11/Q26/휴지통:** 누르는 동안 확대와 아이콘/X 확대 분리. 대표 사진은 계획 소유·저장 성공 후 교체. 휴지통 이동/개별 복원/확인 후 완전 삭제 승인; 일기·일기 사진·최소 출처/순서·공유 파일·사진 앱 원본 보호. 과거 불완전 기록은 복원 불가, 여행없음/기간밖 복원 보류. 완료 여행 복원은 완료 유지·방문 알림 없음.
- **Recap 추가 답변 ①:** 열기/출력 시 최신 기록 반영 유지. 이미 내보낸 파일 자동 변경/덮어쓰기 금지. 새 재생성 버튼·백그라운드 재출력·생성 시점 고정 기능을 추가하지 않는다.
- **디자인:** Q4 공개 후 화면 평가 버튼으로 CF-07 변경 승인. 먹빛·한지 및 Q29 종이 스크랩북/사진 매거진 방향 승인; v10.2 전체 승인 아님. Claude 시안 승인 후 Codex 화면·기능 묶음 통합. Q25 공급자 검토만 재개 가능, API 연결 보류.
- **구현 상태:** 이번에는 문서만 변경. 새 정책의 코드·HTML·데이터 변환·시험은 미실행/구현 대기. 기존 D 실적·실패·미검증은 유지. 기존 미커밋 변경 보존, 커밋·브랜치 변경 없음.

## 과거 이력 — 2026-11-07 v0.1.21 당시 상태

- **확정 원칙(사용자 요청):** 긴 설명·반복 안내 중 UI로 표현할 수 있는 것은 진행 단계 표시·상태 칩·배지·아이콘+짧은 라벨·진행 막대로 바꾼다. 중요한 정보와 접근성 텍스트는 유지하고 아이콘만으로 의미를 전달하지 않는다(UX-04). 빈 상태·오류·완료·취소·로딩은 화면 공통 형식으로 표현한다(UX-05 원칙).
- **승인 대기:** 먹빛 레이어 HTML(v8~v10.1)과 그 위의 v10.2 UX 시안(`Claude outputs/v10.2-ux`)은 디자인 후보다. 화면별 구체 표현, UX-05의 구체 형식, 흐름 변경 제안 UXP-01~05, 충돌 CF-07은 사용자 승인 전 확정 요구가 아니다.
- **변경 없음:** 기능·데이터 구조·저장/백업/복원 호환성·주요 제스처·탐색 구조·필수 안내를 바꾸지 않는다. SwiftUI는 수정하지 않았다. 동작의 확정 기준(v7-stabilization과 이 SRS), 기존 실패·실기기 미검증 기록을 유지한다.

## 과거 이력 — 2026-11-05 v0.1.20 당시 상태

- **확정 변경:** 온라인 가게 검색 API 연동과 공급자 비교·검토는 보류한다. 기존 종류 선택·장소 직접 입력을 재사용하고 종류를 여행 스티커로 표현하는 오프라인 방향을 채택한다. 외부 검색·위치 권한·유료 API를 추가하지 않는다.
- **역할과 순서:** UI·UX와 여행 스티커 디자인은 Claude가 담당한다. 사용자 디자인 승인 후 Codex가 화면·기능 묶음별로 SwiftUI에 통합하고 소프트웨어 품질을 검증한다. 디자인과 기능을 별개로 완성한 뒤 마지막에 합치는 방식이 아니다. 이번 문서 갱신은 새 화면 구현 승인이나 Liquid Glass 본격 적용 승인이 아니다.
- **실제 상태:** D80~D85 내부 구현·자동 검증 완료, 사용자용 외부 백업·복원 UI는 미완료/보류다. D86 검색 상태 기반만 부분 구현 후 보류(3a181e6, 3cedb88); 스티커 전환은 디자인·통합 구현 예정이며 완료가 아니다. D91 이후는 이번 범위 밖이다.
- **미확정 제안:** Trip·Diary 통합(별도 Diary 진입 제거 포함), 일정별 코멘트 구성, 일기 항목 추가·제외, 계획 밖 장소 기록, Book 스티커 활용은 검토 사항이다. 구현·데이터 변경의 근거로 삼지 않는다. 새 공수·스티커 목록/자산·구체적 조작은 미확정이다.
- **기존 유지:** 승인된 두 일기·사진 편집, 계획 삭제 후 기록/사진/생성순 보존, 다국어·오프라인·날짜·알림·백업/복원 호환성을 유지한다. 화면 통합 제안으로 데이터 종류·ID·기록 날짜를 합치거나 바꾸지 않는다. 기존 실패·재실행·실기기/수동 미검증 기록은 과거 근거로 보존한다.

갱신: 2026-11-09 (Asia/Seoul) · SRS v0.1.23. L0·L1만 승인; 직전 작업본 보존: docs/history/v0.1.22-before-l0-l1/.

## 1. 기준·변경 범위

최신 [PRD/SRS v0.1.22](PRD-SRS.md) 전체, [디자인 브리프](CLAUDE-DESIGN-BRIEF.md), [v7-stabilization HTML](<Claude outputs/v7-stabilization/v7-html/ScrollNav.dc.html>)을 기준으로 SRS §7 UML·ERD와 §8 원칙을 구체화한다. 기능 우선순위는 최신 사용자 결정 → SRS 확정 사항 → 그와 일치하는 HTML 동작 → 기술 제안이다. HTML에 존재한다는 이유만으로 미정 정책을 확정하지 않는다.

주 프로젝트에는 별도 구현 설계서가 없었다. 사용자 확인에 따라 이 파일을 새로 작성했다. 기존 `../korean-signs/IMPLEMENTATION-DESIGN.md`는 순수 규칙, 경량 헥사고날, 생성자 주입, TDD 원칙만 참고했다. 기존 프로젝트·HTML·사용자 저장소는 보존한다. 최초 설계 당시 HTML을 기준으로 D01~D03 기반 작업에 착수했다. 현재 상태는 위 요약과 작업별 보고서를 따른다. 아래 최초 조사 표는 설계 당시의 관찰 기록이며 최신 구현 결과는 docs/의 D 작업 보고서로 구분한다.

| 확인 자료 | 현재 근거 |
|---|---|
| 최초 설계의 PRD/SRS | 보존본 v0.1.6, SHA-256 `99701445a806014b5659bc2160bfafd46292493c494f7162eb8900f4f2a205fa` |
| 안정화 HTML | SHA-256 `dfba1247572ae3ab59918ffdeb33e91c98c8027104c27ee8c1672d3a85e0357b` |
| 브리프 | SHA-256 `43774c56d606ba755f309a3c48ae93f584659adaa80677628c162e872f5f266e` |
| 이전 시험 기록 | 안정화 폴더 README 및 `verification/calendar-timezone/`. 이번 작업에서 재실행하지 않음 |
| 개발 환경 조회 | Xcode 27.2 (27B52), Swift 6.4.2, iPhoneOS SDK 27.2. 버전 조회만 수행; 일부 캐시/FSEvents 경고가 있었으며 빌드·서명·단말 연결을 검증한 것이 아님 |
| 네이티브 현황 | 주 프로젝트에서 Swift 소스·Xcode 프로젝트를 발견하지 못함. 구 프로젝트의 구현/시험 실적을 이 앱의 실적으로 합산하지 않음 |

**이번 대화의 추가 확정:** 백업은 별도 영역에서 검증한 뒤 전체 교체하고 기존 데이터 복구 사본을 보존한다. SRS B-06/OPEN-03의 ‘병합/교체 미정’보다 이 결정이 우선한다. 암호화·복구 사본 보관 기간·콘텐츠 팩 범위는 이 결정에 포함되지 않는다. D01에서 SRS v0.1.7에 반영했다. §14는 당시의 반영 대상 기록이다.

**과거 확정 — 간격 반복 호환/구버전 진행 회차 전용(새 기본 분류에 적용 금지):** 사용자가 SRS §5.1 제안값을 채택했다. 세션 최대 10회 평가, 복습 최대 5+신규 최대 5 및 부족분 보충, 다시 학습은 다른 카드 3회 평가 뒤 재노출·같은 세션 최대 2노출, 알아요의 연속 횟수별 1/3/7/14일 간격을 적용한다. 다시 학습의 연속 횟수 초기화도 해당 SRS 규칙을 따른다. 기존 구 프로젝트의 수치를 무조건 승계한 것이 아니라 이번 명시적 선택이다.

**공수 조건:** 개발자 1명, 1 man-day=8시간은 산정 가정. 실제 기한·하루 작업 시간·개별 검증 기종 범위는 미정이다. iOS 17 이상·iPhone 전용은 확정했다. [구현 계획서](IMPLEMENTATION-PLAN.md)는 공수와 선행 조건만 제시한다.

## 2. 실제 HTML과 네이티브 목표의 구분

다음은 이번에 읽은 코드의 정적 근거다. 이 표는 해당 기능의 전체 실행 검증 결과가 아니다. 같은 이름의 메서드가 중복 선언된 부분은 뒤쪽 유효 구현을 기준으로 읽었다. React 상태 저장·가드 래핑 자체를 Swift로 복제하지 않는다.

| 영역 | HTML 근거 위치 | 실제 범위와 네이티브 보완 |
|---|---|---|
| 학습 | `beginFresh` 2301, `rate` 2310, `commitLearning` 2329, `undo` 2351 부근 | 뜻 공개·평가·저장 실패·취소 보호 존재. `SESSION_ORDER` 기반 시연 큐이며 날짜별 복습 엔진 완성을 뜻하지 않음. L-01~07 전체 규칙을 Core에서 구현 |
| 퀴즈 | `quizStart/quizPick/quizNext` 2611~2644 | 브라우저의 출제·판정·결과 흐름. 검수된 실제 사진/문항·네이티브 저장·접근성은 별도 구현 |
| 여행 날짜 | `tripToday/planDefaultDay/openAdd` 2411~2439, `pickFormTrip` 2451, `koreaToday` 3024, `defaultDay` 4005 | 한국 공통 날짜·여행 현지 날짜·진입별 기본 날짜를 구분. P-06/10~16을 Swift 날짜 정책으로 이전 |
| 저장·초안 | `writeNow` 3529, `checkpointDrafts/installDraftGuards` 3602~3639 | localStorage 저장·읽기 비교 및 이동 전 보호. 앱은 DB 트랜잭션과 파일 준비를 분리하며 저장 전 성공 표시 금지 |
| 일기·사진·삭제 | `dPickFiles/saveDiary/doDelete` 3741~3829 | 선택 파일을 축소해 브라우저 저장, 두 일기·삭제 출처 분리. HTML의 8개 선택/900px/품질 수치는 제품 정책 아님. 파일 기반 실제 사본·디스크 부족·강제 종료 검증 필요 |
| 제스처 | 이벤트 연결 778, `edgeDown` 3390, `dayCancel/pullCancel` 4100/4124 | 시스템 취소와 손 놓기 분리, 분할 목록 가장자리 보호. iOS의 인식기·스크롤·접근성과 다시 검증 |
| 알림 | `visitTarget/simVisit` 2706, `bannerTap` 3854 | 안정 여행 ID·계획 ID·날짜로 모의 배너 진입. OS 예약·권한·콜드 스타트 구현은 없음 |
| Book·공유 | `buildPages` 3951, `doShare/systemSave` 2691~2692 | 기록 기반 페이지 생성 존재. 시스템 공유/이미지 저장은 모의. 실제 렌더러·파일·시스템 공유 필요 |
| 백업 | 유효 `exportBackup` 3937~3948 | JSON 파일 다운로드 요청은 실제 코드. 복원은 없음; 다운로드 요청과 파일 보존 성공은 구분. iPhone 전체 교체 복원 구현 필요 |
| 검색·언어 | `searchMsg` 4497, `LANG_BASE` 1783~1787 | 실제 검색 미연결. 영어만 시제품 제공, 일본어·간체·번체 비활성. 4로케일 지원 완료로 판단 금지 |
| 여행 전체 삭제·기간 축소(미정), 일기 개수(후속 확정) | `doTripDelete` 3289, `tripEditPlan` 3831, `saveDiary` 3773 | HTML 코드만으로 사용자 승인을 대체하지 않는다. 일기 개수는 후속 승인으로 날짜/계획별 각 1개 계속 편집으로 확정했고, 전체 삭제·기간 축소는 보류한다 |
| 과거 자료 복사 | `copyV6` 2066, `copyRetry` 3904 | HTML 내부 버전 복사 안전성 참고. 새 iPhone 앱이 브라우저/구 앱 데이터를 자동 읽는 기능은 승인되지 않음 |
| 시연 콘솔 | HTML 하단 시험 모드·실패 주입·가상 오늘 | 개발 시험용으로만 대응. 출시 메뉴·데이터 삭제 기능으로 이식하지 않음 |

정확한 줄은 위 해시 기준이다. 기존 시험의 132개 로직·32개 격리 Chrome·7개 시간 행렬 통과는 이전 보고서의 제한된 HTML 증거다. 전체 AC-01~49, 네이티브 앱, Safari·VoiceOver·OS 알림의 통과로 확대하지 않는다.

## 3. 기존 설계의 유지·수정·제외

| 처리 | 내용 | 이유 |
|---|---|---|
| 유지 | 순수 모델·상태 전이, UI/저장 분리, 생성자 주입, 실패부터 검증하는 TDD | SRS §8 및 이번 사용자 지시 |
| 유지 | 학습/퀴즈 분리, 안정 ID, 언어 독립 진도, 저장 성공 후 전이 | L-03/05/07, Q-02/10 |
| 확장 | 여행·두 일기·초안·미디어·Book·알림 및 날짜 정책 | SRS §5~7의 여행 앱 기능 |
| 수정 | 서버 권위·동기화 필수 → 개인 기록 로컬 원본 | O-01/03, CF-02 |
| 수정 | 한국어 포함 UI → en/ja/zh-Hans/zh-Hant, 한국어 원문·발음 유지 | §8.1. 후보 8개는 제공 완료 아님 |
| 수정 | 다일 연결 여행길 → 선택한 하루 전체 보기 | U-01/07~14 |
| 제외 | 개인 진도 서버 outbox·계정·24시간 인증/캐시 차단·일기 서버 전송 | 최신 요구에 없음 또는 대체됨 |
| 제외 | 과거 고정 픽셀·복습 수치·임시 음성·그림·미검수 문항의 무조건 승계 | 제안과 확정을 구분 |
| 보류 | 독립 하루 계획 보관/편입, 여행 전체·일기 자체 삭제, 날짜 대량 이동, 시간대 사후 변경 | OPEN 정책이며 확정 기능 누락과 구분 |

## 4. 경량 헥사고날 구조와 기술 선택

**지원 OS 확정:** iOS 17 이상, iPhone 전용. 구조는 SwiftUI 앱 1개 + `TravelCore` Swift Package 1개를 사용한다. Foundation 값 타입은 허용하되 Core에 SwiftUI/CoreData/UIKit/PhotosUI/UserNotifications/HTTP 객체를 노출하지 않는다. Core 내부는 Domain/Application/Ports 폴더로 구분하고 기능마다 패키지를 만들지 않는다. iOS 하한은 확정했고 개별 지원 모델의 검증 범위는 별도다. 더 최신 SDK를 사용한다는 사실이 구버전 기기에서의 동작 증거는 아니다.

지원 기기는 우선 iOS 17을 실행할 수 있는 iPhone을 후보 범위로 제안한다. 새 하드웨어 전용 기능을 사용하지 않아 특정 최신 모델을 필수로 할 이유는 현재 없다. iOS 17은 관찰 가능한 화면 Store 등 현대 SwiftUI 구현을 활용하면서 최신 OS 전용 기능을 피하는 출발점이다. 실제 확보한 작은 화면 기기와 일반 화면 기기에서 사진/Book 메모리·분할 상세 가독성·제스처·알림을 확인한 뒤 최소 기종을 확정한다. simulator 목록이나 SDK 버전만으로 모든 후보 기종 지원을 선언하지 않는다. 낮은 OS 대응이 필요하면 D02에서 기능별 availability와 대체 구현 공수를 재산정한다.

저장은 Core Data 단일 로컬 영속 저장소와 앱 전용 미디어 디렉터리를 우선 제안한다. 기존 설계 경험을 활용하고 학습·여행 변경의 원자 단위를 명확하게 검증하기 위한 선택이다. SwiftData와 이중 구현하지 않는다. CloudKit·외부 DB 라이브러리·DI 프레임워크는 기본 구성에 추가하지 않는다.

```mermaid
flowchart TB
    UI[SwiftUI Views] --> SS[MainActor Feature Stores]
    SS --> UC[TravelCore Use Cases]
    UC --> RULE[Pure rules and state transitions]
    UC --> PORT[Core owned small ports]
    DB[Core Data adapter] -. implements .-> PORT
    FILE[Local media and backup adapters] -. implements .-> PORT
    OS[Notifications Photos Audio Share adapters] -. implements .-> PORT
    NET[Catalog Search Report adapters] -. implements .-> PORT
    ROOT[App composition root] --> SS
    ROOT --> DB
    ROOT --> FILE
    ROOT --> OS
    ROOT --> NET
    NET --> EXT[Online content or search services]
```

위 도식의 실선은 호출·생성 의존, 점선은 포트 구현이다. Core가 구체 어댑터를 생성하거나 역으로 import하지 않는다. 다국어 UI와 문서 언어는 별개다.

| 경계 | 최소 계약·주입 대상 | 주의 |
|---|---|---|
| LearningStore | 평가/Undo/초기화의 예상 revision과 한 번의 commit, session 조회 | 이벤트·진도·큐·Undo를 서로 다른 save로 분리 금지 |
| QuizResultStore + StudiedSignQuery | 완료 회차 저장, 학습된 ID 읽기 | 퀴즈에 학습 쓰기 권한 주입 금지 |
| TravelStore | 여행/계획/일기/초안의 명령별 원자 commit, 날짜별 기록 조회 | 엔터티별 범용 CRUD를 View에 노출하지 않음 |
| Catalog | 검수·로케일·버전·자산 준비 상태 조회 | Core는 URL·이미지 프레임워크를 모름 |
| MediaFiles | 선택 파일 준비·검증·읽기·실패 반환 | 사용자 미디어를 캐시 정리 대상으로 취급하지 않음 |
| NotificationScheduler | 원하는 예약 집합 적용·취소·조회 | OS 권한과 앱 설정, 데이터 저장과 예약 성공 분리 |
| BackupFiles | 일관된 내보내기, 임시 검증, 복구 사본, 교체 | 일반 저장 API에 복원 우회 경로를 만들지 않음 |
| Search/Report/Audio/Share | 실제 필요한 외부 효과별 소수 계약 | 해당 기능 구현 시에만 추가 |
| Clock/ID/Random | `now`·ID 생성·순열 주입 함수 | 순수 날짜 계산/값 타입까지 protocol로 감싸지 않음 |

포트 수는 기능 수만큼 늘리지 않는다. LearningStore·TravelStore·QuizResultStore는 하나의 저장 어댑터가 구현하되 각 소비자에는 필요한 인터페이스만 전달한다. 외부 I/O가 없는 규칙은 일반 함수/구조체다. 전역 싱글턴·서비스 로케이터·범용 이벤트 버스는 두지 않는다.

`AppCompositionRoot`에서 실제 어댑터와 유스케이스를 만들고 화면 Store 생성자로 넘긴다. 테스트/Preview는 같은 생성자에 Fake 저장·고정 시각·난수를 넣는다. SwiftUI Environment는 이미 구성한 객체 전달에만 사용한다. 화면 Store는 `@MainActor`, 저장은 직렬 writer와 Core Data context queue를 사용하고 context 객체를 actor 경계로 전달하지 않는다. 비동기 actor의 재진입만으로 원자성이 보장된다고 가정하지 않고 revision/operationID를 검사한다.

단계별 목표 파일 구조(D02~D03은 기반 부분만 생성):

```text
ios/TravelApp/                 App, Feature Stores/Views, Adapters, Resources
ios/Packages/TravelCore/       Domain, Application, Ports, Tests
ios/TravelAppTests/            persistence, media, Store, OS adapter contracts
ios/TravelAppUITests/          isolated UI and acceptance scenarios
contracts/fixtures/           versioned content, backup and behavioral fixtures
content-tools/                validation and reviewed-pack preparation
backend/                      only when content/search/report role is decided
```

## 5. 데이터 모델·ERD와 무결성

SRS §7의 두 일기·선택적 계획 연결 구조를 유지한다. `LocalDate`는 Gregorian 연월일 값, `LocalTime`은 선택적 시분 값, `Instant`는 절대 시점이다. 여행 현지 날짜를 UTC 자정 타임스탬프로 대체하지 않는다. 표시 로케일과 날짜 계산용 calendar/timeZone은 별개다.

```mermaid
erDiagram
    TRIP ||--o{ TRIP_DAY : contains
    TRIP_DAY ||--o{ VISIT_PLAN : schedules
    SIGN_KIND ||--o{ VISIT_PLAN : categorizes
    SAVED_PLACE o|--o{ VISIT_PLAN : optional_place
    TRIP_DAY ||--o| DAY_DIARY : records
    TRIP_DAY ||--o{ VISIT_DIARY : records_on
    VISIT_PLAN o|--o| VISIT_DIARY : optional_link
    DAY_DIARY ||--o{ DAY_ATTACHMENT : attaches
    VISIT_DIARY ||--o{ VISIT_ATTACHMENT : attaches
    MEDIA_ASSET ||--o{ DAY_ATTACHMENT : references
    MEDIA_ASSET ||--o{ VISIT_ATTACHMENT : references
    TRIP o|--o{ EDIT_DRAFT : owns_after_selection
    EDIT_DRAFT ||--o{ DRAFT_ATTACHMENT : prepares
    MEDIA_ASSET ||--o{ DRAFT_ATTACHMENT : references
    SIGN_KIND ||--o{ SIGN : classifies
    SIGN ||--o{ CONTENT_TRANSLATION : translates
    SIGN ||--o{ LEARNING_EVENT : evaluated
    SIGN ||--o| LEARNING_PROGRESS : progresses
    QUIZ_RUN ||--o{ QUIZ_RESULT_ITEM : contains
    SIGN ||--o{ QUIZ_RESULT_ITEM : references
    TRIP {
        UUID id PK
        date startDate
        date endDate
        string timeZoneID "nullable unconfirmed"
        datetime completedAt "nullable"
        date completedLocalDate "nullable if unknown"
        int revision
    }
    TRIP_DAY {
        UUID id PK
        UUID tripID FK
        date localDate "unique with tripID"
    }
    VISIT_PLAN {
        UUID id PK
        UUID scheduledDayID FK
        string signKindID FK
        UUID placeID FK "nullable"
        string localTime "nullable"
        string todo
        string memo
        int inputOrder
    }
    VISIT_DIARY {
        UUID id PK
        UUID recordDayID FK
        UUID planID FK "nullable"
        UUID sourcePlanID "stable provenance"
        string planLinkState "linked or deleted"
        string contextSnapshot
        int sourcePlanSequence "nullable for legacy"
        string text
        int revision
    }
    DAY_DIARY {
        UUID id PK
        UUID recordDayID FK
        string text
        int revision
    }
    EDIT_DRAFT {
        UUID id PK
        UUID tripID FK "nullable before target selection"
        date localDate "nullable until chosen"
        string entryContext
        string sourceSignID "nullable"
        UUID targetID "nullable"
        int revision
        string payload
    }
    MEDIA_ASSET {
        UUID id PK
        string relativePath
        string checksum
        int byteCount
        string mediaType
        string preparationState
    }
```

2026-11-03 사용자 확정: 여행 날짜별 하루 일기 1개·원래 계획별 방문 일기 1개를 독립 ID로 계속 편집한다. 기록 날짜는 예정일 변경·계획 삭제와 별개로 유지한다. 사진 첨부에는 각 부모 ID·mediaID·순서를 저장한다. 초안 payload의 종류는 plan/dayDiary/visitDiary로 검증하며 서로의 필드를 섞지 않는다. 여행을 아직 선택하지 않은 계획 입력에도 독립 draftID를 부여해 보존한다. `tripID`가 없는 초기 계획 초안은 별도 구분값으로 검증하며 가짜 여행을 만들지 않는다. 위 TRIP→EDIT_DRAFT 관계는 여행 선택 이후의 소유 관계를 나타내며 초기 계획 초안만 연결이 선택적이다.

**필수 불변식과 저장 경계**

1. `(tripID, localDate)`는 유일하다. 여행 기간의 모든 날짜를 미리 행으로 만들 필요는 없으며 빈 날짜 조회는 기간에서 계산한다. 기록이 생길 때 날짜 행을 함께 저장한다. 같은 날짜의 다른 여행 기록은 섞지 않는다.
2. 방문 예정일과 일기 기록일은 별개다. 예정일 수정 시 기록일을 자동 수정하지 않는다. 기간 축소·범위 밖 기록은 OPEN-13 결정 대상이며, 이미 존재하는 범위 밖 기록을 로드 시 버리지 않는다. Diary/Book의 기록 조회는 현재 계획이나 기간 필터만으로 한정하지 않는다.
3. 방문 계획 삭제는 계획 제거+방문 일기 연결 해제+삭제 출처 저장을 한 DB commit으로 처리한다. 일기/사진으로 cascade delete하지 않는다. `planID=nil`만으로 정상 삭제를 추정하지 않고 sourcePlanID·삭제 상태를 확인한다. 잘못된 참조는 손상 상태로 분리한다.
4. 삭제 출처는 원래 계획ID·생성순·간판 종류·가게명·할 일·예정 날짜/시각을 보존하며 삭제된 계획의 기록으로 표시한다. 주소·계획 메모 추가 복제나 자동 공유는 하지 않는다. 이는 OPEN-14 사용자 확정이다.
5. 학습은 event·progress·queue·session·undo·revision을 단일 저장 단위로 처리한다. 완료 퀴즈는 별도 회차/결과 저장이며 완료 이력 20개 절단도 그 commit에 포함한다. 학습 초기화가 퀴즈/여행/일기에 전파되지 않는다.
6. operationID를 재사용한 재시도는 같은 결과를 돌려준다. 예상 revision과 다른 늦은 응답은 새 편집을 덮어쓰지 않는다. DB commit 후 UI 적용 전에 중단돼도 재조회하여 저장된 사실을 표시한다.
7. 미디어 파일과 DB의 원자성을 가정하지 않는다. 파일 준비·검증→안정 경로 이동→DB 참조 commit 순으로 처리한다. 실패한 후보 파일은 추적 가능한 임시 파일로 남기며 정상 기록 파일을 삭제하지 않는다. 시작 시 중단 작업을 진단하고 미참조 후보만 정리한다.
8. 설정은 백업되는 로컬 데이터에 저장한다. 일기 본문·사진·주소를 진단 로그에 기록하지 않는다. OS 권한/인증 비밀은 백업 데이터에 포함하지 않는다.

## 6. 주요 유스케이스·UML

```mermaid
classDiagram
    class FeatureStore
    class CommitRating
    class Navigate
    class SaveDiary
    class DeletePlan
    class RestoreBackup
    class LearningStore {
        <<interface>>
        commit(expectedRevision, operationID, change)
    }
    class TravelStore {
        <<interface>>
        commit(expectedRevision, operationID, change)
        records(tripID, localDate)
    }
    class MediaFiles {
        <<interface>>
        prepare(editTarget, token)
    }
    class CoreDataAdapter
    FeatureStore --> CommitRating
    FeatureStore --> Navigate
    FeatureStore --> SaveDiary
    FeatureStore --> DeletePlan
    FeatureStore --> RestoreBackup
    CommitRating --> LearningStore
    Navigate --> TravelStore
    SaveDiary --> TravelStore
    SaveDiary --> MediaFiles
    DeletePlan --> TravelStore
    CoreDataAdapter ..|> LearningStore
    CoreDataAdapter ..|> TravelStore
```

이 도식은 모든 유스케이스에 클래스를 하나씩 강제하는 파일 설계가 아니다. 순수 함수와 작은 구조체로 구현할 수 있다. RestoreBackup은 §10의 파일/저장소 어댑터를 사용하고 일반 FeatureStore가 직접 DB를 교체하지 않는다.

### 6.1 저장 후 평가·취소

```mermaid
sequenceDiagram
    actor User
    participant UI as LearnStore
    participant Rule as Learning rules
    participant DB as LearningStore port
    User->>UI: 공개 후 평가 또는 최신 Undo
    UI->>Rule: 현재 revision과 입력
    Rule-->>UI: 저장 후보와 operationID
    UI->>DB: 원자 commit
    alt 저장 성공 또는 같은 작업의 재시도
        DB-->>UI: 확정 상태
        UI-->>User: 결과와 다음 카드 또는 복원 카드
    else 저장 실패
        DB-->>UI: 오류
        UI-->>User: 현재 카드 유지 및 재시도
    end
```

공개 전/확대 중 평가는 거부한다. v0.1.22 Q4에 따라 공개 후 화면 평가 버튼을 제공하고 스와이프와 같은 CommitRating에 연결한다. 접근성 명령·키보드도 같은 CommitRating을 사용한다. 오래된 Undo는 거부하며 취소 후 같은 카드의 뜻 공개 상태를 복원한다. 학습→계획 이동은 카드/공개/평가/Undo 상태를 보호하고 평가를 만들지 않는다.

다음 문단은 구버전 진행 회차·과거 검증 전용이다. 새 기본 분류는 아래 v0.1.22 설계를 따른다. 복습/신규 한쪽 부족분은 사용 가능한 다른 쪽으로 보충하되 미검수/범위 밖 자료를 쓰지 않는다. 재노출은 실제 다른 카드 평가 3회와 2노출/10회 상한을 함께 만족할 때만 배치한다. 부족한 큐를 이유로 3회 조건을 줄이지 않는다. 복습 due 계산의 출발 시점·시간 역행 처리는 주입된 Instant와 순수 정책으로 구현하고, 기기 시계 변경으로 이미 저장한 평가를 삭제/중복 생성하지 않는다. v0.1.8 사용자 확정에 따라 평가 시점부터 24시간 간격을 더한다. 시계 역행은 기존 기한을 고치지 않고 새 평가를 실제 현재 시각과 증가 순번으로 기록하며 안내한다. 다시 학습은 다음 세션 즉시 후보가 된다.

퀴즈는 Q-01~10의 독립 상태 전이: `awaitingFirst → awaitingSecond(4개 첫 오답만) → final`. 2개 모드는 첫 선택으로 final. 시작 때 범위 내 문항/오답/배치를 고정하고 화면 재표시로 재추첨하지 않는다. N=min(5,V), 첫 오답 비활성화, 최종 판정 뒤만 정답·해설 공개, 결과 건수·최근 20회 저장을 지킨다. 미완료 회차는 프로세스 재시작 후 복원하지 않으며 백그라운드에서는 가능한 메모리 상태를 유지한다.

### 6.2 날짜 탐색·선택·알림

```mermaid
stateDiagram-v2
    Calendar --> DayOverview: 날짜 명시 선택
    DayOverview --> DayOverview: 유효한 이전 다음 날짜 입력
    DayOverview --> SplitDetail: 간판 탭
    SplitDetail --> SplitDetail: 목록 스크롤 또는 포커스 이동
    SplitDetail --> SplitDetail: 다른 간판 명시 활성화
    SplitDetail --> DayOverview: 상단 날짜 변경
    DayOverview --> Calendar: 캘린더
    SplitDetail --> Calendar: 캘린더
    DayOverview --> Diary: 계획 없는 날 포함
    VisitNotification --> SplitDetail: 대상 검증 및 초안 보호 성공
    EveningNotification --> Diary: 원래 대상 날짜
    VisitNotification --> MissingTarget: 대상 없음 또는 날짜 불일치
```

Navigate 입력은 `tripID + localDate + optional planID + entryReason`이다. 단순 날짜 변경은 DB 기록 날짜를 쓰지 않는다. 분할 목록 스와이프는 뒤로 가기·날짜 이동으로 전파하지 않는다. 탭만 선택을 바꾸고 중앙 강조·오른쪽 상세를 같은 ID로 그린다. 알림 직접 활성화만 선택의 별도 명시 경로다.

제스처 상태는 `idle → tracking → eligible → committed`이며 cancel은 어느 단계든 idle로 복귀한다. pointer/touch cancel에 해당하는 시스템 취소·앱 비활성화·다중 터치 중단을 손 놓기와 분리한다. 취소는 날짜 전환을 실행하지 않는다. 일반 스크롤·관성·바닥 도달은 이동 사유가 아니다. 하루 전체 보기의 방향과 종이 전환 의도는 유지하되 거리/속도 수치는 실기기 검증 전 고정하지 않는다.

### 6.3 사진·초안·이동 보호

```mermaid
sequenceDiagram
    actor User
    participant Editor
    participant Files as Media adapter
    participant Store as TravelStore
    User->>Editor: 사진 선택
    Editor->>Store: 원래 대상과 초안 checkpoint
    Editor->>Files: prepare(tripID, draftID, revision, token)
    User->>Editor: 날짜 이동 또는 알림 탭
    Editor-->>User: 처리 중 이동 보류, 완료 후 재시도
    Files-->>Editor: 준비 결과와 원래 token
    Editor->>Store: 원래 초안의 파일 참조 저장
    alt 저장 성공
        Editor-->>User: 사진 준비됨, 일기 저장은 별도
    else 저장 또는 파일 처리 실패
        Editor-->>User: 기존 기록 유지, 오류와 재선택/재시도
    end
```

v7 안정화의 최소 보호를 승계해 사진 처리 중 앱 내 이동을 보류한다. OS 종료까지 막을 수 있다고 약속하지 않는다. 선택 파일을 앱 임시 영역으로 확보한 부분만 복구 가능하며 미확보 파일은 재선택 안내한다. 늦은 콜백은 현재 화면 대상이 아니라 원래 draftID/token에만 적용한다. 저장 성공 체크는 일기 commit 이후에만 표시한다.

Continue draft는 동일 여행·진입 경로·학습 간판/편집 대상의 다른 날짜 초안을 명시적으로 선택하는 경로다. 현재 입력을 먼저 보존하고 원래 날짜로 복원한다. 자정 경과나 기본 날짜 변경으로 초안 날짜를 덮어쓰지 않는다. 초안 저장 실패 시 이동을 확정하지 않는다. 앱 내 이동 보호와 프로세스 강제 종료 시 미저장 입력 복구의 한계를 구분해 안내한다.

## 7. 날짜 정책 — 공통 한국 날짜와 여행 현지 날짜

| 사용처 | 기준·규칙 | 보존 계약 |
|---|---|---|
| Home 공통 날짜·전체 캘린더 오늘/초기 월·신규 여행 초기 날짜 | Asia/Seoul. 한국 기준 표시 | 사용자가 선택한 날짜·탐색 월을 타이머로 덮어쓰지 않음 |
| 신규 한국 여행 | timeZoneID=Asia/Seoul | 생성 저장 단위에 포함 |
| 여행 상태·여행별 오늘·Home/Diary 오늘 쓰기 | 대상 여행 시간대 | 다른 여행/기기 시간대를 대입하지 않음 |
| Trip 상단 계획 추가 | 표시 날짜, 명시 호출 날짜 우선 | 저장 기록 날짜를 바꾸지 않음 |
| Learn 계획 추가 | 대상 여행 오늘이 기간 안이면 오늘, 밖이면 첫날 | 시간대 미확인 자동 추정 금지 |
| 작성 중 대상 여행 변경 | 선택 실제 날짜가 범위 안이면 유지; 아니면 새 대상 오늘/첫날 | 기존 입력·원래 초안 보존, 변경 안내 |
| 날짜 미지정 여행 열람 | 현지 오늘 또는 기존 첫 일정/첫날 대체 | Learn의 무조건 첫날 대체와 구분 |
| 미확인 여행 | 단순 열람은 미확인 표시, 직접 날짜/기존 초안 접근 가능 | 오늘 자동 진입 요청 때만 최초 1회 확인 |
| 시간대 확인 | 검증된 ID와 진행 초안 함께 저장 후 원래 요청 재개 | 취소/실패/대상 삭제는 이동 보류, 기존 날짜 재해석 없음 |
| 인사말·자동 낮/밤·학습/퀴즈/저장 시각 표시·백업 파일명 | 기기 기준 유지 | 원본 Instant는 변경하지 않음 |
| 이미 생성된 알림 | payload의 원래 여행·계획·현지 날짜 | 늦게 탭해도 기기의 오늘로 대체하지 않음 |

Clock은 Instant 하나를 공급하고 `localDate(at:zone:)`가 순수하게 계산한다. UTC 고정 계산용 Gregorian calendar와 명시한 TimeZone을 사용하며 `Calendar.current`로 저장 날짜를 재해석하지 않는다. 날짜 증가를 86,400초 덧셈으로 처리하지 않는다. invalid/nil zone은 명시적 미확인 결과다. DST로 존재하지 않거나 두 번 있는 시각은 예약 보류·다른 시각 선택 안내로 확정했다. 계획 저장은 유지하고 자동 보정하지 않는다.

## 8. 오프라인·알림·콘텐츠·다국어

**오프라인:** 앱 번들/검증된 다운로드 팩·사용자 DB·미디어 파일을 기본 원본으로 사용한다. 네트워크 없이 새 학습/퀴즈·여행 생성·두 일기·Book·이미지 출력·로컬 백업/복원이 가능해야 한다. iCloud 전용 사진/파일은 아직 로컬 사본이 없으면 오프라인 준비 완료로 표시하지 않는다. 신규 검색·콘텐츠 다운로드·외부 게시만 온라인이다. 개인 자료 자동 업로드·계정·지도·위치 추적을 추가하지 않는다.

**콘텐츠:** stable Sign/Kind/Question ID와 원문/번역/자산 버전을 분리한다. 검수 상태·권리·유일 정답·focus 정보를 manifest에서 검증한다. 팩 교체는 새 팩을 준비·검증한 뒤 활성화하며 중단 시 기존 정상 팩을 유지한다. 기존 학습 이력 ID는 콘텐츠 교체로 바꾸지 않는다. 음성은 검수한 한국어 발음 파일을 오프라인 재생하며 Typecast 나윤 방향을 유지하되 생성/권리/포함 시점은 OPEN-11에서 확정한다. 임시 TTS를 최종 음성으로 속이지 않는다.

**이전 온라인 경계 제안(API 연결 보류, v0.1.22에서 공급자 조건 검토만 재개 가능):** 검색은 공급자 목록 결과→사용자 선택→저장 가능한 이름/주소/출처/시점 snapshot의 흐름이다. 허용 필드·보관 권리·비용이 정해진 공급자 1개만 연결한다. 비밀이 필요한 경우 얇은 서버 중계로 분리하며 앱에 secret을 넣지 않는다. 콘텐츠 운영이 필요한 단계에는 Cloudflare Worker+D1/R2 한 서비스로 등록/검수/게시/비공개/신고 처리를 제안한다. 개인 학습/일기는 전송하지 않는다. 구 프로젝트의 개인 진도 서버·게스트 동기화 API를 승계하지 않는다.

**알림:** NotificationIntent는 kind, tripID, planID(방문만), localDate, localTime, timeZoneID, targetRevision을 담는다. 요청 ID는 대상의 안정 ID에서 만든다. 로컬 DB 저장과 OS 예약은 별도 시스템이므로 원자 성공을 가장하지 않는다. 계획 저장 성공 후 예약 오류는 ‘계획 저장됨/알림 미설정’으로 구분하고 재시도한다. 시작/활성화/편집/삭제/완료/연장/복원 시 저장 데이터와 OS 예약의 차이를 재조정한다. 이 용도만으로 범용 outbox 서버 동기화를 만들지 않는다. 시간 미정·삭제/완료 대상·과거 예약 제외, 빈 날 저녁 알림 유지, 수신만으로 화면 이동하지 않음, 탭 시 대상 검증·초안 보호를 지킨다. 예약 한도·실제 배너 시각·집중 모드·종료 상태는 실기기 검사 대상이다. 긴 여행의 무한 사전 예약이나 백그라운드 자동 실행을 보장하지 않는다.

**다국어:** UI는 String Catalog(.xcstrings), 콘텐츠는 `(ID, locale, sourceVersion, reviewStatus)` 리소스로 분리한다. en/ja/zh-Hans/zh-Hant 4개는 확정 목표이며 기본 기능의 UI·오류·알림·출력 문구와 콘텐츠가 검수된 범위만 제공한다. 후보 8개는 확장 가능한 registry에 두고 제공 완료로 표시하지 않는다. `ko` UI 선택은 제외하지만 한국어 원문·발음·사용자 글은 보존한다. 언어별 업무 분기/DB 열을 만들지 않는다. 필수 콘텐츠 번역 누락/구버전은 카드·문항 제외, UI 누락은 빌드 검사로 차단하고 예외적 실행 중 영어 fallback은 오류 기록한다. 조용한 영어 해설 대체는 금지한다. 언어 변경은 ID/진도/여행/일기를 그대로 두고 최신 Undo 만료 계약을 적용한다. 미완료 퀴즈 언어 변경은 폐기 확인 후 설정 저장 성공 때만 회차를 폐기한다. 취소·닫기·실패는 원래 회차 전체를 유지하고 실패 재시도를 제공한다. 기존 완료 이력·학습 진도는 보존한다.

사진 선택에는 PhotosPicker, 로컬 알림에는 UserNotifications, 번역 리소스에는 String Catalog를 사용하는 기술 제안이다. 각각 Apple의 [사진 선택 예제](https://developer.apple.com/documentation/photokit/bringing-photos-picker-to-your-swiftui-app), [로컬 알림 문서](https://developer.apple.com/documentation/usernotifications/scheduling-a-notification-locally-from-your-app), [String Catalog 문서](https://developer.apple.com/documentation/xcode/localizing-and-varying-text-with-a-string-catalog)를 참고했다. Core Data의 context queue 분리는 [백그라운드 작업 문서](https://developer.apple.com/documentation/coredata/nspersistentcontainer/performbackgroundtask(_:)-39sch)를 참고한다. 이번에는 SDK 빌드로 호환성을 검사하지 않았다.

## 9. 화면과 Book 출력

Home는 읽기 모델로 학습/여행/기록 요약과 진입을 제공한다. Learn·Quiz는 독립, Trip은 캘린더→하루 전체→분할 상세, Diary는 여행·기록 날짜로 두 종류와 삭제 기록을 조회한다. Book은 완료 여행의 기록에서 파생한다. 여섯 기능을 여섯 탭으로 강제하지 않으며 HTML의 정보 구조를 따른다.

Book 원본은 DayDiary/VisitDiary/Media다. 계획 배열을 소스로 사용하지 않는다. 빈 일정의 하루 일기, 삭제 출처, 글만/사진만/긴 글/여러 사진을 빠짐없이 페이지 구성에 넣는다. 페이지 구성 규칙은 순수하게 시험하고 실제 글꼴/줄바꿈/사진 방향을 적용하는 렌더러는 UI 어댑터에서 시험한다. 렌더러를 화면과 출력에 공유해 미리보기와 파일 차이를 줄인다. 메모리 보호를 위해 모든 원본 사진을 한꺼번에 디코드하지 않고 페이지 단위 생성·썸네일을 사용한다.

**문구→UI 구성요소 (UX-04/05, 2026-11-07 · 시각 표현 승인 대기):** 화면 문장을 대신하는 공통 뷰는 StepTrack(시작 단계), Meter(학습·페이지 진행), Badge(짧은 성질 표시), StatusChip(요약 값), IconLine(아이콘+짧은 라벨), EmptyState, ErrorBanner, Toast로 둔다. 각 뷰는 원래 문장을 접근성 라벨로 갖고(`accessibilityElement(children: .combine)` 또는 명시 label), 장식 아이콘은 접근성에서 숨긴다. 표시 값은 기존 읽기 모델에서 파생하며 저장 필드·도메인 모델·백업 형식을 추가하지 않는다. 진행·넘침 표시는 화면 상태(스크롤 위치)만 읽는다. 승인 전 SwiftUI 변경은 하지 않는다.

그림책 원본 디자인 및 Instagram 전용 디자인, 스토리·피드 출력은 최종 확정 범위다. 기록 현지 날짜순→하루→방문, 방문 원래 계획 생성순(삭제 후 보존), 사진 순서/긴 내용 연속 페이지·여행명/기간 표지·빈 기록 안내는 확정이다. 기존 삭제 문맥의 생성순은 optional로 읽고 새 삭제에는 VisitPlan.sequence를 함께 저장한다. 최종 정렬은 기록 날짜순→하루→생성순 확인 방문→미확인 방문의 기존 저장 배열순이다. 순번 없는 기록은 ‘원래 순서 미확인’을 표시하고 값을 추정하지 않는다. 예정 시각순 제안은 폐기했다. 원본1080×1440, 스토리1080×1920, 피드1080×1350 페이지별 PNG는 확정이다. 화면 미리보기와 파일은 동일 렌더러/페이지로 만든다. 출력 프리뷰에서 포함 항목을 확인하며 사진/본문/가게명 기본 포함 및 각각 제외, 주소 기본 제외/명시 선택만 포함, 계획 메모는 별도 승인 전 제외가 확정이다. 공유 직전에 실제 포함 항목을 다시 확인받는다. 파일을 검증한 뒤 시스템 공유/저장하고 취소·실패는 원본을 바꾸지 않는다. 이미 내보낸 파일은 생성 시점의 결과다. 자동 게시·로그인·영상·PDF·AI 일기 생성은 추가하지 않는다.

## 10. 백업·전체 교체·복구

**확정:** 별도 검증 후 전체 교체, 기존 데이터 복구 사본 보존. 자동 병합·충돌 덮어쓰기는 제공하지 않는다. 복구 사본을 확보하지 못하면 교체를 시작하지 않는다. 사용자가 가져오기 파일을 선택한 행위와 실제 교체 승인은 구분하며 데이터 영향 미리보기 뒤 명시적으로 실행한다.

**기술 제안:** 버전 있는 manifest+정규화 데이터+실제 미디어 파일 묶음. 파일 형식/압축 구현은 지원 OS·암호화 정책을 정한 뒤 표준/검증된 수단 하나를 선택한다. 자체 암호 알고리즘이나 브라우저 localStorage 형식을 네이티브 원본으로 사용하지 않는다. live SQLite 파일만 복사하지 않고 일관된 논리 snapshot을 내보내며 사진의 존재/길이/hash·연결 ID·미확인 시간대·초안 원래 날짜를 검증한다.

```mermaid
stateDiagram-v2
    Idle --> Staging: 백업 파일 선택
    Staging --> Validated: 형식 파일 참조 검사
    Staging --> Failed: 손상 공간 부족 취소
    Validated --> Preview: 교체 영향 표시
    Preview --> Idle: 취소
    Preview --> RecoveryCopy: 사용자 교체 실행
    RecoveryCopy --> Failed: 기존 복구 사본 검증 실패
    RecoveryCopy --> Switching: 검증된 복구 사본 확보
    Switching --> ActiveNew: 새 저장소 활성화
    Switching --> RecoverOld: 활성화 실패 또는 중단
    ActiveNew --> Reconcile: 새 저장소 재조회 후 알림 재조정
    RecoverOld --> Idle: 이전 저장소 재개
```

DB와 파일 디렉터리를 묶은 새 세대를 별도 준비한다. 짧은 교체 구간에는 편집·신규 작업을 정지하고 context를 닫은 뒤, 동일 볼륨의 활성 세대 포인터를 원자 교체하는 방식을 제안한다. 시작 시 포인터/세대의 검증 결과로 새 세대 또는 이전 검증 세대를 선택하며 반쪽씩 섞지 않는다. 이 복잡성은 DB+사진 교체의 실패 복구에 필요한 범위로 제한하고 평상시 저장에 세대를 매번 복제하지 않는다. 마지막 순간의 변경이 빠지지 않도록 복구 snapshot은 쓰기 정지 후 얻는다.

교체 후 두 일기·첨부·삭제 출처·학습 진도·완료 퀴즈·설정·시간대·초안 재조회가 성공해야 완료 처리한다. OS 권한은 가져오지 않고 기기 현재 상태를 확인한다. 과거/삭제 계획 알림을 재생성하지 않는다. 취소는 commit 전까지 기존 데이터 불변; commit 이후에는 도중 취소 대신 복구 사본으로 돌아가는 명시 경로다. 시작 전후·포인터 교체 직전/직후·알림 갱신 중 종료를 시험한다.

복구 사본에는 민감한 일기/사진이 들어간다. 비공개 위치·파일 보호·자동 삭제 없는 보존은 D81~D85 사용자 결정으로 확정됐다. 수동 정리 UI는 별도 승인 전 추가하지 않는다. 암호화·암호 분실·콘텐츠 실파일 포함/재배포는 미정이며 외부 UI는 보류한다. 디스크 공간이 부족해 두 저장소를 유지할 수 없으면 실패 안내하고 원본을 유지한다. 자료량을 확인하지 않고 ‘항상 2배면 충분’이라고 보장하지 않는다.

## 11. TDD·실패·회귀 검증 설계

각 1MD 작업은 관련 요구의 실패 시험→최소 규칙/어댑터→화면 연결→같은 시험 통과→작은 정리 순서다. 테스트 후 구현을 맞추는 형식적 작업이나 화면 문구 유무만의 성공 판정은 금지한다.

| 층 | 도구 제안 | 핵심 시험 |
|---|---|---|
| Core 순수 규칙 | Swift Testing | 학습/Undo/퀴즈, 날짜·시간대, 대상 선택, 보존 관계, 페이지 구성 |
| 유스케이스 | Fake 저장·시각·난수·미디어/알림 | write 실패, 중복 입력, revision 경합, 늦은 콜백, 재시도 |
| 영속 어댑터 | 임시 실제 SQLite 및 파일 디렉터리 | restart, unique/FK, DB와 파일 중간 실패, 강제 종료, 복원 전후 checksum |
| 화면 Store | 주입된 의존성 | 저장 성공 전 진행 금지, 대상 변경, 초안·선택 ID, 권한 거절 |
| UI | 격리 app container의 XCUITest | 핵심 경로, 터치 취소, 목록/날짜 충돌, 큰 글자·언어·접근성 |
| 실기기 | 실제 지원 iPhone에서 수동+자동 근거 | OS 알림·Photos/iCloud·VoiceOver·offline cold start·공간/메모리·공유 |

기존 HTML P1 45개, P2 17개, 기본 날짜 25개, 시간대 21개, 공통 날짜 24개의 **행동 계약**을 Swift 시험으로 옮긴다. 브라우저 32개와 시간 행렬 7개도 네이티브 동등 시나리오에 매핑하되 개수 복제 자체를 목표로 하지 않는다. HTML의 승인되지 않은 기대값은 정책으로 채택하지 않는다. AC-01~49 연결은 계획서 부록에 둔다. AC-31의 v3→v4 사본 변환은 HTML 버전 이행 요구로 남기고 네이티브 자동 이전 기능으로 확대하지 않는다.

시간 시험은 고정 Instant·기기 시간대·여행 시간대·저장소 초기값을 기록한다. 한국 자정 전후·월말/연말/윤일, LA 전날 및 DST 전후, 기기 시간 역행, 자정 중 편집·미확인 여행을 포함한다. 정오 시험만으로 안전하다고 하지 않는다.

터치 시험은 초기 예약 작업 종료·레이아웃 안정·실제 scroll 위치·인식기 시작 상태를 먼저 확인한다. 준비 오류와 앱 전이 오류를 분리한다. 고정 sleep을 늘려 통과시키지 않는다. 취소 후 다음 제스처, 단독/전체 순차/병렬 시험 자원 격리 및 지연 주입 결과를 남긴다. 실패 후 재실행 통과는 첫 실패와 함께 보존한다.

오프라인 시험은 준비된 팩을 가진 상태의 비행기 모드 cold start와, 미준비 파일의 오프라인 실패를 나눠 검사한다. 알려진 저장 실패 주입 외 실제 파일/DB 쓰기 실패·프로세스 종료를 시험한다. 일반 제품에 실패 주입/가상 날짜 메뉴를 노출하지 않는다. 사용자 자료는 fixture로 복사하지 않고 합성 자료만 사용한다.


### 2026-11-03 사용자 확정: 개발 검증과 최종 실기기 인수 분리

개발 중 기본 검증은 TDD, 실제 임시 SQLite/파일 저장소 시험, 격리 시뮬레이터 UI, 관련 회귀 및 코드 리뷰다. 검증된 변경만 작업 단위로 커밋한다. 실기기 전체 시험은 매 기능·묶음의 커밋이나 다음 승인 작업 진행 조건이 아니다. 충족된 선행 조건으로 가능한 기존 승인 범위의 작업은 계속하며 승인 범위는 확대하지 않는다.

실기기 종합 검증은 전체 기능 연결 후 최종 인수(D108~D110)에서 수행한다. 중간 실기기 확인이 꼭 필요하면 기기 고유 위험 또는 기존 실패를 근거로 이유와 최소 시험 범위를 먼저 제시한다. D02의 최초 설치·실행 요구와 SRS 최종 실기기 시연/AC 요구는 유지한다.

진행 중 시험을 강제로 중단하거나 처음부터 다시 실행하지 않고 결과와 초기 실패 기록을 보존한다. 잠금·연결 문제는 해당 실기기 시험만 대기로 남긴다. 실패는 준비/대기 문제, 앱 결함, 미확인 원인으로 나눠 근거를 남기며 필요한 수정과 해당 항목 재검증을 수행한다. 시뮬레이터 통과는 실기기 실패를 상쇄하지 않는다.

상태는 **구현 완료 / 자동·시뮬레이터 검증 완료 / 실기기 검증 대기 / 확인된 결함**을 각각 기록한다. 일부 검증 완료를 최종 인수 완료로 표시하지 않으며, 확인된 결함과 영향받는 선행 조건은 해결 전까지 열린 상태로 유지한다. 기존 E 수동 대기와 초기 실패 이력도 유지한다.

## 12. 주요 위험과 구현 영향

| 우선순위 | 위험 | 최소 대응·완료 증거 |
|---|---|---|
| P1 | DB 저장 성공과 사진 파일 준비의 불일치 | 파일 준비→참조 commit, 단계별 실패/재실행, 원본 checksum 유지 |
| P1 | 전체 교체 중 중단·복구 사본 손상 | 별도 세대 검증·쓰기 정지·이전 세대 보존·시작 복구 시험 |
| P1 | 날짜/시간대 확인이 저장 기록을 이동 | LocalDate와 Instant 분리, P-06/10~16 및 AC-42~49 행렬 |
| P1 | 비동기 결과가 다른 초안/여행에 적용 | 원래 대상+token+revision, 이동 보류·늦은 응답 시험 |
| P1 | HTML 시연 정책을 확정 기능으로 오인 | §2 근거표·§13 결정 게이트·최신 승인 로그 대조 |
| P2 | 알림 예약과 실제 표시/삭제 시점의 차이 | 안정 payload·대상 재검증·예약 재조정·실기기 증거 |
| P2 | 긴 글/사진·4로케일 Book 출력 누락·메모리 | 페이지 단위 렌더·누락 대조·실기기 메모리 측정 |
| P2 | 검수·사진 권리·검색 저장 권리 부족 | 제공 언어/콘텐츠 차단, 승인된 자산/공급자 확보 후 공개 |
| P2 | 1인 공수의 외부 검수/정책 대기 누락 | 구현 공수·준비 공수·대기 구분, 막힌 작업을 완료 처리하지 않음 |

## 13. 결정 질문과 구현 게이트

답변 없는 항목은 권장안을 채택한 것으로 간주하지 않는다. 다음 항목은 설계 작성 자체를 막지 않지만 연결된 작업의 최종 인수를 막는다. 질문 답변은 계획서 결정 로그에도 반영한다.

| 게이트 | 질문·권장안 | 영향/결정 시점 |
|---|---|---|
| G-01 | **최소 iOS 17 이상 확정.** D02는 실제 iPhone 설치·실행 전 완료 처리 금지. 시뮬레이터는 중간 검사이며 로그인·기기 승인은 사용자 직접 수행 | D02 기기/서명 확인 및 실제 실행, D108 전체 인수 |
| G-02 | **과거 간격 반복 수치 채택 이력. 새 회차는 v0.1.22 기본 분류로 대체.** §1의 10회/5+5/3회 뒤/2노출/1·3·7·14 적용. v0.1.8에서 24시간 단위·역행 시 보존/새 평가 허용/안내·다음 세션 즉시 후보 확정. 효과 검증과는 구분 | D12 수치 승인 대기 없음 |
| G-03 | 확정: 여행 날짜별 하루 1개·원래 계획별 방문 1개 계속 편집 | D50 unique 제약/UX |
| G-04 | 확정: 완료 유지+일기/사진 편집 및 누락 일기 신규 작성+Book 열기/출력 시 최신 저장 기록. 기존 출력 불변. 재개·기간 축소 보류, 연장은 미완료 여행만 | D60/D75 |
| G-05 | 백업 암호화·팩 범위·복구 사본 보존? 전체 교체는 확정. 필수 개인 기록/사진/초안 포함, 교체 전 복구 사본 검증은 필수. 비공개 보호/자동 삭제 없는 보존은 확정, 정리 UI 제외. 암호화·콘텐츠 실파일 포함은 미정 | D78~85 내부 완료/외부 UI 보류. 암호화 선택 후 공수 재산정 |
| G-06 | 검색 공급자·허용 저장 필드·비용? 공급자 1개, 한국 목록 검색, 수동 입력 병행 권장 | 공급자 조건 검토만 재개 가능, API 연결 보류. 오프라인 스티커의 선행 조건 아님 |
| G-07 | 콘텐츠/신고 서버 범위·음성 생성 권리·공개 묶음 수량·검수 담당? 개인 데이터 없는 최소 콘텐츠 운영안 권장 | D04/D91~103. 실제 콘텐츠 제작 공수 별도 |
| G-08 | 같은 여행 기간 안 예정일 편집·시간순/동일 시각 생성순/미정 별도 생성순은 확정. 기간 축소·다른 여행 이동·기간 밖 변경·전체 여행/하루/일기 삭제·독립 하루 편입·수동 정렬은 보류 | P-05/08, OPEN-07/12/13. 안정 계획 ID·기록 날짜·사진 보존 |
| G-09 | 날짜/하루→방문/생성순·사진 순서·연속 페이지·표지 확정. 과거 순번 미확인은 확인 방문 뒤 저장 배열순/상태 표시. 원본1080×1440·스토리1080×1920·피드1080×1350 PNG, 사진/글/가게 기본 포함·주소 명시 선택·계획 메모 제외 확정. 샘플/언어 검수는 별도 | D72~74, OPEN-10 |
| G-10 | DST 불가/중복 시각 예약 보류·안내, 미확인 시간대 예약 보류·기존 오늘 진입 확인 경로 유지로 확정. 앱 공통 설정·최초 꺼짐·저녁 시각 직접 선택 확정. 미완료 퀴즈 언어 적용은 종료 확인→설정 저장 성공→현재 회차 폐기로 확정 | D19/D27/D63. 현지 날짜 원칙은 변경 없음 |
| G-11 | 풍경 자동/수동 선택·제스처 수치·마지막 날 추가 푸시? 삭제 출처 최소 문맥/구분 표시는 확정. HTML 표현을 시제품 출발점으로 검토, 새 추가 푸시는 보류 권장 | D10/D44/D56/D68. 확정 방향·인앱 안내는 유지 |
| G-12 | CF-01 교수님 요구와 뜻 공개 후 자기평가 충돌은? 기존 승인 흐름 유지, 과제 충족으로 단정하지 않음 | 발표 인수 전 별도 확인 |

기존 HTML/구 앱→네이티브 사용자 자료 이관은 별도 결정이다. 이번 계획에 자동 이관 기능을 몰래 넣지 않는다. 필요하면 원본 불변·ID 매핑·미리보기·중복/재시도·실사진 존재 검증을 별도 산정한다.

## 14. SRS 반영 대상 및 문서 검토

- B-06/OPEN-03: 최신 사용자 결정에 따라 ‘별도 검증 후 전체 교체, 기존 데이터 복구 사본 보존’으로 수정할 대상. 병합 미정 문구는 이제 설계의 실행 정책이 아니다. 암호화/팩/보관 정책 미정은 유지.
- B-04~05, AC-16~17/29: 복구 사본 실패 시 중단·교체 전후 중단 복구·전체 교체 이후 데이터 대조·복구 경로를 구체화할 대상.
- §5.1 ‘복습 수치 제안’과 AC-02: 이번 사용자 채택으로 해당 수치를 확정으로 표기할 대상. 임계값·효과 검증·due 시점 세부까지 함께 확정하지 않음.
- §7/8: 이 문서는 구현 선택을 보완하며 기존 일기 관계·ID·날짜·다국어 정책을 변경하지 않는다. SRS 요구 ID 재번호 부여 없음.
- 추후 추가 답변은 확정 결정 로그에만 우선 기록하고 관련 SRS 갱신 대상과 구분한다. 미답변 게이트를 코드나 문서의 ‘확정’으로 바꾸지 않는다.

최초 설계 작성 단계에서는 소스/명세 정적 대조와 문서의 참조·요구사항 연결·공수 연속성·기존 파일 보존을 확인한다. 앱/HTML 자동 시험·실기기·백업 복원 실행 결과는 만들지 않는다. 이 설계 자체는 코드의 안전성이나 출시 완료 증거가 아니다.

문서 검사 결과: 요구 ID 90개와 AC-01~49의 계획 연결 누락 없음, D01~D110 중복/누락 없음, 기존 파일 586개의 시작 시점 hash와 비교해 변경 없음. 새 산출물은 이 문서와 구현 계획서 두 개다. 로컬 링크·코드 블록·공백을 검사했으며 Mermaid의 별도 렌더러 실행은 하지 않았다. 일기 개수는 2026-11-03 사용자 답변으로 확정됐다. 완료 후 일기/사진 편집과 Book 열기/출력 시 최신 기록 반영도 2026-11-03 확정됐다.

### D39 정책 확정 (2026-11-02)

동일 여행 기간 내 예정일 편집만 허용하며 안정 계획 ID와 기존 기록 날짜·사진은 유지한다. 시간순/동일 시각 생성순/미정 별도 생성순은 표시용 정렬이다. 다른 여행 이동·기간 밖 예정일·여행 기간 축소·수동 정렬은 이번 범위 밖이다.


D30~D40 저장 구현은 D06의 원자 snapshot 저장과 D29 TripCatalog를 재사용한다. PlanBook은 별도 travel key에, 편집 초안은 기존 draft key에 보관하며 두 변경을 하나의 commit으로 저장한다. 개념 ERD의 scheduledDayID는 이 단계에서 `(tripID, input.date)`로 유일한 TripDay를 찾는다. 변경 시 같은 여행의 기간 포함 여부를 검증한다. 가게 직접 입력은 PlanInput의 이름·주소 snapshot이며 실제 검색 공급자 연결은 D86 이후다. 생성 순번은 불변이며 정렬은 읽기 시 계산한다. 기존 일기/사진 저장을 방문 계획의 자식 배열로 옮기지 않는다.

초안은 원래 대상·출처 간판·입력 중 시간 문자열까지 보존한다. 새 계획의 대상 변경은 원래 초안을 먼저 저장한 뒤 새 초안을 만들며, 기존 계획 편집은 안정 계획 ID를 유지한다. 편집 시작 당시 계획 snapshot과 현재 저장본이 다르면 조용히 덮어쓰지 않는다. 저장 실패 후보와 작업 ID는 재시도 동안 유지하고, 저장 성공 응답 전에는 완료 표시하지 않는다. 다국어 간판 종류 이름은 locale/원문 버전/검수 여부를 콘텐츠 계약에서 확인한다.

## D78 백업 계약 — 2026-11-04 확정 범위

`BackupManifest`는 Foundation 전용 값 타입이며 DB·UI·파일 쓰기를 호출하지 않는다. formatVersion=1, 백업 UUID, 생성 시각, 데이터 파일 목록, 개인 미디어 목록, 콘텐츠 ID/버전 참조를 인코딩한다. 제품 저장 모델이나 기존 ID를 바꾸지 않는다. 상세 파일/ID 규칙과 D79/80 경계는 `docs/D78-BACKUP-CONTRACT.md`를 따른다.

B-02 나머지 범위를 사용자 확정으로 승격했다. D70 생성순·legacy 배열순·미확인 상태를 그대로 보존한다. 개인 사진은 필수, 콘텐츠 팩 실파일 포함·암호화·복구 사본 보관 기간은 미정이다. 콘텐츠 참조만으로 오프라인 가능을 선언하지 않는다. G-05에서 개인 기록 범위 결정은 해소됐고 나머지 정책은 유지한다. Liquid Glass 본격 적용은 전체 기능 연결 이후이며 이번 범위 밖이다.

## D79 내부 패키지 생성 — 2026-11-04

Core의 BackupSnapshotSource는 전체 StoredSnapshot을 한 committed generation으로 수집한다. CoreDataSnapshotStore는 독립 reader context에 current query generation을 고정하고 한 fetch로 읽는다. 기존 writer context의 generation을 바꾸지 않는다. BackupSnapshot은 처리 중 사진 초안을 거부하며 BackupPayload는 현재 저장 schema/ID만 매핑한다. 알 수 없는 레코드는 무시하지 않고 실패한다.

LocalBackupPackages는 AppCompositionRoot가 제공하는 Application Support/KoreanSignsTravel/InternalBackups에서만 사용한다(격리 시험은 별도 임시 저장소). 폴더0700/파일0600, iOS complete 파일 보호, OS 백업 제외 속성을 적용한다. 새 .partial-UUID 폴더에 복사하고 크기/해시/목록·참조를 검증한 뒤 마지막 저장 데이터 비교 성공 후 UUID.kstbackup으로 같은 파일시스템에서 이동한다. 변경 감지·누락·해시 불일치·쓰기 실패·취소는 내부 생성 실패다. 기존 정상 패키지나 원본 사진을 덮어쓰지 않는다.

발행된 패키지는 수집 시점의 불변 데이터이며 최종 비교 이후 새 편집은 다음 백업 대상이다. 미래 편집까지 잠그는 장시간 전체 앱 잠금은 추가하지 않는다. 시작 시 이전 .partial 작업 잔여물만 정리하며, 정리 실패는 백업 오류로 보존하고 일반 앱 시작을 막지 않는다. 준비 메서드는 실패 시 재시도할 수 있으나 자동 공유/자동 대량 재시도는 없다. 동일 root의 exporter는 composition에서 하나만 소유한다.

사용자 확정대로 내부 성공과 사용자용 완료를 구분한다. 공유/파일 앱 UI·암호화 포맷·외부 복원 검증기는 연결하지 않는다. 상태/본문/사진 내용 로그를 추가하지 않는다. D80 이후는 별도 승인 대상이다. 상세 데이터 파일 형식/제약/검증은 docs/D79-INTERNAL-BACKUP.md를 따른다.

## D80 격리 입력 검증 — 2026-11-04

SRS v0.1.18의 사용자 확정 임시 안전 상한을 적용한다: 전체 1 GiB, 사진 파일 64 MiB, JSON 파일 32 MiB, manifest 2 MiB, 사진 10,000개, 레코드 100,000개, JSON 64단계. 이는 실기기 최대 지원 규모/성능 보장이 아니며 대용량 검증 후 조정한다.

Core의 BackupValidation은 파일 시스템 없이 기존 domain decoder와 BackupPayload를 재사용한다. 고정 저장 키·종류·중복 ID·버전·초안 인덱스·사진 목록·여행 소유권·살아 있는 계획과 삭제 출처 충돌을 검증한다. 삭제 출처 투영/설정 locale은 canonical snapshot과 대조한다. 날짜 변경으로 일기 날짜를 바꾸지 않으며 연결 없는 방문 일기와 원래 배열순/미확인 생성순은 보존한다.

Infrastructure의 LocalBackupValidator는 생성자로 비공개 작업 root를 주입받는다. 입력은 읽기 전용 디렉터리 핸들로 고정하고 openat/O_NOFOLLOW로 하위 파일을 연다. 예상 이름 외 항목·심볼릭 링크·하드 링크·특수 파일을 거부한다. 선언 합계와 실제 파일 metadata를 먼저 점검하고, 작업별 비공개 사본에 복사/해시/본문 검증을 수행한다. Core는 Foundation만 사용하며 저장 DB 포트는 검증기에 전달하지 않는다. 성공 결과는 ValidatedBackupPackage로 반환하고 기존 저장소와 사용자 UI는 연결하지 않는다.

작업 파일은 0600, 디렉터리는 0700, iOS Complete 보호 및 OS 백업 제외를 적용한다. 실패/취소는 자신의 partial만 정리한다. 프로세스 중단 잔여물은 recoverInterrupted에서 전용 partial 이름만 정리하며 정상 입력/성공 사본은 지우지 않는다. 성공 사본의 보관·소비/삭제 연결은 D81 이후 별도 범위다. 검증 영수증은 그 시점의 검증 결과이며 후속 적용 시 파일 변조 방어를 생략할 근거가 아니다.

형식 v1 디렉터리만 지원한다. ZIP·암호화·외부 공유·실제 복원은 추가하지 않는다. D79/D78의 과거 범위 표기는 당시 이력으로 보존한다. 상세 시험/제약은 docs/D80-ISOLATED-VALIDATION.md를 따른다.

## D81~D85 승인 범위 보완 — 2026-11-05

복구 사본은 비공개 영역에 자동 삭제 없이 보존, 공간 부족 시 기존 사본을 지우지 않고 중단한다. 정리 UI는 추가하지 않는다. D81 영향 미리보기/명시 확인 → 쓰기 정지 후 사본 생성·D80 검증 → D82 새 DB/미디어 세대 교체 → D83 중단/이전 사본 복구 → D84 전수 대조 → D85 현재 기기 권한·미래 알림 재조정 순서다. 외부 파일/공유 UI와 백업 암호화는 보류하고 내부 성공을 사용자용 외부 백업 완료로 표시하지 않는다. 실제 사용자 저장소는 교체하지 않으며 시험은 격리 저장소에서 수행한다. D86 이후·디자인 변경은 범위 밖이다. 이전 v0.1.18 문서는 docs/history/v0.1.18에 보존했다.

D81~D85 구현 연결: `LocalRestoreStore`는 기존 SnapshotStore/MediaFiles 포트에 세대 고정 client를 제공하며, 전수 검증된 새 세대 포인터만 발행한다. 중단 journal의 snapshot 해시와 사진을 검증한 후 이전/새 정상 세대 하나를 선택한다. 콘텐츠 참조 및 알림 재시도 표식은 새 세대에 보존하고 현재 OS 권한·현재 시각으로 기존 알림 유스케이스를 재사용한다. 앱은 교체 후 repository/세션을 재생성한다. 복구 사본/이전 세대 자동 삭제는 하지 않고 폐기 가능한 검사용 중간 복사본만 시작 시 정리한다. 상세 근거·제한은 `docs/D81-D85-PRIVATE-RESTORE.md`를 따른다.

## 오프라인 스티커 전환의 구현·검증 경계

기존 PlanInput.kindID/storeName/address와 계획·초안 저장을 재사용하는 방향이다. 스티커 자산/종류 연결의 구체 계약은 디자인 승인 전 미정이며 자유 배치·새 분류·Book 장식·새 기록 유형을 추가하지 않는다. 기존 UML/ERD의 두 일기와 계획 연결을 유지한다. Trip·Diary 화면 통합은 승인 전 제안이며 기록 날짜나 계획 ID를 변경하는 이유가 아니다. 개발 중 TDD·관련 회귀·코드 리뷰와 각 단계 데이터 손실/기능 회귀 점검을 유지한다. 전체 SOLID·아키텍처·성능 종합 점검은 완성 후 수행하되 이미 발견한 결함을 그때까지 미루지 않는다. 교수님 방식의 세부 원문 준수 여부를 새로 검증했다고 주장하지 않는다.

## v0.1.22 구현 설계 변경 — 승인 정책, 코드 미변경

정책 단일 기준은 [규범 부록](docs/UI-UX-POLICY-v0.1.22.md)이다. 기존 §5/6의 ERD/UML은 구현 이력이며 아래 목표 상태를 추가 적용한다. 새 프레임워크·별도 서비스·모드 선택 UI는 만들지 않는다. Core 순수 정책/유스케이스·기존 SnapshotStore/Media 포트·생성자 주입을 재사용한다.

### Learn 저장·전환

- 현재 LearningDocument 검증은 ReviewRules로 이벤트를 재생한다. 이 기존 계산을 교체하지 않고 과거 형식/정책의 검증으로 보존한다. 새 기본 분류의 큐/검증은 저장된 정책 버전으로 분기한다.
- 정책 버전 없는 알려진 구형 형식만 legacy로 해석한다. 모르는 버전을 default로 통과시키지 않는다. 기존 이벤트/기한 원본은 보존하고 마지막 비취소 평가 순번으로 새 분류 상태를 도출한다. 새/구형 혼합 기록의 검증 경계를 명시한다.
- 진행 구형 회차의 queue/ratings/revealed/undo는 그대로 유지한다. 종료 뒤 새 회차부터 basic. 기본 앱/Glass 이름이나 과거 조회값으로 분기하지 않는다. 구형 백업 복원도 동일 정책.
- 새 회차는 평가 ID 중복 없음, 평가 완료 ID와 남은 큐가 겹치지 않음, 선정 장수≤10을 보장한다. 세 집계는 저장 스냅샷에서 계산하고 별도 증가 카운터를 저장하지 않는다. Undo/재시도/실패는 동일 원자적 저장 경로 사용.
- X는 view 이탈로 처리하되 엔진 저장/재시도 생명주기를 끊지 않는다. 프로세스 중단 뒤에도 미완료 저장 상태를 성공으로 오표시하지 않는다. 실제 복구 프로토콜은 V22-L/M 실패 시험으로 입증한다.

### 계획·휴지통·일기 관계의 최소 확장

기존 VisitPlan, PlanBook, DiaryBook, DeletedPlanSource, MediaReference를 재사용한다. 복원용 전체 계획과 일기의 최소 출처는 다른 목적이다. 전자는 주소/메모/대표사진을 포함할 수 있으나 후자·공유물로 자동 복사하지 않는다. 아래 이름은 논리 역할이며 새 Swift 타입·DB 테이블 추가를 확정하는 것이 아니다.

```mermaid
stateDiagram-v2
    [*] --> Active
    Active --> Trash: 일반 삭제 / 원자적 이동
    Trash --> Active: 원래 여행과 날짜 유효 / 개별 복원
    Trash --> Trash: 복원 불가 / 사유 안내
    Trash --> PurgePending: 명시 확인 / 복원용 계획 제거와 정리 대상 기록
    PurgePending --> PurgePending: 공유 참조 또는 정리 실패 / 안전한 보류·재시도
    PurgePending --> Purged: 삭제 가능한 전용 파일 정리 확인
```

Purged는 복원 가능한 계획이 없다는 뜻이며 일기·과거 사본까지 소멸했다는 뜻이 아니다. 공유 참조 파일은 제거하지 않고 참조 해제를 완료로 구분한다. 전용 파일 정리 실패를 완전 제거 성공으로 표시하지 않는다. 과거 복원불가 삭제 출처는 전체 계획을 재구성하지 않는다.

```mermaid
flowchart LR
    A[활성 계획 또는 복원 가능한 휴지통 계획] -->|별도 대표 사진 참조| M[앱 소유 미디어]
    D[방문 일기: ID·기록 날짜 유지] -->|첨부 참조| M
    D --> C[최소 계획 문맥·생성순 또는 순서 미확인]
    H[하루 일기: 여행·현지 날짜] -->|첨부 참조| M
    B[Book 입력] --> D
    B --> H
    T[완전 삭제] -->|복원용 계획 제거 / 일기 보존| C
```

- 활성/휴지통에 같은 계획 ID가 중복되면 거부. 현재 백업의 active/deleted 상호배타 조건을 새 휴지통 상태와 맞게 명시적으로 갱신한다. 복원은 같은 ID·생성순을 사용하며 일기 날짜를 변경하지 않는다.
- 계획·휴지통·삭제출처·관련 초안의 전이는 기존 다중 SnapshotMutation 원자적 commit을 재사용한다. stale revision/같은 operationID 재시도·완료 직전 종료를 시험한다. 진행 중 사진/초안과 충돌하면 먼저 안전하게 보류·복구하고 저장한 일기/사진을 버리지 않는다.
- 완전 삭제 뒤에도 일기를 이해하는 최소 D-05 출처와 정렬 정보를 유지한다. 과거 생성순을 추정하지 않는다. 일기는 활성 계획 존재에 종속되지 않고 여행/기록 날짜로 조회한다.
- 신규 삭제부터 복원 가능한 전체 데이터를 보존한다. 과거 최소 출처만 있는 기록은 복원 불가로 읽고 변조하지 않는다.
- 복원 대상 여행이 없거나 날짜가 기간 밖이면 휴지통 유지·이유 안내. 완료 여행도 원래 일정으로 복원하며 completedAt 유지, 방문 알림 없음. 미완료 여행은 기존 NotificationSchedule 조건으로 미래 예약만 재조정한다. 저장 완료와 OS 알림 성공은 분리하여 재시도 가능하게 한다.

### 파일·백업 실패 복구

- 대표 사진: 준비/검증된 파일→참조 원자 저장→교체 확정. 이전 파일 선삭제 금지. MediaReference의 경로·크기·해시 검증을 재사용하며 iPhone 사진 앱 자산은 읽기 출처이지 삭제 대상이 아니다.
- 완전 삭제: DB의 복원용 데이터 제거·정리 대상을 먼저 안전하게 기록하고, 삭제 직전 현재 참조를 다시 검사하여 앱 소유 전용 파일만 정리한다. 동시 사진 첨부/백업/복원과 경쟁하지 않도록 기존 쓰기 조정 경계를 재사용한다. orphan 자동 대량 청소는 추가하지 않는다.
- 다른 계획·일기·휴지통·초안이 참조하면 파일을 삭제하지 않는다. 내부 복구 사본·과거 외부 백업은 자동 변경하지 않는다. 그 안의 사본 잔존과 복원 시 재등장을 사용자에게 알린다.
- 새 백업의 대표 사진/휴지통/정책 버전·Undo·초안·최소 출처를 빠짐없이 검증한다. 저장/정리가 진행 중인 경우 기존 동일 시점 수집 정책에 따라 대기 또는 명시 실패시키고 불완전 백업 완료 금지.
- 이전 형식은 구형 검증 후 읽고 격리 영역에서 새 표현으로 변환한다. 원본 보존·반복 실행 동일 결과·중단 복구·새 형식 미지원 명시 거부가 필수다. 새 필드만 추가하고 기존 strict decoder/백업 정규화 검사를 우회하지 않는다.

### 화면·출력 경계

Q11의 두 확대는 화면 상태이며 평가/회차 저장 데이터를 변경하지 않는다. 롱프레스 해제/시스템 취소/앱 비활성화와 정답 탭을 분리한다. focus 좌표와 집중 상태는 확대에 유지하고 기존 퀴즈 유스케이스를 변경하지 않는다.

Recap은 열거나 출력할 때 최신 기록을 읽는다(추가 답변 ①). 완료 여행 복원·일기 수정에도 적용하며 기존 출력은 불변. 새 재생성 버튼/백그라운드 출력/영구 Book 스냅샷 모델을 추가하지 않는다. 앱 스크랩북·Instagram 매거진은 같은 기록을 서로 다른 표현으로 출력하되 긴 글·사진 누락, 개인정보 제외, 삭제 출처·생성순을 보존한다.

### 새 설계의 검증 범위

V22-L/M/Q/P/T/N/B/R/A를 구현 계획의 순서대로 적용한다. 기존 SRS 요구와 코드의 실제 차이는 구현 전 해당 호출부·초안·백업·fixture·번역·테스트에 연결한다. 문서의 상태도는 구현 완료 증거가 아니다.
