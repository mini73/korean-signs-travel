# 基本 Learn 연결 — 2026-11-09

## 승인과 구현
사용자가 실제 저장 전환과 기본 분류 연결을 승인했다. 새 화면과 Git 커밋은 제외했다.

- LearningEngine.start는 진행 회차가 있으면 그대로 반환한다. 새 회차만 최대10개 고유 ID, 최신 유효 평가가 again인 ID 순번순→신규 ID순으로 선정한다. know는 자동 제외한다.
- 새 회차는 session schemaVersion=2, Undo의 previousRun에는 policyVersion=2를 기록한다. 구형 session1/정책 없는 previousRun은 legacy1로 읽는다. 구형 읽기/재인코딩 fixture는 그대로 통과한다.
- 새 정책은 같은 회차에 again을 다시 넣지 않는다. 구형 반복 규칙은 유지한다. 새 정책의 큐+평가에는 중복 ID를 거부한다.
- 기존 events/progress를 삭제하지 않는다. progress의 간격 반복 재생 값은 호환 검증을 위해 계속 유지하되 새 자동 출제에는 사용하지 않는다.
- 기존 원자적 commit/실패/재시도/Undo를 재사용한다. 읽을 때 사용자 저장소를 자동 마이그레이션하지 않고 다음 새 회차 저장 시 해당 회차만 새 형식을 쓴다.
- 기존 백업 envelope와 검증 한도/해시는 그대로다. 새 앱은 구형과 신형 session을 읽지만 구형 앱은 신형 session을 거부한다. 역방향 앱 호환을 보장하지 않는다.

## 검증
verification/l3-basic/red.log: 구형 코드에서 같은 회차 재등장과 다음 큐 불일치 2건 실패 재현.
first-regression.log: CodingKeys 선언 누락으로 컴파일 실패, 선언 추가 후 재검증.
regression.log: Core136 통과, Infrastructure76/77(기존 OS 백업 제외 속성 실행 제한).
final-regression.log: 정상 실행 권한에서 **Core137+Infrastructure77=214개 통과**.

새 시험: 기본 분류 순서/회차 종료/재진입/다음 회차, 실패→재시도→재시작→Undo.
기존 임시 CoreData/백업 시험 강화: 구형 회차를 완료하고 신형 회차를 저장한 뒤 비공개 패키지 생성·격리 검증·동일 문서 복구를 대조한다. 기존 백업 manifest 불변도 확인한다.
요구92/AC51 기준 해시와 Core43파일 경계, diff 검사 통과. 테스트 기대값 완화 없음.

## 미완료·한계
새 화면 미적용. 기존 화면의 복습 기한 안내·전체 초기화·명시적 회차 종료 UI는 새 디자인 계약으로 바꾼 것이 아니다. 일반 화면 이동 후 회차는 저장되지만 기존 ‘회차 종료’ 버튼은 별도의 종료 명령이다. 새 X/주기 재시작 UI로 간주하지 않는다.
새 주기 지속 저장 및 Start again 명령은 이번 연결에 포함하지 않았다. 기존 resetLearning은 기록 삭제 동작이므로 새 주기용으로 사용 금지.
실제 사용자 데이터·실기기·새 화면·모든 과거 백업 버전은 미검증. 사용자 저장소와 HTML, SwiftUI 화면을 변경하지 않았으며 커밋하지 않았다.
