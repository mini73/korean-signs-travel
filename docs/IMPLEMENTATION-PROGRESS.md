# Native implementation progress

## 2026-11-11 — 조화안 검수 후 최소 수정 (다음 개발 미착수)

[수정 전후 비교·직접 실행·실패·미검증·준비 상태](../verification/harmony-design-fix-20261111/REPORT.md). Quiz 설정의 실제 출제 가능 수/부족 안내, 결과의 회차 조건 요약, Done/Try again 위계를 맞췄다. 320 제한 콘텐츠 영역의 진행 숫자 잘림을 수정했고 사용자 표시 Book을 5개 언어에서 Recap으로 통일했다. 내부 키·저장/백업·채점 정책은 변경하지 않았다.

최종 관련 UI 4/4, 기능 회귀 6/6, 실제 SE 375×667 전체 창 2/2 통과. 시험 간 중복은 합산하지 않는다. Core149/149·Infrastructure88/89로 237/238이며 영어9항목의 착수 전 needs_review 상태 때문에 카탈로그시험1건 실패를 유지한다. 실패/재시도/검수상태를 숨기거나 승인 표시로 바꾸지 않았다.

Diary 전환 직후 잔상은 캡처되지만 도착·2초대기 후 지속 중첩은 미재현이다. 키보드 진입의 frame 경고도 남는다. Learn·Trip·Diary 큰 배치 변경은 미적용 구조도로 제시했으며 사용자 결정이 필요하다. 최종 디자인 승인·전체 앱 완료·실기기 통과가 아니다. HTML·PPT·영상·실사용 데이터와 기존 작업을 보존했고 커밋/배포/다음 콘텐츠 개발 없음. 정식콘텐츠0·실제발음0·외부백업UI미완료 상태 유지.

## 2026-11-10 — 조화안의 메인 SwiftUI 적용 (현재 구현 기준)

[화면별 구현·실행·실패·미검증 근거](../verification/harmony-native/REPORT.md). 사용자 지정 `v0.1.22-ink-layer-harmony-v2` 조화안을 공통 풍경/로컬 글꼴/먹빛·한지 카드/하단 메뉴와 Learn·Quiz·Trip·Diary·Recap·Feed에 연결했다. 최종 디자인 승인 또는 실기기 인수 완료가 아니다.

Learn 다음 회차 미리보기는 기존 큐 계산을 재사용하며 결과 집계·간판 목록·Done은 저장 기록을 변경하지 않는다. Quiz 하단 피드백·사진 확대/선택 분리·수동 진행, Diary 날짜/여행 메뉴, Recap 설정→별도 공유 미리보기→실제 PNG를 연결했다. 직접 진입 시 잘못된 메뉴 선택 표시와 밤 화면 가독성을 보완했다. 기존 정책·백업 형식·실사용 데이터는 보존한다.

Core 관련 66/66·49/49, 통합 UI 7/7와 후속 관련 UI 실행은 보고서의 개별 로그 기준이며 중복 합산하지 않는다. 동일 시험 기록으로 그림책7장/Feed8장을 실제 생성해 HTML 출력과 비교했고 원문·사진3장·순서를 대조했다. 3가지 축소 콘텐츠 영역 시험과 실제 SE 375×667 전체 창 시험을 구분하며 실패/재시도도 보존했다. 320×568·390×844의 실제 전체 기기창, VoiceOver·실기기 햅틱/성능, 모든 애니메이션 궤적의 정량 일치는 미검증이다.

실제 375×667 결과 상세의 하단 버튼까지 스크롤하고 Try again→설정 복귀도 추가 1/1 통과했다. HTML 원본·PPT·기존 영상·실사용 저장소를 변경하지 않았다. 실제 학습 사진/음성의 정식 검수 상태는 종전 그대로이며 이번 시험 자료는 정식 콘텐츠가 아니다. Git 커밋·배포·실기기 시험 없음. 이전 진행 기록은 `docs/history/2026-11-10-before-harmony-native/`에 보존했다. PPT 영상은 디자인 안정화 후 실제 앱으로 재녹화해야 한다.

## 2026-11-10 — 메인 앱 오류 보완·Typecast v31 준비·발표 초안 (최신 상태)

[직접 실행·실패·재검증·재사용 근거](../verification/presentation-readiness/REPORT.md). 아래 절의 음성 ID 미확인/v30/9후보 안내는 당시 상태다. 사용자 계정 조회 캡처에서 나윤 `tc_6aab6f4f07622ec83b7ec21a`·v31을 확인해 생성 도구를 맞췄고, 모의14/14 통과했다. 13문구38문자 계획만 준비했으며 실제 합성0·발음 승인0이다. 무료 잔량 안에서도 별도 합성 승인이 필요하다.

메인 SwiftUI 앱의 시작 오류 화면에서 내부 번역 키가 보이던 결함을 실패 재현 후 기존 locale 적용 위치만 고쳐 해결했다. 시작 실패1·4언어/Quiz회귀2 통과. 전체 흐름과 대표 사진/휴지통2 시나리오도 직접 통과·녹화했으며, 전체 흐름의 첫 녹화와 재녹화는 별도 기능 수로 중복 집계하지 않는다. 변경 없는 Core/저장/백업236건은 같은 소스 해시로 근거를 재사용한다.

[발표 검토 초안·영상·촬영 계획](../presentation/2026-11-10/README.md): 본문12장+숨긴부록2장, 실제 시뮬레이터 영상7개100초 내장. PNG 그림책3장/Feed4장과 원본 영상 보존. 14장 렌더링과 파일·미디어 구조 검사는 통과했지만 PowerPoint 실제 재생·발표 장비·8분 리허설·실기기 촬영은 미검증이다. 사용자 ‘적용됨’ 확인으로 첨부 평가표를 현재 발표 기준으로 사용하며 발표일·제출 방법은 미확정이다.

새 사진은 이번 묶음0장. 기존 추가11확보/4앱후보/7보류, Debug13·정식0·Release학습0 유지. Diary 키보드 진입의 frame 경고는 재현됐으나 원인/해결 미확정이다. 외부 백업 UI·실제 Photos 저장/Instagram 전달·최종 디자인 승인·실기기 인수 미완료를 유지한다. 원본 HTML/PPT·사용자 데이터·백업·기존 미커밋 작업을 보존하고 Git/배포/게시/실기기 시험을 하지 않았다. 수정 전 진행 기록은 docs/history/2026-11-10-before-presentation-readiness/에 보존했다.

## 2026-11-10 — 메인 앱 콘텐츠 확장 (이 절이 최신 상태)

[직접 실행·실패·재검증 보고서](../verification/content-expansion/REPORT.md)를 기준으로 한다. 아래의 과거 “검토 앱만 연결/일반 앱 후보 제외” 기록은 당시 상태이며, 이번에는 메인 SwiftUI **Debug** 앱에 기존9+새4=13개 미검수 후보를 번들로 연결했다. 후보 배너·안정 ID·4개 안내 언어를 유지한다. Release 빌드에서 후보 폴더를 제외했고 정식 콘텐츠0·실제 발음0은 여전히 미완료다.

새 사진 원본11장/OCR11개를 확보했으며 앱 후보4·보류7이다. Commons 메타데이터1105행은 실사진이 아니며, 반복 HTTP429로 추가 수집이 막혀 새100장 목표는 달성하지 못했다. 기존9·야간3을 새 확보 수에 중복 계산하지 않는다. 출처·저작자·라이선스·변환 내역을 Learn/Quiz 사진 확대에서 확인할 수 있다. 불변 번들의 검증 결과만 재사용하여 반복 파일 읽기를 줄였다.

Core·저장·백업 회귀236건, Typecast 모의11건, 수집 도구5건을 직접 통과했다. 메인 번들에서 Learn→Quiz→방문 계획·대표 사진→두 일기·초안→완료→Recap/Feed PNG·공유 시트 취소 흐름과 4언어·출처·Undo·재진입을 시뮬레이터에서 검증했다. 작은 화면 실패/재검증 상세와 기존 근거 재사용은 보고서에 따로 남긴다. 실제 음성·Photos 저장·Instagram 전달·실기기·109사진 성능의 통과를 뜻하지 않는다.

Typecast attribution은 source=api-page/generatedBy=codex. 현재 생성 계획13문구/38문자, 실제 나윤ID·계정 조건·유료 생성 승인은 미확인이다. 과거 실패/미검증·외부 백업 UI 미완료·일기 키보드 진입 시 frame 경고는 유지한다. 실제 사용자 저장소/백업 변환·삭제, HTML 변경, 커밋·배포·실기기 시험은 하지 않았다.

## 2026-11-10 — 앱 완성도 후속 결과 (현재 근거)

[실행 보고서](../verification/app-readiness/REPORT.md)를 현재 결과 기준으로 사용한다. 야간 ZIP 접근 불가는 해결됐고, CRC·34개 체크섬·3개 실사진을 확인했다. 기존9+selection40+야간15는64후보행/60출처그룹이며 실제 확보12사진을 구분한다. 후보 원문/검수 플래그와 정식 팩0·검수 음성0은 유지한다.

DEBUG 후보 검토 앱에서 기존9개의 실제 사진·4언어 번역·Quiz를 ID로 연결했다. 일본어/간체/번체 UI 누락은 검수 대기 번역으로 채웠다. 일반 앱은 미검수 팩을 사용하지 않는다. Learn→Quiz→Trip→두 일기→재진입→완료→Recap/Feed PNG→공유 시트 및 관련 실패/복구를 격리 저장소에서 실행했다. 사람 콘텐츠 검수·실기기·실제 SNS 전달 완료가 아니다.

사진 시험은 실제5328×4000 후보를 HEIC 방향6 시험 파일로 변환하여 기존 확대·저장·재시도·출력을 확인했다. 임의 여행 사진 생성/정식 콘텐츠 편입은 하지 않았다. 실제 작은 SE 창 시험과 큰 기기 안의 축소 프레임 시험은 구분한다. 기존 경고/실패 로그는 삭제하지 않는다. 코드·문서 변경은 미커밋이며 HTML/실제 사용자 저장소/백업은 보존한다.


## 2026-11-10 — 후보 콘텐츠·Typecast·품질 보완 (최신 근거)

기존 9간판 ID/사진과 4언어 번역·문항 초안을 별도 후보 팩에 연결했다. selection40와 합계49행을 같은 출처3쌍/46그룹으로 정리했으며 파일을 삭제하거나 실제46사진 확보로 표시하지 않는다. 야간 ZIP은 접근 불가로 첨부 대기다. 정식 팩0·검수 음성0 유지.

Typecast 미호출 계획/생성 승인 보호/중단·중복 방지/공식 attribution/파일 검증과 앱의 선택형 로컬 발음 경로를 구현했다. 실제 API 호출0, 나윤 실제 ID·비용 미확인. 시험용 무음은 재생기/ID 연결 근거일 뿐 발음 콘텐츠가 아니다.

[이번 직접 시험·출력·실패와 재검증](../verification/content-typecast-quality/REPORT.md). Core/임시 저장/백업 232건과 도구 모의11건 통과. Diary 큰 글자·키보드 저장 접근 결함을 최소 수정했다. 최종 UI 재검증 4/4 통과이며 같은 제품 코드의 큰 글자1·후보출력1·콘텐츠연결2 근거는 별도 실행에서 재사용했다. 실패/0건 실행과 frame 실행 경고3개는 보존하며 경고 영향은 미확정이다. HTTP(S) URLLoading 차단 시험과 실제 전체 네트워크 차단, 루트 크기 제약과 실제 작은 기기창 검증을 구분한다. 과거 실기기 실패/수동 대기 기록·미검증을 유지한다. 실제 사용자 저장소/백업·기존 HTML·정식 콘텐츠를 변경하지 않았으며 커밋/배포/실기기 시험 없음.

## 2026-11-10 — 실제 사진 시험·전체 흐름 검증 (최신 확인)

정식 번들 콘텐츠는 종류/간판/문항 모두 0개다. 기존 사진은 디자인 시험용이며 검수 번역·퀴즈·발음·정식 signID 대응이 없어 정식 콘텐츠로 연결하지 않았다. 일반 앱의 빈 Learn·Quiz 안내를 직접 확인했다. 사용 가능한 정식 학습 콘텐츠 준비 완료가 아니다.

시안용 사진을 UUID 격리 저장소에 넣어 학습→학습한 간판 Quiz→방문 계획/대표 사진 교체→방문/하루 일기→재실행/초안→명시 완료→Recap/Feed PNG→공유 확인/시트 취소를 직접 실행했다. 새 UI 시나리오 3개 최종 통과. 제품 코드/자원/설정은 직전 묶음과 동일하여 228개 저장·백업 등 시험과 관련 21개 UI 근거를 재사용한다(재실행 수 아님).

[실행·출력·실패 이력·한계](../verification/content-flow-bundle/REPORT.md). 사진은 시험 전달용 320px 축소본, 세로 형식은 기존 회전 시험이며 고해상도/실제 세로 촬영 사진 성능 검증이 아니다. 네트워크 차단 후 재실행, 작은 Diary/Book 화면·큰 글자·VoiceOver, Photos 저장/Instagram 전달·실기기는 미검증 유지. 외부 백업 UI/암호화/콘텐츠 팩 파일 포함 정책 보류. 커밋/제품 디자인 변경/실제 데이터 변환 없음.

## 2026-11-09 — Diary·Recap·Instagram 연결 (최신 상태)

Trip→하루/방문 일기→초안/저장→명시 여행 완료→Recap→공유 옵션/미리보기/PNG/기존 시스템 공유 경로를 연결했다. 저장 기록 열람과 취소한 초안을 구분하며, 사진 중심 Feed와 Original 종이 표현을 분리했다. 원문·사진·정렬·삭제 출처·과거 출력 파일 보존 규칙과 저장/백업 형식은 유지한다.

[직접 검증·실패 이력·출력 샘플·미검증](../verification/diary-recap-bundle/REPORT.md). 시뮬레이터 통과를 실제 Instagram 전달·실기기/사용자 디자인 승인으로 표시하지 않는다. 발음 검수 자산/간판 ID 연결 자료는 없으며 다른 음성으로 대체하지 않았다. Git 커밋·실기기 시험·실제 데이터 전환 없음. 아래 이전 묶음의 미착수 범위는 당시 이력이다.

## 2026-11-09 — 기능 묶음 구현·검증 (최신 상태)

Learn 사용 불가 수·Undo 사진·다음 카드 효과, Quiz 결과 효과와 Trip 대표 사진·휴지통을 실제 SwiftUI에 연결했다. 방문지 추가→대표 사진 교체→휴지통→복원/확인 후 완전 삭제를 격리 시뮬레이터에서 실행했다. 기존 일기·사진·날짜·생성순·학습·퀴즈·설정 보존, 구형 읽기/새 내부 백업 왕복을 검증했다.

발음 연결은 콘텐츠 자료·필드 부족으로 미완료다. 구현 완료 항목·시험 통과·사용자 디자인 승인을 구분하며 실기기·정식 자산·외부 백업 UI는 완료로 바꾸지 않는다. [실행 결과/실패 이력/보존 근거](../verification/learn-trip-bundle/REPORT.md). 커밋 없음. 아래 1차 검수의 Trip 미착수·Undo 사진 미연결은 당시 이력이다.

## 2026-11-09 — Learn・Quiz 마무리 검수 (현재 상태)

Learn 기본 분류·저장 전환·X 이어하기·새 주기 및 Quiz 새 화면은 구현되어 기존 제한적 시뮬레이터 검증 근거가 있다. 아래 L0/L1/L2의 “미연결·후속 승인 전” 문장은 **해당 작업 당시 이력**이며 현재 전체 상태가 아니다. 전체 디자인 최종 승인·실기기 인수 완료로 해석하지 않는다.

현재 기준과 차이: [Learn·Quiz 검수 기록](LEARN-QUIZ-CLOSEOUT-2026-11-09.md). 진행 숫자는 사용자 확정대로 0/N부터 시작하는 **저장된 평가 완료 장수**다. Quiz 힌트와 최종 판정은 사진 선택지 아래로 통일한다(이전 Q8 배치 대체). Try again은 이전 설정 시트→Start 순서이며 Start 전 새 회차를 만들지 않는다.

이 검수에서는 기존 시험·캡처·현재 소스를 대조했으며 새 시험이나 앱 실행은 하지 않았다. 디자인 잔여 사항·사용 불가 콘텐츠 수 표시·실기기 미검증은 검수 기록에 남겼다. Trip 구현과 Git 커밋은 진행하지 않는다. 이전 문서 작업본은 `docs/history/2026-11-09-before-learn-quiz-closeout/`에 보존했다.


## 2026-11-09 — 새 주기 저장과 X 화면 이탈 연결

원본 평가·Quiz 범위를 보존하는 주기 경계 저장, 실패 재시도·재진입·Undo를 연결했다. X는 회차 종료 없이 화면을 닫으며 저장 중 비활성화한다. 새 디자인/커밋 없음. [실행 로그와 미검증 범위](L4-LEARN-CYCLE-RESUME.md). UI 조작과 실기기 통과로 간주하지 않는다.

## 2026-11-09 — 기본 분류 새 회차 저장 연결

사용자 승인에 따라 새 회차를 기본 분류로 저장하고, 구형 진행 회차와 Undo·이벤트를 보존했다. Swift214/214 회귀 통과. 초기 실패/OS 실행 제한 로그 보존. 새 UI·주기 재시작·실기기는 미완료, 커밋 없음. [상세 범위와 검증](L3-BASIC-LEARNING.md). 아래 L2 당시 미연결 상태는 과거 이력이다.

## 2026-11-09 — L2 읽기 전용 전환 후보 완료 / 저장 전환·UI 미연결

L1 뒤 사용자 승인으로 LearningTransition을 추가했다. 구형 checkpoint/진행 회차/Undo를 보존하고 최신 유효 평가·주기 분류·전 기간 Quiz 범위를 구분한다. 실제 저장 형식과 LearningEngine 출제 동작은 변경하지 않았다.

새 시험8개와 기존 임시 저장소/백업 시험 강화 후 Swift212/212(Core135+Infrastructure77) 통과. 최초 OS 백업 제외 속성 실패1개와 정상 실행 권한 재실행 통과를 모두 보존했다. 요구92/AC51·기준 해시·Core 경계 검사 통과. [상세 결과와 미구현 범위](L2-LEARN-TRANSITION.md).

정책 버전 지속 저장·마이그레이션·기본 분류 실행·새 형식 백업·UI는 아직 미구현. 실제 사용자 데이터/HTML/SwiftUI는 변경하지 않았고 커밋/L3 이후/실기기 실행은 하지 않았다. 아래 L0/L1 당시 기록은 유지한다.

## 2026-11-09 — L0·L1 완료 / L2 이후 미착수 / 커밋 보류

사용자가 네 Learn 정책(새 주기·다시 학습 순번 정렬·가용 콘텐츠 집계·저장 중 X)을 확정했다. SRS/설계/계획/브리프 v0.1.23과 전환 계약을 보완하고 작업 전 원문은 docs/history/v0.1.22-before-l0-l1/에 보존했다.

L1 구형 v1 읽기 보호: 알 수 없는 필드 거부, 재읽기 실패/기록 소실 후 쓰기 차단, Quiz용 학습 ID 원본 대조. 구형 데이터·알고리즘·백업 형식 불변이며 기본 분류·새 주기·마이그레이션·UI 구현 완료가 아니다.

TDD 실패 재현 후 최종 Swift 204/204(Core127+Infrastructure77), Python10/10, 요구92/AC51 연결·기존 기준해시·Core 경계 검사 통과. 최초 실행 제한, 백업 제외 속성 실패(수정 전 재현/권한 조건 변경 후 통과), 조회 강화로 기존 임시 fixture 거부/정상 형식 교체 이력 모두 유지. 자세한 근거: [L0/L1 보고](L0-L1-LEARN-READ-PROTECTION.md).

실제 사용자 데이터·백업·HTML·SwiftUI 화면·기존 프로젝트는 변경하지 않았다. 실기기와 실제 데이터 전환은 미검증이며 이전 실패/대기 기록 유지. L2 이후 및 Git 커밋은 수행하지 않았다.

## 2026-11-07 — 문서 v0.1.21 갱신 (UX-04·UX-05, 네이티브 구현 없음)

사용자 요청으로 문구→UI 대체·상태 표현 일관 원칙(UX-04·05, AC-50·51)을 추가했다. v10.2 UX HTML 시안(`Claude outputs/v10.2-ux`)과 흐름 변경 제안 UXP-01~05·충돌 CF-07은 승인 대기다. SwiftUI·데이터·기능 변경 없음. 브랜치 ux/v10.2-text-to-ui(기준 ad1befc)에서 문서만 커밋했고 이 진행 기록 파일은 작업 전 미커밋 추기와 함께 커밋하지 않았다.

## 2026-11-05 — 문서 v0.1.20 갱신 (신규 구현 없음)

온라인 검색 API·공급자 비교 보류, 기존 종류/직접 입력 기반 오프라인 스티커 방향 확정. Claude 디자인→사용자 승인→Codex 화면·기능별 SwiftUI 통합·검증 순서다. D80~D85 내부 구현/자동 검증 완료와 외부 백업·복원 UI 미완료를 구분한다. D86 검색 기반의 3a181e6/3cedb88은 부분 구현 후 보류로 보존하고, 스티커 대체안은 별도 계획/공수 미정/미구현으로 기록한다. Trip·Diary 통합·일정별 코멘트·일기 항목 추가/제외·계획 밖 장소·Book 스티커는 미확정 제안이다. 기존 편집·삭제 보존·다국어·오프라인·백업과 과거 실패/미검증을 유지한다. 아래 과거 범위 제한은 당시 기록이며 이 문서 갱신은 코드·HTML·데이터 변경이나 새 구현 승인이 아니다.

## 2026-11-05 — D81~D85 비공개 복원 완료, 외부 UI 보류

SRS v0.1.19 사용자 확정: 복구 사본 자동 삭제 없음, 암호화 결정 전 외부 Files/공유 UI 보류. 영향 미리보기·명시 확인→검증 사본 확보→새 세대 전체 교체→중단 복구→왕복 전수 대조→현재 OS 권한·미래 알림 재조정을 구현했다. 기존 DB/사진/사본을 보존하고 이전 세대의 늦은 쓰기는 거부한다. 저장된 콘텐츠 참조는 자산 보유로 표시하지 않는다.

최종 Swift195(Core119/Infrastructure76), Python10, 요구90/AC49 매핑/기준해시·Core 경계, 격리 시뮬레이터 고유 UI5개 및 보호 보완 후 해당 UI 재실행, 서명 제외 iPhone Release 빌드 통과. 프로세스 SIGKILL 직전/직후 및 반복 재시작 통과. 커밋 후 리뷰에서 누락 원본 DB의 빈 재생성 위험과 복원 DB 재개방 파일 보호를 보완했다. 상세: D81-D85-PRIVATE-RESTORE.md.

사용자용 외부 백업/복원·암호화·콘텐츠 자산 포함은 미완료/미정. 실제 iPhone 잠금/OS 알림 전달·전원 손실·실제 디스크 소진·대용량 최대 성능은 미검증. E/F/G/H의 기존 실패·수동/실기기 대기는 유지했다. 실제 사용자 저장소·기존 프로젝트·HTML·기존 미커밋 변경은 보존했으며 D86 이후와 디자인 작업은 진행하지 않았다.

This is the single restart log for approved native work. It records verified implementation only; it does not claim reviewed production content or real-device coverage from simulator/build evidence.


## 2026-11-04 — D80 격리 백업 검증

SRS v0.1.18에 사용자 확정 임시 안전 상한을 반영했다. 형식/schema v1·필수 파일·실제 크기/hash·ID/참조·사진 목록·중첩 인코딩 JSON을 검증하고 링크/경로 이탈/과도한 입력을 거부한다. 기존 저장소를 전달받지 않는 비공개 격리 검증기이며 실제 복원/UI는 연결하지 않았다. 최종 Swift181개(Core116/Infrastructure65)·Python10개·계약/Core 경계·Release 빌드 통과. 최초 실패/시험 준비 오류는 D80-ISOLATED-VALIDATION.md에 보존하며 커밋 후 초안 ID 소유권 누락2건을 실패 시험으로 재현·수정·전체 재검증했다. 기존 실기기 실패/미검증 유지. D81 이후 미착수.

## 2026-11-04 — D79 내부 백업 생성 구현/검증

SRS v0.1.17에 앱 전용 비공개 패키지 생성·파일 보호·외부 공유 보류 결정을 반영했다. 단일 DB 시점 수집, 처리 중 사진/미저장 상태 보류, 크기·SHA-256·필수 파일 검증, 변경 감지와 실패/취소 임시 정리를 구현했다. Swift165개·관련 시뮬레이터 UI3개·Python10개·경계/연결 검사·Release 빌드 통과. 실기기 잠금 파일 보호와 강제 종료는 미검증이며 상세는 D79-INTERNAL-BACKUP.md를 따른다. 내부 준비 성공은 사용자용 백업 완료가 아니다. D80 이후·Liquid Glass 본격 적용은 미착수. 기존 실기기 실패/수동 미검증은 유지한다.

## 2026-11-04 — 최신 디자인 운영 결정: 본격 Liquid Glass는 전체 기능 연결 후

현재 iOS 기본 디자인과 이미 적용된 최소 효과를 유지한다. 기능 개발 중에는 승인 HTML/SRS 기준으로 실제 사용성을 해치는 사진 크기·여백·버튼 위계 등만 최소 보완한다. 본격 적용은 전체 기능 연결 후 공통 내비게이션·보조 컨트롤 중심으로 진행하고 iOS26 미만 대체 UI·접근성·가독성을 검증한다. Trip 날짜 컨트롤·하단 탭 변경 보류, 기존 기능 승인 범위와 실기기 실패/대기는 유지한다. 후보와 검증 계획은 `LIQUID-GLASS-FOLLOWUP.md`에 별도 기록했다. 이번 작업은 문서만 변경했으며 기능 개발·사용자 데이터는 건드리지 않았다.

## 2026-11-04 — 별도 승인 Liquid Glass 최소 적용

공통 시스템 내비게이션은 기존 구조/네이티브 효과를 재사용하고, Learn/Quiz 공유 사진 확대 제어에 iOS26+ glass 및 iOS17/18 불투명 대체 표시를 적용했다. X 닫기·큰 글자·확대 접근성 값을 보완했다. Swift145/Python10/관련 격리 UI4/Release 빌드와 코드 리뷰 완료. 초기 AX 영역 시험 실패와 시험 수정 근거는 LIQUID-GLASS-IMPLEMENTATION.md 및 verification/liquid-glass/에 보존한다. iOS17/18 실행·실기기 VoiceOver/성능은 미검증이다. Trip 날짜·탭·HTML·데이터 모델 변경 없음. 기존 E/F/G/H 실패/최종 인수 대기와 D78 이후 보류는 유지한다.

## 2026-11-04 — H 최신 상태: D69~D76 구현/개발 검증, D77 최종 인수 대기

SRS v0.1.15에 최종 생성순/미확인 배열순·새 삭제 순번 보존·3종 PNG/공유 개인정보 정책을 반영했다. Swift145/Python10/경계·추적 검사/Release 빌드 통과. 관련 UI15개는14통과/1실패이며, 공유창 준비와 형식 선택 시험을 보완한2개 재실행은 통과했다. 전체 일괄 통과로 바꾸지 않는다. 시험의 잘못된 통과 가능성을 발견해 실제 요청 높이와 미리보기/PNG 해시 검증을 강화했다.

D77은 합성 다국어 본문/실제 출력 샘플까지 확인했으나 네 언어 번역·시각 승인·VoiceOver·실기기 공유/저장·대량 실제 사진 인수는 미완료다. E/F/G 실패·실기기 대기를 유지한다. D78 이후 미착수. 상세 근거·커밋·잔여 사항: H-BOOK-IMPLEMENTATION.md, verification/h-book/. 아래 H 초기 결정 대기는 당시 이력이며 최신 사용자 답변으로 해소됐다.

## 2026-11-03 — H D69~D77 승인, D69 완료

현재 사용자 승인 범위는 D69~D77이며 D78 이후 금지다. D69 저장 기록 기반 입력 모델을 TDD로 구현했다. Swift139/Python10/시뮬레이터 실행·재실행1개 통과. 기존 G 실기기·번역 대기 및 F/E 실패 이력을 유지한다. D70 구성은 새 사용자 결정을 반영하되 과거 삭제 기록 순서·출력 사양·공유 기본값은 답변 대기다. 상세: H-BOOK-IMPLEMENTATION.md. 변경 전 진행 기록은 history/d69-start/에 보존했다.

## 2026-11-03 — G 최종 상태: D61~D67 구현/개발 검증, D68 실기기 대기

세 알림 정책을 사용자 답변대로 SRS v0.1.14/설계에 반영했다. 방문/저녁 설정·여행 현지 예약·DST/미확인 보류·안정 ID 재조정·정확한 알림 진입·사진/두 초안 보호를 구현했다. D69 이후는 미착수다. 아래 D61 답변 대기 및 F 승인 범위는 당시 기록으로 유지한다.

Swift135/Python10, Core 경계/요구 추적, Release 빌드 통과. 관련 UI18개 실행은16통과/2시간 초과이며 전원 기록의 반복 잠자기 영향이 확인됐다. 전체 실패 기록을 유지하고 후속 시간대 시험 통과, Quiz 문구 결함 보완 후 새 빌드에서 Quiz/알림 설정2개 통과를 별도로 기록한다. 실제 OS 알림은 격리 시뮬레이터 전달/탭1개가 첫 SIGABRT 수정 후 재통과했다. 전체18개 일괄 통과로 바꾸지 않는다.

실기기 최소 OS 시험은 별도 시험 앱의 No Accounts/No profiles로 설치 전에 막혔다. D68 실기기·Focus·장시간 종료·OS 한도·iOS17·최종 시연, 기존 F/E 대기는 유지한다. 신규 ja/zh 알림 번역27키는 미검수 부분 번역 회귀 방지를 위해 실행 리소스에서 제외하고 검수 자료로 보존했다. 현재 알림은 영어이며 다국어 문구 검수는 미완료다. 상세 원인/시험/커밋은 G-NOTIFICATIONS-IMPLEMENTATION.md와 verification/g-notifications/를 따른다.

## 2026-11-03 — G D61~D68 승인, D61 검증 완료

최신 사용자 승인 범위는 D61~D68이다. 이전 F 범위 안내는 당시 기록이며 D69 이후는 여전히 금지한다. D61의 알림 payload/안정 ID/대상 읽기 검증을 TDD로 구현했다. Swift126개(Core82+Infrastructure44), 격리 시뮬레이터 실행·재실행1개, Core 경계/요구 연결 검사 통과. 실제 OS 예약·권한·탭 연결은 아직 구현하지 않았다.

D62 이후 설정 범위, DST 중복/없는 시각, 미확인 시간대 처리의 세 질문 답변을 기다린다. 제품 정책을 임의 확정하지 않는다. F/E의 실패 이력과 실기기·수동 대기는 유지한다. 상세 근거는 `G-NOTIFICATIONS-IMPLEMENTATION.md`, 변경 전 진행 기록은 `history/d61-start/`에 보존한다.

## 2026-11-03 — 현재 적용 기준 (아래 과거 재시작 기록보다 우선)

사용자의 후속 명시 승인과 정책 결정으로 현재 범위는 F D50~D60이다. 아래 2026-11-02 중단·D12 보류·D29 미착수·부모 인계 지시는 당시 기록으로 원문 보존하며 현재 실행 금지 조건으로 재적용하지 않는다. 현재 코드/커밋 및 작업별 보고서가 최신 구현 근거다. D61 이후는 승인되지 않았다.

개발 중 TDD·실제 임시 저장소·시뮬레이터 UI·관련 회귀·코드 리뷰를 기본으로 검증된 작업만 커밋한다. 실기기 전체 실행을 매 커밋/다음 작업의 조건으로 요구하지 않는다. 전체 기능 연결 후 최종 실기기 인수와 시연 요구는 유지한다. 중간 기기 확인은 이유와 최소 범위를 제시한다. 잠금/연결 문제는 해당 시험만 대기한다.

구현, 자동/시뮬레이터 검증, 실기기 대기, 확인된 결함을 별도로 기록하며 상세 현황은 `F-DIARY-IMPLEMENTATION.md`를 따른다. 사진 저장 재시도 첫 실패와 E 초기 실패/수동 대기는 삭제하지 않는다. 진행 중 실행은 중단/전체 재시작하지 않는다. 본 갱신은 사용자 명시 요청으로 기존 미커밋 중단 기록까지 원문 보존 후 현재 상태를 추가한 것이며, 과거 중단 항목을 임의로 지우거나 통과로 바꾸지 않는다.

변경 전 정확한 문서는 `history/2026-11-03-validation-policy/`에 보존했다. 여행 프로젝트 자체의 AGENTS.md/CLAUDE.md는 발견되지 않았으며, 전역 존댓말 지침과 참고용 기존 korean-signs 지시 파일은 수정하지 않는다.

## 2026-11-03 — F D50~D60 구현과 개발 검증

- 구현 커밋: D50 `76b7e6c`, D51~55 `a98a64a`, 삭제 출처/초안 `c4fcfe5`, 완료/연장 `2850e75`, D56~60 화면 연결·관련 보완 `b4109d6`. 확정 정책은 SRS v0.1.13 및 `134f626`/`220b6e2` 문서 이력에 있다.
- 자동/시뮬레이터: Swift122(78+44), Python10, 요구 연결/Core 경계 검사 통과. 시뮬레이터 전체39개 통과 후 Home 읽기 오류/오늘 집계/시간대 확인 관련3개 통과, 사진 재시도 준비 보완 후 해당1개(빈 글/글 포함2경로) 통과. 최신40개 전체 실행으로 합산하지 않는다.
- 실기기: 계속 진행되던 전체39개는37통과, 시간대 확인1실패, 잠금으로 실행 불가1개로 종료했다. 초기 실패와 재실행 결과를 별도로 유지한다. 사진/시간대의 최소 후속 시험 결과는 F 보고서에 기록하며, 전체 시험은 다시 시작하지 않는다.
- 확인된 결함: 사진 결과 덮어쓰기·회전 미리보기 터치 방해·시간대 실패 후 입력 변경·Home 읽기 실패의 0개 오표시를 수정하고 각각 근거를 남겼다. 준비 문제와 저장 결함을 구별한다.
- 최소 후속 실기기: `F-device-targeted-followup` 사진 재시도(빈 글/글 포함)와 시간대 확인 2/2 통과. 초기 실패는 재실행 통과로 추적하며 삭제하지 않는다. 잠금으로 실행 불가였던 학습 결과/Home 시험은 계속 대기한다.
- 최종 인수 대기: 실제 PhotosPicker/권한/iCloud·오프라인 cold start·자원 부족·iOS17·접근성/실제 OS 제스처 취소·E 수동 항목·통합 시연. D61 이후 미착수.

## Previously verified foundation

- **D04** `afc10c3`: reviewed-content/locale manifest gate and synthetic-pack separation. Its documented Core, infrastructure, contract, and iPhone launch checks are in `docs/D04-CONTENT-FOUNDATION.md`; production reviewed content remains 0.
- **D05** `2913e76`: pure `LocalDate`/`LocalTime`/`Instant` and Korea/trip/device date policies. Boundary-matrix and iPhone launch evidence is in `docs/D05-DATE-POLICIES.md`.
- **D06** `755587d`: single-writer SQLite snapshots, revision/operation IDs, rollback, and restart probe. Evidence is in `docs/D06-ATOMIC-SQLITE.md`.
- **D07** `7c2c8b9`: separate learning/travel/quiz ports and restart contracts. Evidence is in `docs/D07-STORAGE-CONTRACTS.md`.

## 2026-11-02 — D08 media preparation

- **Status:** implemented and verified with isolated synthetic files. D09 is the next dependency-ready task; D10 and later are out of the current approval.
- **Commit:** `e5c7f93` (`feat(travel): add D08 media preparation contracts`).
- **Implementation:** `MediaFiles` is a narrow Core port. `LocalMediaFiles` copies a selected source to a tracked candidate, checks its SHA-256 and byte count, atomically moves it to an app-owned stable `media/<token>` path, and validates reads. Interrupted candidates remain in `pending/` until the next explicit `recoverPending`; stable media is never removed by recovery. The request carries the original trip/draft/revision/token, but D08 does not persist a draft or a DB reference.
- **Evidence:** `LocalMediaFilesTests` covers independent stable copies, checksum tampering without deletion, injected promotion failure followed by restart recovery while preserving/revalidating an existing stable file, and invalid/missing input with no candidate write. Original implementation evidence was 42 tests; the final review regression is retained below.
- **Content status:** no reviewed media was added. All test bytes and storage roots are synthetic and temporary.
- **Device status:** the existing iPhone destination and automatic development-signing profile were recognized; the iOS 17 target completed a signed build on 2026-11-02. No install, launch, PhotosPicker authorization, low-space, or background/termination test was performed. CoreSimulatorService had previously reported an unavailable connection, so simulator status is not evidence here.
- **User action needed:** unlock/trust the already approved iPhone only when installation/runtime validation is desired; restore the simulator service only if simulator validation is desired. No settings were changed.
- **Restart position:** D09 is completed below. Do not start D10.

## 2026-11-02 — D09 plan/diary draft checkpoints

- **Status:** implemented and verified with isolated synthetic SQLite. D10 and later remain outside the current approval.
- **Commit:** `f209cf7` (`feat(travel): add D09 draft checkpoint guards`).
- **Implementation:** typed `tripPlan`, `learnPlan`, `dayDiary`, and `visitDiary` targets prevent payload-kind mixing. Detached Trip plan drafts may have no trip/date; diary and Learn-plan drafts require their original trip/date (and Learn sign). Drafts use a dedicated storage namespace, so they neither create nor overwrite travel records. A media completion is accepted only when draft ID, current revision, target, token, and original base revision all match; it otherwise returns `staleDraftOperation` without a write.
- **Evidence:** `DraftRepositoryTests` verifies detached plan plus diary draft round-trip after closing/reopening SQLite, draft/travel namespace separation, valid matching media attachment, replacement-target late-result rejection with the checkpoint unchanged, and malformed/mixed contexts rejected before storage. Original implementation evidence was 46 tests; the final review regression is retained below.
- **Content/test status:** no reviewed plan, diary, or media content was added. All documents, SQLite stores, identifiers, and media references in the tests are synthetic.
- **Device status:** the current iOS 17 target completed a signed build after D09 on 2026-11-02. No device install or runtime test is performed by this checkpoint model.
- **Restart position:** stop at D09. For a future approved continuation, begin D10 only after reviewing this log and the clean project path; do not treat any simulator/build result as device runtime completion.

## 2026-11-02 — D08/D09 provenance review correction (attempt 1)

- **Status:** implemented and verified; original commits `e5c7f93` (D08) and `f209cf7` (D09) are preserved.
- **Correction:** `MediaReference` now rejects non-canonical media paths, non-SHA-256 checksums, zero-byte files, and blank media types both on construction and decoding. `PreparedMedia` validates that its reference belongs to its request token and media type. D09 accepts a `PreparedMedia`, not caller-supplied target/token/revision/reference fields, and checks draft ID, trip, revision, and pending token before a checkpoint write.
- **Regression:** a wrong draft operation, an invalid decoded reference, and a late result after target replacement each leave the checkpoint unchanged. A matching real `LocalMediaFiles.prepare` result attaches successfully. Restart recovery removes only the interrupted candidate and revalidates an existing stable file.
- **Evidence:** [review evidence](verification/d08-d09-review/RESULTS.md) records the exact commands, exit statuses, and captured stdout/stderr. The final package suite passed 47 tests. iPhone-target build succeeded without install or launch.
- **Restart position:** D09 remains the stop point. Do not start D10.

## 2026-11-02 — Task: A preflight and scope discovery (implementation held)

- **Status:** read-only preflight completed; no implementation task, build execution, device action, or new worker was started.
- **Current project state:** D04–D09 and the D08/D09 provenance correction remain the latest verified native work. The project-specific working tree was clean at preflight. Unrelated staged/untracked items in the enclosing workspace were preserved and not inspected as project changes.
- **A bundle:** D10 is the sole remaining A task: the Home/Learn/Quiz/Trip/Diary/Book screen skeleton, navigation, and approved existing landscape expression. Its code prerequisites D04 and D09 are complete. Reviewed production content remains unavailable, so no real content may be created; G11 expression choices not already represented by the approved HTML remain policy holds.
- **Hold question:** whether every other local Codex writer for this project has ended is unverified. Process inventory was previously denied by the environment and must not be retried or bypassed. No supported authorized task-status check was available during this preflight.
- **Environment:** project access and Xcode build configuration were readable; an existing iPhone destination and automatic signing configuration were visible to Xcode. No app installation, launch, or real-device runtime validation occurred.
- **User action needed:** before implementation resumes, explicitly confirm that other local project writers have ended, or authorize a supported status check that can establish it. A future device-runtime test additionally requires the already approved iPhone to be connected, unlocked, and trusted; no device action is requested now.
- **Resume requirement:** after explicit writer confirmation or an authorized supported status check, reconcile the newest user stop instruction, task state, Git status, project files, and this log before assigning exactly one functional bundle. D10 must not begin before that reconciliation.

## 2026-11-02 — D10 shell and navigation (bundle A)

- **Handoff/ownership:** the user confirmed that no other task modifies `korean-signs-travel` or the shared parent Git worktree and assigned existing session `01a197cf-b2c2-7721-8f77-5ead1de17033` as the sole writer. This resolves the earlier generic writer-status hold; it must not be reopened without a new concrete conflict sign.
- **Status:** implemented and verified as far as the available environment permits. This completes implementation work for bundle A; B has not started and requires the parent's separate read-only review/handoff.
- **Commit:** `a4bdc96` (`feat(travel): add D10 app shell navigation`).
- **Implementation:** Home is the app root and provides accessible navigation to Learn, Quiz, Trip, Diary, and Book. Each feature has a named, data-free empty state and no network dependency. The Home header is a fixed decorative daytime landscape derived from the approved HTML palette; it does not select scenery, add a gesture, or settle G-11. The five feature routes do not create travel, diary, learning, quiz, or Book data.
- **Content/policy holds:** reviewed production content remains 0. G-11 automatic/manual scenery selection, gesture thresholds, deletion-source wording, and final-day push remain unresolved and were not implemented.
- **Tests/evidence:** `docs/verification/d10-shell/RESULTS.md` records isolated scratch/DerivedData paths, retained stdout/stderr, and exits. Core regression passed 47 tests; Core boundary and requirement trace checks passed; iPhone app and UI-test bundles built successfully. A malformed initial Python test command is retained with its two import failures; the corrected repository-path invocation passed 10 tests.
- **Test waiting/device status:** the test-first UI navigation case compiled but did not run because CoreSimulatorService was unavailable on its single discovery attempt. No service restart/retry, app install, launch, or real-device runtime test was performed. Simulator/build success is not device-runtime completion.
- **Restart position:** parent performs a read-only A review now. If accepted, reconcile current task/Git/files/user-stop state before assigning the next single bundle B (D11 onward); do not begin B from this D10 task.

## 2026-11-02 — D10 review correction (attempt 1)

- **Status:** implemented and reverified; still awaiting the parent's brief A re-review. B has not started.
- **Commit:** `4b462f4` (`fix(travel): remove duplicate D10 screen titles`).
- **Correction:** removed duplicate visible Home/Learn/Quiz/Trip/Diary/Book body titles. Each screen now uses its navigation-bar title as the single visible and accessible heading; data-free empty states and navigation routes remain unchanged. The UI test asserts the navigation title, empty state, and removal of the old body-title identifier for every destination.
- **Evidence:** `docs/verification/d10-shell-review/RESULTS.md` and retained fresh logs. Core regression passed 47 tests and requirement trace passed. The fresh UI-test bundle build passed as an unsigned compile (`CODE_SIGNING_ALLOWED=NO`), not signed/device evidence.
- **Test waiting:** CoreSimulator service remains unavailable from the earlier single discovery; no retry or service change was made. UI navigation/VoiceOver/offline cold-start runtime and all device runtime checks remain pending.
- **Restart position:** commit this correction, then return only this A correction for parent re-review. Do not assign or begin B until the parent hands it off.

## 2026-11-02 — Bundle B start / D11 learning candidates

- **Handoff/ownership:** A was independently accepted after `4b462f4`/`f0f4ae6`; existing session `01a197cf-b2c2-7721-8f77-5ead1de17033` remains the sole writer. B began with D11 only; C was not started.
- **Status:** D11 implemented and verified with synthetic fixtures only. It exposes only reviewed, locale-current, asset-verified learning cards and explicitly returns unavailable for empty, missing-asset, or translation-missing input. No reviewed production content was added.
- **Commit:** `c80f994` (`feat(travel): add D11 learning candidates`).
- **Evidence:** `docs/verification/d11-learning-session/RESULTS.md` retains the red test and green full Core regression. The post-implementation suite passed 50 tests.
- **Hold:** D12 cannot safely choose the unapproved technical due contract: 24-hour versus local-calendar intervals and clock-backward behavior are explicitly required to be clarified before D12 in the approved SRS/design. D12–D20 have not started; their prerequisites must not be treated as met.
- **Restart position:** obtain that D12 contract decision, then reconcile latest user/task/Git state and begin D12. Bundle B remains incomplete and should not enter independent bundle review yet.

## 2026-11-02 — User-requested automatic-work shutdown

- **Status:** Automatic execution stopped at the user's request. The user will continue directly in Codex; do not begin a task, test/build, or commit without an explicit new resume instruction.
- **Latest verified completed work:** D10 is implemented in `a4bdc96` and corrected in `4b462f4` (handoff records `a650ae6` and `f0f4ae6`); D11 is implemented in `c80f994` (handoff record `fa40c88`). Evidence remains in `docs/verification/d10-shell/`, `docs/verification/d10-shell-review/`, and `docs/verification/d11-learning-session/`.
- **Held work:** D12–D20 remain unstarted because the approved documents require a decision on 24-hour versus local-calendar due intervals and backward-clock handling before D12. No reviewed production content has been supplied. D10 navigation, VoiceOver, and offline cold-start runtime checks remain pending because CoreSimulator was unavailable; no device install or launch occurred, and an unsigned build is not runtime evidence.
- **D29 state:** The D29 travel/date scope was handed off, but this executor was interrupted before any source, test, evidence, or commit write. Only read-only approved-document reconnaissance occurred; D29–D32 remain unimplemented.
- **Shutdown handoff:** At shutdown start, no tracked `korean-signs-travel` source change was pending. Existing enclosing-worktree staged/untracked items and project untracked history/output items were preserved. This uncommitted progress entry is the sole shutdown bookkeeping change and must not be committed automatically.
- **Execution state:** This executor owns no running command and created no child writer. The parent reports the independent reviewer completed. Native process/task inventory is not independently enumerated because prior `ps`/Codex-UI access was denied and was not retried; file cleanliness is not used as proof of process termination.
- **Resume requirement:** After an explicit user resume, reconcile the newest user instruction, task ownership, Git status, commits, and this log before any write. Do not infer that blocked prerequisites are satisfied.
