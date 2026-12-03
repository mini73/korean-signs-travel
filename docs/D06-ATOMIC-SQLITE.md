# D06 — 실제 SQLite 저장 기반

2026-11-01 (Asia/Seoul). SRS L-07/O-01/O-03 및 설계 §5의 원자 저장·revision·operationID 기반. D08 이후 기능은 포함하지 않는다.

## 구현 범위와 초기 스키마

하나의 Core Data coordinator와 private context queue가 단일 writer다. 관리 객체는 큐 밖으로 반환하지 않고 값 타입만 반환한다. Core에는 Core Data import가 없다.

초기 모델 `KSTSnapshotV1`은 Snapshot(key, revision, payload)과 Operation(key, request, receipt) 두 엔터티다. key는 각각 고유하며 namespace+안정 ID로 학습/여행/퀴즈를 분리한다. 여러 snapshot 변경과 작업 영수증은 한 context.save로 commit된다. 실패는 rollback한다. 예상 revision 불일치·같은 operationID의 다른 요청·중복 key/음수 revision은 거부한다. 같은 요청 재시도는 재시작 후에도 최초 영수증을 반환한다.

이는 **초기 원자 저장 봉투 스키마**이며 §7의 최종 Trip/Diary/Photo ERD 전체를 구현한 것이 아니다. 상세 업무 DTO·관계 검증·사진 파일 저장은 해당 후속 D 작업에서 연결한다. 현재 봉투는 명세의 관계/날짜/삭제 정책을 변경하지 않고 값 전체를 저장한다. 모델 버전이 다른 기존 DB는 명시적 마이그레이션 구현 전 거부하며 자동 삭제·재생성하지 않는다. 작업 영수증 정리 정책은 추가하지 않았으므로 이력 크기는 향후 실자료로 평가해야 한다.

앱은 Application Support/KoreanSignsTravel/native-v1.sqlite를 열고 성공 후 기존 제목을 표시한다. 실패 시 데이터 초기화 없이 안내·재시도를 제공한다. XCUITest는 DEBUG의 검증된 임의 UUID를 받아 별도 임시 DB를 사용하며 실제 사용자 DB를 초기화하지 않는다. 기존 앱·HTML 저장소를 자동 이관하거나 읽지 않는다.

## TDD로 발견·수정한 결함

1. 최초 타입 미구현 컴파일 실패와 Swift 6 전역 병합 정책 컴파일 오류를 실제 행동 실패와 구분했다. 인스턴스 오류 병합 정책으로 수정했다.
2. 빈 DB 생성 후 재열기 시험이 unsupportedSchema로 실패했다. 사용자 정의 metadata가 다음 저장 전에는 남지 않는 것이 원인이다. Core Data가 생성 시 저장하는 모델 버전 식별자로 검사해 동일 시험 통과.
3. 저장 직전 대기 중 취소 시험에서 2 assertions 실패: 취소 후 저장 성공·데이터 생성. 취소 handler와 잠금으로 보호한 신호를 writer 진입 및 save 직전에 확인하도록 수정해 동일 시험 통과. commit 이후 취소는 이미 저장된 사실을 실패로 바꾸지 않는다.

## 검증과 한계

SQLite 시험 10개: 닫기/재열기, 빈 DB, 중복 영수증 재시작, 여러 변경 rollback/재시도, operationID 오용/낡은 revision, 8개 동시 요청 중 1개만 commit, 실제 읽기 전용 DB save 실패, 손상 파일/미지원 버전 원본 유지, 취소 전·저장 대기 중 취소. 실제 임시 SQLite이며 in-memory 대역만의 결과가 아니다. 정상/실패마다 임의 합성 경로를 사용하고 시험이 만든 경로만 정리한다.

격리 simulator의 저장소 열기·앱 재실행 시험은 통과. 2026-11-02 최종 D06~D07 빌드의 실제 iPhone 17 / iOS 27.2 실행·재실행 1/1 통과(7.813초). 최종 실기기 결과는 D07 통합 결과 문서를 따른다. D06 최초 실기기 요청은 잠금 대기로 중단했으며 앱 assertion 실패로 세지 않는다.

근거: `/private/tmp/kst-d04-d07/`의 d06-red.log, d06-final.log(빈 DB 실패), d06-empty-reopen-fix.log, d06-cancel-red2.log(실제 취소 실패), d06-d07-cancel-fixed.log, D06-simulator.xcresult. 임시 로그는 영구 보존을 보장하지 않으며 개인 기기 원시 로그는 커밋하지 않는다.

실제 기기 전원 차단 중 쓰기·디스크 용량 부족·DB migration·사진 파일 원자성·전체 ERD 외래키 관계는 미검증/후속 범위다. 직렬 writer는 이 앱 구성 지점에서 한 인스턴스를 공유하는 전제이며 여러 프로세스/위젯의 동시 writer 지원을 추가하지 않았다.

D06만 분리한 임시 사본에서도 Core 20개+infrastructure 13개=33개 시험과 iPhone 대상 컴파일이 통과했다. 근거: d06-commit-check.log, d06-commit-app-build.log. 최종 실기기 결과와 구분한다.
