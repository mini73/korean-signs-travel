# D81~D85 비공개 복원 작업 기록

2026-11-05 / SRS v0.1.19. 외부 Files/공유 UI·암호화는 사용자 결정으로 보류한다. 내부 구현 성공을 사용자용 외부 백업/복원 완료로 표시하지 않는다. 실제 사용자 저장소에는 실행하지 않으며 임시 UUID 저장소만 시험한다.

## D82 — 전체 교체

LocalRestoreStore가 SnapshotStore/MediaFiles의 generation-bound client를 제공한다. 복원 중 새 읽기/쓰기/사진 작업을 거부하고 기존 작업이 진행 중이면 복원을 시작하지 않는다. 미리보기 뒤 양쪽 snapshot/manifest를 재검증한 후 쓰기 정지 상태에서 D81 복구 사본을 확보한다. 새로운 독립 DB에 원본 revision/payload를 그대로 설치하고 새 미디어 파일 전부를 검증한 뒤 포인터를 원자 rename한다. 기존 DB·사진·복구 사본은 삭제하지 않는다. 이전 client의 늦은 쓰기는 staleGeneration으로 거부한다.

포인터 준비의 실패는 rename 이전에 발생하도록 분리했다. 현재 구현의 원자성은 프로세스 중단 기준이며 물리 전원 손실·파일 시스템 손상까지 보장하는 시험은 아니다. D83에서 재시작 journal/복구 경계를 추가한다. 앱 연결은 D85 단계에서 수행한다.

TDD: 새 타입 부재로 red, 교체/원본 revision/늦은 쓰기 거부/재실행 시험 green. 전체 Swift186(Core119/Infrastructure67) 통과, 이어 미리보기 이후 현재 데이터 변경 거부 시험1개 통과. 초기 실패와 로그는 verification/d82에 보존한다. 기존 사용자 데이터·HTML·미커밋 변경·과거 실기기 실패/대기는 유지한다.

## D83 — 중단 복구와 되돌리기

교체 journal은 이전/새 세대와 검증 대상 snapshot 해시를 보존한다. 새 포인터가 발행되지 않았으면 이전 상태, 발행됐으면 새 DB/관계/사진/해시를 전수 검증한 상태만 활성화한다. 새 세대가 손상된 시험은 이전 정상 세대로 돌아갔으며 복구 사본으로 명시적 전체 교체하는 경로도 통과했다. 파일 접근 거부/취소는 손상으로 판단하지 않고 재시도를 위해 보류한다. journal 처리 전 일반 읽기/쓰기는 recoveryRequired로 차단한다.

최초 API 부재 red 후 교체 직전/직후 예외 주입 및 반복 재시작 green. Swift188(Core119/Infrastructure69) 회귀 통과 후 손상 새 세대/사본 되돌리기 시험1개 추가 통과. StorageProbe에 시험 전용 restore 모드를 추가했다. `/private/tmp/kst-private-restore-probe-UUID`에서 별도 프로세스를 실제 SIGKILL하고 두 번 재시작해 교체 전은 이전1행, 교체 후는 새0행을 확인했다. 두 강제 종료의 -9는 의도한 주입 결과다. iPhone 전원 손실·실기기 강제 종료 시험은 아니다. 근거: verification/d83/.

## D84 — 별도 저장소 왕복 대조
- 실제 임시 SQLite/미디어를 사용해 한국 여행·시간대, 독립/방문 일기, 사진 회전·바이트, 삭제 출처·생성순, 학습 평가/진도/Undo, 완료 퀴즈, 설정, 저장 초안의 모든 StoredSnapshot payload/revision/key를 복원→종료→재개→재백업 후 동일성 대조했다. 콘텐츠는 없는 팩의 참조만 유지하며 오프라인 자산 보유로 표시하지 않는다.
- `verification/d84/roundtrip-2.log`: 2 시험 통과. 첫 컴파일의 actor initializer 오류와 수정 전 원본 DB 누락 실패는 별도 로그에 보존했다.
- 리뷰 결함: 중단 journal만 남고 이전 DB가 없을 때 초기화가 빈 DB를 생성했다. 누락 DB를 거부하는 실패 시험 후, 기존 pointer/journal 존재 시 파일 존재를 필수로 검사하도록 수정했다. 사용자 DB를 시험하지 않았다.

## D85 — 비공개 앱 연결·알림·보안

- AppCompositionRoot의 모든 저장/사진 포트를 세대가 고정된 client로 연결했다. 시작 시 journal 복구를 마친 뒤 feature repository를 만든다. 내부 미리보기/명시 확인 메서드는 미저장/처리 중 상태를 거부하고, 교체 후 기존 세션·내비게이션을 폐기해 새 저장소에서 다시 읽는다. 외부 파일/공유 UI는 없다.
- 새 세대에 콘텐츠 참조와 알림 재조정 대기 표식을 함께 보존한다. 현재 OS 권한을 읽고 기존 NotificationSchedule/Reconciler로 미래의 유효한 대상만 예약한다. 권한을 복원하거나 자동 요청하지 않는다. 일부 예약 실패는 복원 DB를 되돌리지 않으며 표식을 유지해 시작/기존 알림 새로고침에서 재시도한다.
- 복구 사본의 쓰기 실패는 포인터 발행을 막고 정상 원본을 보존한다. 시험용 쓰기 경로 장애를 제거한 뒤 같은 preview 재시도/복구 사본 검증을 확인했다. 실제 디스크 전체 소진 시험은 아니다.
- iOS complete 보호/0700·0600/OS 백업 제외 적용된 비공개 파일을 사용한다. 시작 시 형식이 확인된 RestoreInputs/RestoreChecks 및 사본 preparation의 폐기 가능한 중간 복사본만 정리한다. 입력 백업·이전 세대·검증된 RecoveryCopies/preserved는 자동 삭제하지 않는다. 파일 보호의 실제 잠금 동작은 실기기 대기다.

### 최종 검증 근거

- Swift194개(Core119 + Infrastructure75) 통과: `verification/d85/swift-final.log`. 초기 D85 API 부재 실패, staging API 부재 실패, 앞선 red/컴파일 실패를 보존했다.
- 격리 iOS26.4 iPhone17Pro 시뮬레이터 `9C529880-D313-409C-B841-5EC4156E8A01`: 첫 묶음 일기/퀴즈/복원 Book3개, 최종 묶음 학습/알림 예약 실패·재시도/복원 Book3개 통과. 총5개 고유 시나리오, 복원 시나리오는 최종 변경 후 재검증했다. UUID 시험 저장소·합성 자료만 사용했다. 결과 `/private/tmp/kst-d85-ui.xcresult`, `/private/tmp/kst-d85-ui-final.xcresult` 및 verification/d85/simulator*.log.
- 현재 코드로 프로세스 SIGKILL 직전/직후 각각 주입 후 두 번 재시작 대조 통과: `process-kill-final.log`.
- Python10개, 요구90/AC49 매핑·기준해시, Core Foundation-only 경계 통과. iPhone Release 서명 제외 빌드 통과(`ios-release-final.log`); 설치/실기기 시험 통과를 의미하지 않는다.
- 시간 알림 시험은 고정 `2026-11-05T00:00Z` 및 종료 후 `2026-11-07T00:00Z`, 여행 Asia/Seoul로 실행했다. 기존 DST/시간대/누락 대상/삭제 알림 회귀도 Swift 전체 실행에 포함한다. UI 시험은 기존 각 fixture의 고정 날짜와 UUID 저장소를 재사용한다.

### 남은 인수 범위

외부 암호화/Files 가져오기·내보내기·공유, 콘텐츠 실파일 포함, 대용량 최대 규모/실제 ENOSPC·전원 손실·잠금 보호·OS 알림 전달은 미완료/미검증이다. 복구 사본은 자동 삭제하지 않으므로 공간 사용이 늘어난다. 저장 가게는 현행 native 계약이 빈 목록만 지원하며 실제 저장 가게 기능 완료로 보지 않는다. 기존 E/F/G/H의 실패와 수동·실기기 대기 기록을 유지한다. D86 이후는 진행하지 않았다.

## 커밋 후 리뷰 보완 — 복원 DB 보호

D85 커밋 c52f736 후 연결 경로를 재검토했다. SDK의 NSPersistentStoreCoordinator.h는 Core Data 기본 파일 보호가 completeUntilFirstUserAuthentication임을 명시한다. 생성 직후 파일 속성만 설정하는 것으로 재개방/새 SQLite 보조 파일까지 complete를 보장할 수 없어, 복원 세대의 모든 생성·재개방·롤백 경로에 NSPersistentStoreFileProtectionKey=complete를 명시했다. 기존 원래 DB의 기본 설정은 바꾸지 않는다. iOS에서 persistent store의 설정값도 즉시 확인한다.

새 옵션 부재로 실패한 시험(protection-red.log) 뒤 구현했으며, 최종 Swift195(Core119/Infrastructure76), 격리 iOS 복원 Book/사진/재실행 1개, 서명 제외 iPhone Release 빌드를 재검증했다(review-swift.log, review-simulator.log, review-release.log). 설정 적용/재개방 검증이며 실제 잠금 암호화 강도를 실기기에서 검증한 것은 아니다. 사진·본문·개인정보 로그는 추가하지 않았다.
