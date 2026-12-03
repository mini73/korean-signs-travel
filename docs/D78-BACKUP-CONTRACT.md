# D78 — 백업 manifest·범위·파일/ID 계약

## 2026-11-09 보완 — 계획 사진·휴지통 호환

외부 manifest `formatVersion=1`과 필수 파일/해시/ID 검증을 유지한다. 계획 payload 내부 PlanBook은 v1을 엄격히 읽으며, v2에서 `trashedPlans`, `representativePhotos`, `pendingPhotoRemoval`, `lastSequence`를 필수로 보존한다. 새 파일의 내용을 기존 구버전 앱이 읽는 역방향 호환을 보장하지 않는다. 기존 백업은 수정하지 않는다.

- 대표 사진은 활성/휴지통 계획 ID 소유이며 일기 사진과 별개다. 실제 참조 파일은 개인 미디어 manifest에 포함하고 중복 파일은 한 번만 포함한다. 휴지통 계획과 삭제 출처의 ID·여행·문맥·날짜·생성순을 대조한다.
- 정리 대기 목록은 재시도를 위한 정보다. 목록만 참조하는 이미 제거 가능한 파일은 필수 미디어로 다시 백업하지 않는다. 다른 일기/초안/대표 사진이 실제 참조하면 반드시 포함한다.
- 완전 삭제 후 최소 출처·일기·기록 순서는 남고 복원용 계획/전용 대표 사진은 현재 저장소에서 제거 대상으로 처리한다. 계획 편집 초안에 남은 복원용 사본도 닫고 비운다. 일기 초안과 첨부는 유지한다.
- `lastSequence`는 이번 형식에서 관찰/보존한 마지막 계획 생성순이다. 이후 완전 삭제에도 재사용하지 않는다. 기존에 사라진 순번을 추정하거나 과거 기록을 재정렬하지 않는다.
- 복원은 기존 비공개 staging/검증/복구 사본/전체 교체를 재사용한다. 과거 외부 백업·내부 복구 사본의 자동 삭제나 외부 UI 연결은 하지 않는다.

실제 임시 저장소의 v1 검증, 휴지통+사진 v2 생성/검증/전체 복원, 실패·중복 재시도, 일기/학습/Quiz/설정 보존을 실행했다. [보고서](../verification/learn-trip-bundle/REPORT.md). 아래 D78 당시 범위는 역사 기록이다.

2026-11-04. 사용자 승인 D78만 구현한다. SRS v0.1.16 B-02 범위는 확정됐으며 D06 저장/미디어 및 D50 두 일기 모델을 재사용한다. D77 최종 인수 미완료는 그대로이며 이 순수 계약 작성의 선행 조건은 아니다. D79 이후·Liquid Glass 본격 적용은 미착수다.

## 구현 경계

`BackupManifest`는 부작용 없는 Codable 값이다. `formatVersion=1`, 백업 UUID, 생성 시각, 필수 데이터 파일9개, 개인 미디어 목록, 콘텐츠 ID/버전 참조를 담는다. 생성 시각은 원본 절대 시각이며 기록의 현지 날짜/시간대를 변환하지 않는다. 실제 파일 생성·DB snapshot 수집·staging·복원·화면 연결은 없다. 저장소 schema나 기존 파일을 변경하지 않는다.

각 데이터 파일은 `category/path/schemaVersion/byteCount/sha256`를 가진다. 경로는 아래 고정 경로이며 빈 데이터도 유효한 JSON 파일로 명시한다(누락으로 표현하지 않는다). SHA-256 소문자64자리·양수 크기·양수 개별 schema를 명세한다. formatVersion은1만 수용한다. 개별 payload schema의 실제 지원/변환과 바이트 해시 대조는 D79/80 책임이다.

| 필수 파일 | 보존할 데이터/ID 계약 |
|---|---|
| data/trips.json | 여행·하루 ID, 기간/완료 상태, 현지 날짜, 선택 시간대 및 누락/미확인 상태. 재생성/추정 금지 |
| data/plans.json | 계획 ID/tripID, 저장된 예정 날짜/시각, 원래 sequence, 원문 필드·가게 연결 |
| data/savedPlaces.json | 저장 가게 ID·원문 정보·계획 연결. 레코드가 없으면 명시적 빈 데이터 |
| data/learning.json | 기존 학습 checkpoint의 진도·평가·순번·복습 기한·세션/Undo 등 저장 상태. 복습 기한 재계산 금지 |
| data/completedQuizzes.json | 완료 이력과 기존 ID/순서. 미완료 회차는 제외 |
| data/settings.json | 저장되는 앱 언어/방문·저녁 알림 설정 등. OS 알림 권한·인증 비밀은 제외 |
| data/diaries.json | 독립 하루/방문 일기의 별도 id·tripID·planID·기록 날짜·본문·사진 순서/회전, 기존 records 배열순 및 draftIDs |
| data/deletedPlanSources.json | 원래 계획 ID·여행 ID·삭제 출처 문맥·optional creationSequence. 없는 순번은 추정하지 않음 |
| data/drafts.json | 모든 저장 초안 ID/대상/날짜/revision/payload/첨부/pendingMedia 상태. 저장 완료 기록으로 승격하지 않음 |

기존 aggregate를 분해/수집하는 실제 adapter는 D79 작업이다. 특히 DiaryBook의 records/draftIDs/deletedPlans를 원자적인 동일 snapshot에서 수집해야 한다. 위 범주들은 새 도메인 엔터티를 만들지 않는다. 이 단계의 manifest 검증만으로 JSON 본문에 제외 데이터가 없는지 검사됐다고 주장하지 않는다.

개인 사진은 기존 `MediaReference` 계약의 `media/<UUID>` 경로·checksum·byteCount·mediaType을 그대로 사용한다. 일기와 초안에 같은 파일이 여러 번 참조돼도 파일 목록에는 한 번만 둔다. `validateMediaReferences`는 호출자가 수집한 참조 전부가 목록에 동일 메타데이터로 존재하는지 확인한다. 실제 첨부 누락 여부는 D79 수집과 D80 본문 대조까지 필요하다. 처리 중 사진의 완료 여부를 임의 추정하지 않으며 pending 상태를 보존한다. 처리 중 내보내기 경계는 D79에서 검토한다.

콘텐츠 참조는 manifest의 `contentReferences`에 팩 ID/버전으로 따로 둔다. 개인 사진 목록에 콘텐츠 팩 자산을 섞지 않는다. 이 버전에는 콘텐츠 자산 category가 없으며 정책 결정 전 이를 추가하지 않는다. `contentAvailability`는 항상 `requiresAssetVerification`이다. 실제 자산이 없는 복원 결과를 오프라인 사용 가능으로 표시할 수 없다.

D70: 원래 생성순을 유지하고 순번 없는 기존 방문 기록은 기존 배열순 및 nil을 보존한다. 날짜/ID로 배열을 재정렬하거나 순번을 채우지 않는다. 계획이 없어도 보존된 방문 일기는 유효하며 계획/알림을 되살리지 않는다. 교차 파일 소유권/ID 연결 검증은 D80의 책임이다.

## 포함·제외 및 미정

포함: 위9개 범주·개인 실제 사진·콘텐츠 ID/버전 참조. 제외: OS 권한·인증 비밀·미완료 퀴즈·재생성 가능한 Book 출력. 미정: 암호화·암호 분실·복구 사본 보관 기간/위치·콘텐츠 실파일 포함·파일 크기/호환 지원 정책. 형식1의 파서가 미래 버전을 거부하는 것은 장기 호환 정책 확정이 아니다.

## 검증·리뷰

- TDD: 최초 실행은 컴파일러 캐시 권한 오류로 시험 시작 전 중단됐다. 권한 확보 후 새 타입 없음으로 컴파일 실패(red-compiler), 구현 후 통과했다. 사진 참조 검사 추가도 없는 메서드의 컴파일 실패(review-red) 후 구현했다. 런타임 결함 재현과 구분한다.
- 신규6개: 전체 범위 round-trip, 필수9개 각각 누락/중복 거부, 제외 category/경로/미지원 형식 거부, 파일 metadata/중복 콘텐츠 참조 거부, 사진 참조 누락/불일치, D70 생성순·legacy 배열순/nil 보존.
- 전체 Swift151개(Core101 + Infrastructure50) 통과. 기존 실제 임시 SQLite/미디어·초안·학습·퀴즈·Book 회귀 포함. 사용자 저장소 사용 없음.
- Release generic iOS 빌드 통과(SDK27.2, 최소iOS17, 서명 없이 컴파일). 실기기 설치/실행 증거는 아니다.
- Python10개, Core36파일 Foundation-only, 요구사항90/AC49 매핑 검사 통과. 매핑 검사는 제품 인수가 아니다.
- 코드 리뷰: immutability/decoder 재검증/고정 경로/목록 중복/참조 검사/기존 MediaReference 재사용 확인. DB·UI 호출부가 없어 새 effect port나 adapter를 추가하지 않았다. hash 모양 검사와 실제 파일 무결성 검사, 내용의 필수 포함과 목록 선언을 구분했다.
- UI 변경이 없어 시뮬레이터 UI·실기기 시험은 재실행하지 않는다. 기존 E/F/G/H 및 Liquid Glass의 실패/미검증은 그대로다. AC-16/17/29 실제 백업→복원은 미수행이며 통과 처리하지 않는다.

원본 문서4개와 해시는 docs/history/v0.1.15/, 시험 로그는 docs/verification/d78/에 보존한다. 이전 Liquid Glass 문서 미커밋 작업과 project.pbxproj 변경 및 상위 저장소 staged korean-signs는 이번 작업에 포함하지 않는다. D79 이후 승인 전 실제 내보내기/복원은 진행하지 않는다.
