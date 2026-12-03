# D79 — 동일 시점 수집과 비공개 내부 패키지

2026-11-04 / SRS v0.1.17. D79 내부 생성 범위 구현. 외부 내보내기·공유 UI·사용자용 백업 완료·D80 이후는 미구현이다. 암호화 정책 전 앱 전용 비공개 영역까지만 진행한다는 사용자 결정을 따른다.

## 구현과 데이터 보존

- BackupSnapshotSource / CoreDataSnapshotStore: 전체 Snapshot 행을 독립 reader context의 고정 query generation에서 읽는다. 일기→계획→초안을 각각 await하며 조립하지 않는다. 값·revision·ID를 보존하고 Operation 재시도 로그·OS 권한·인증 비밀은 수집하지 않는다. 두 SQLite 연결에서 묶음 저장이 반복되는 동안 세대가 섞이지 않는 시험을 수행했다.
- BackupSnapshot: 처리 중 pendingMedia가 있는 초안은 전체 준비를 보류한다. 실패한 처리 상태를 자동 완료/삭제하지 않는다. 저장 또는 사용자의 기존 재시도/취소 흐름으로 pending 상태가 해결된 뒤 다시 수집한다.
- BackupPayload: 기존 snapshot payload를 그대로 보존한다. 현재6개 고정 저장 ID와 draft scope만 허용하며 알 수 없는 레코드는 누락시키지 않고 오류를 반환한다. 기존 도메인 decoder를 재사용해 저장 schema와 초안 본문/첨부를 검증한다. 계획/일기 인덱스의 초안이 실제로 없으면 실패한다. 사진은 저장 일기·초안 첨부·초안 base 기록에서 수집하고 동일 경로의 다른 metadata는 거부한다. D70 순서·삭제 출처·미확인 순번·기록 날짜를 바꾸지 않는다.
- LocalBackupPackages: 새 작업 전용 `.partial-<UUID>`에 필수 JSON9개, 개인 사진, manifest를 작성한다. 실제 바이트를 다시 읽어 크기/SHA-256·manifest·사진 목록을 확인한다. 최종 저장 레코드 비교와 취소 확인 후 같은 root의 `<UUID>.kstbackup`으로 이동한다. 정상 목적지는 덮어쓰지 않는다. 반환형은 PreparedBackupPackage이며 사용자 백업 완료가 아니다.
- AppCompositionRoot: Application Support/KoreanSignsTravel/InternalBackups에 단일 exporter를 생성한다. UI 입력/학습·계획·일기·퀴즈·알림 설정의 저장 실패·진행 중 상태를 수집 전후에 확인한다. 초안 저장을 백업 메서드가 강제로 수행하거나 실패를 무시하지 않는다. preparePrivateBackup은 내부 호출 경로이며 버튼·공유창은 연결하지 않았다.

## 파일 형식 / D78과의 연결

데이터 JSON의 기본 envelope는 `{schemaVersion:1,snapshots:[StoredSnapshot]}`이다. snapshot의 key/revision/payload bytes를 보존한다. diaries 파일은 전체 DiaryBook 원문을 보존하고 deletedPlanSources 파일은 `{schemaVersion:1,records:[DeletedPlanSource]}` 투영으로 같은 세대의 삭제 출처를 명시한다. D80 복원 검증 때 두 표현의 일치도 확인해야 하며 지금 복원 로직을 만들지 않았다.

settings 파일은 `{schemaVersion:1,locale,snapshots:[notification settings]}`이다. locale은 같은 세대의 LearningDocument에서 읽으며 레코드가 없는 신규 사용자는 기존 앱 기본값 en이다. 아직 독립 저장 가게 collection이 없으므로 savedPlaces는 빈 snapshots를 명시한다. 현재 계획에 저장된 가게명/주소 등은 plans 원문에 그대로 포함한다. 새 저장 가게 저장 schema가 도입되면 매핑/시험이 필요하며 알 수 없는 키를 자동 제외하지 않는다.

콘텐츠 ID/버전은 앱 번들 manifest에서 가져오고 개인 사진 목록과 분리한다. 콘텐츠 실파일은 포함하지 않으며 오프라인 가능을 선언하지 않는다. 재생성 Book 출력·미완료 퀴즈·OS 권한·인증 정보는 파일 목록에 없다.

## 실패·변경·재시도 경계

| 상황 | 결과 / 보존 |
|---|---|
| 수집 때 사진 처리 중 또는 저장 미완료 | 준비 오류. 처리 상태/초안/원본 파일을 수정하지 않음 |
| 사진 prepare 실패 또는 참조 저장 실패 | 기존 pending과 정상 파일 유지. 해결 전 패키지 반환 없음 |
| 데이터 파일/사진 누락·크기/hash 불일치 | 작업 실패, 해당 작업의 partial만 정리 |
| 최종 비교 때 신규 키/삭제/수정/revision 변경 | dataChanged로 거부. 최신 상태로 다시 시작 |
| 쓰기·권한·공간 부족·취소 | 정상 패키지/원본은 그대로, 새 partial 정리. 정리 실패도 오류로 반환 |
| 프로세스 중단 후 partial 잔존 | 다음 시작/준비 시 예약된 `.partial-UUID`만 정리. 정상 `.kstbackup`은 유지 |
| 내부 발행 직후 취소 | 이미 검증·이동된 패키지를 반환. 취소 오류로 성공물을 삭제하지 않음 |
| 재시도 | 새로 수집·검증. 같은 ID의 미완료는 정리 가능, 이미 정상 발행된 ID는 덮어쓰기 거부 |

최종 비교 뒤 새 편집은 다음 수집 대상이다. 이전에 수집한 고정 세대와 독립 사진 바이트만 패키지에 들어가므로 이후 편집을 섞지 않는다. 장시간 앱 전체 쓰기 잠금은 추가하지 않았다. root는 composition의 exporter 하나가 소유하며 여러 exporter가 같은 디렉터리를 동시에 관리하도록 사용하지 않는다.

## 비공개 저장과 한계

폴더0700/파일0600, iOS `NSFileProtectionComplete` / `completeFileProtection`, OS 백업 제외 속성을 적용한다. 파일 앱 공개나 share sheet 연결이 없으며 데이터 내용·사진·초안 문자열 로그를 추가하지 않았다. 파일 쓰기는 작업별 새 폴더에서 수행해 기존 정상 파일에 atomic 덮어쓰기를 하지 않는다. 성공 시 임시 폴더는 rename되어 없어지고 실패 시 자기 폴더만 삭제한다. 강제 종료 순간에는 정리가 불가능하므로 다음 시작 때 정리한다. 정리 실패는 backupPreparationError로 보존하고 백업을 성공 처리하지 않되 일반 앱 이용은 막지 않는다.

이는 비밀번호 기반 백업 암호화가 아니다. 보호 정책/암호 분실/복구 사본 보관/콘텐츠 실파일 범위는 계속 미정이다. 사용자가 내보내는 완성 백업이나 AC-16/17/29 복원 검증 완료로 보지 않는다.

## 시험 근거

- 최초 snapshot/pending/export TDD는 새 타입·메서드 부재에 의한 컴파일 실패 후 구현했다. 별도 초기 실패 로그를 보존한다.
- 리뷰에서 발견한 인덱스 초안 누락/잘못된 일기 초안 본문은 런타임 시험2건 실패를 재현한 뒤 decoder 재사용·누락 검사로 수정했다. 과거 `{}` 시험 본문은 실제 schema에 맞는 synthetic 본문으로 교체했으며 실패 기대값은 약화하지 않았다.
- 추가 fixture의 TripCatalog 생성 API 오류로 컴파일 실패한 실행은 보존하고 기존 adding API로 수정 후 재실행했다.
- 최종 Swift165개: Core107 + Infrastructure58 통과. 실제 임시 SQLite/미디어 파일에서 사진 prepare 실패→백업 거부→사진 준비 성공→DB 저장 실패→백업 거부→저장 재시도→패키지 생성 경로를 수행했다.
- 정상 파일 보존·same-ID 덮어쓰기 금지·파일 변조·권한 거절·쓰기 실패·취소·신규 키 감지·미저장 상태 오류·중단 잔여물 정리·동시 요청/정리 거부·초안 base 사진 보존 시험 통과. 공간 부족/권한 오류는 주입했고 실제 디스크를 채우지 않았다. 중단 복구는 디스크에 중단 형태의 partial을 만든 재개 시험이며 실기기 강제 종료 시험은 아니다.
- 관련 격리 iPhone17Pro/iOS26.4 UI3개 동시 실행 통과: Home 이동, 계획 없는 하루 일기 저장/재실행, 사진 참조 저장 실패 후 재시도. 새 백업 UI 시험이 아니라 기존 시작/일기 회귀다. 시험 자료/UUID 저장소만 사용했다.
- 최신 Release generic iOS 빌드 통과(SDK27.2, 최소iOS17, CODE_SIGNING_ALLOWED=NO). 서명·실기기 실행과 구분한다.
- Python10개, Core39파일 Foundation-only, 요구사항90/AC49 매핑 검사 통과. 제품 인수와 구분한다.
- 코드 리뷰: writer context를 고정/복구하는 방식 대신 독립 reader를 사용해 정상 저장에 영향을 주지 않도록 했다. 백업 잔여물 정리 실패가 전체 앱 시작을 막지 않도록 오류를 분리했다. 파일 복사/검증/발행에 await 경계·취소·변경 감지를 확인했다.

실기기 잠금 상태의 파일 보호 실제 동작, 전원 종료, 대량 실제 사진의 메모리/공간 압박, 외부 파일 앱 권한·공유·복원은 미검증이다. 사용자 데이터에 대한 실행/복사/이전은 하지 않았다. 기존 E/F/G/H·Liquid Glass 실패/실기기 인수 대기는 그대로다. 원본 문서는 history/v0.1.16/, 로그는 verification/d79/에 보존한다. D80 이후는 진행하지 않는다.
