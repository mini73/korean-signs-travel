# D07 — 기능별 저장 경계와 통합 결과

2026-11-01 (Asia/Seoul). SRS L-07·Q-02·O-01/O-03, 설계 §5/6의 저장 완료 후 전이·재시작 조회 계약. D08 이후 미착수.

## 구현

- LearningStore / TravelStore / QuizResultStore의 별도 포트와 repository. 실제 저장은 같은 D06 어댑터를 공유하지만 feature는 자기 namespace에만 쓰는 포트를 받는다.
- 퀴즈의 학습 조회에는 쓰기 메서드가 없는 StudiedSignQuery만 제공한다. 학습 갱신이 같은 UUID의 여행/퀴즈에 전파되지 않는다.
- LearningCheckpoint는 events·progress·queue·session·undo·studiedSignIDs를 한 번에 직렬화한다. 불완전한 JSON·미지원 버전은 저장 전에 거부한다. 재시도는 동일 operationID·원래 예상 revision·동일 후보를 사용한다.
- TravelCheckpoint는 여행 그래프 전체, QuizCheckpoint는 완료 결과 묶음을 원자 단위로 다룬다. 날짜·삭제 출처·일기 관계 필드를 임의 변환하지 않는다.
- UI 적용 전 중단되면 load로 commit된 상태를 재조회한다. 저장 실패를 새 빈 상태로 바꾸지 않으며 오류는 호출자에게 전달한다. 같은 작업의 재시도는 최초 결과를 반환하므로 최신 상태가 필요한 재진입은 load를 사용한다.
- AppCompositionRoot는 raw 저장소를 feature에 공개하지 않고 좁은 포트들을 구성한다. 서버/계정/동기화/outbox 없음.

**범위 한계:** 이번 checkpoint의 내부 JSON은 버전 있는 직렬화 경계다. 학습 판정/큐·Undo 규칙, 완료 퀴즈 20회 유지 규칙, 여행 상세 DTO/ERD 참조 무결성, 일기·초안·미디어 업무 로직을 완성한 것이 아니다. 그것들은 D11~15/D25/D33 이후 및 D08~09의 해당 작업에서 연결·검증한다. 날짜/삭제 관계가 포함된 합성 JSON 왕복은 실제 일기 삭제 기능의 통과 증거가 아니다.

## 시험

| 구분 | 결과/검증 범위 |
|---|---|
| D07 red | 미구현 타입에 따른 컴파일 실패 확인 후 구현. 실행 assertion 실패와 구분 |
| D07 Core Fake | 2개 통과: 같은 저장 포트에 write 실패 주입·오류 전달, 불완전 학습 묶음은 저장 호출 전 거부 |
| D07 실제 SQLite | 3개 통과: 학습 묶음 전체 rollback·재시도·재조회, 기능별 namespace 및 읽기 전용 학습 조회, 손상/미지원 checkpoint를 빈 상태로 은폐하지 않음 |
| 전체 Swift 시험 | Core 22 + infrastructure 16 = 38개 통과. 날짜 매개변수 5행+6행 포함. 이전 D03 6개 및 모든 D04~06 시험 함께 실행 |
| 기존 Python 검증 도구 | 10/10 통과, Core Foundation-only import 검사 통과 |
| 요구·원본 검사 | 요구 90개·AC 49개 연결 및 기준 해시 일치. 제품 AC 전체 실행 완료를 뜻하지 않음 |
| 별도 프로세스 재시작 | StorageProbe write 프로세스 종료 후 새 read 프로세스가 전 필드·revision=1을 확인하고 같은 operationID를 재시도해 중복 없음. 합성 데이터만 사용 |
| simulator | 최종 D07 구성으로 실행·종료 후 재실행 1/1 통과 (D07-simulator.xcresult) |
| 실제 iPhone | D04/D05 및 2026-11-02 최종 D06~D07 빌드의 실행·재실행 1/1 통과(7.813초). 격리 DB 사용. 앞선 잠금 대기/중단은 별도 환경 이력으로 유지 |

StorageProbe는 Tests/ 아래 별도 실행 target이며 앱 라이브러리 제품의 의존성이 아니므로 iPhone 앱에 포함하지 않는다. write는 이미 존재하는 경로를 거부한다. 검증 DB는 `/private/tmp/kst-d04-d07/restart-probe.sqlite`이며 사용자 저장소가 아니다. 정상 프로세스 종료/재시작 시험이지 commit 도중 강제 전원 차단 시험이 아니다.

## 재실행·근거

```sh
swift test --package-path ios/Packages/TravelCore --scratch-path /private/tmp/kst-native-tests
PYTHONPATH=scripts python3 -m unittest discover -s scripts/tests -v
python3 scripts/verify_core_boundary.py
python3 scripts/verify_contracts.py
```

Xcode project/scheme은 기존 KoreanSignsTravel/TravelApp을 유지한다. iPhone 최소 지원 17, 확인 SDK/Xcode 27.2, simulator iOS 26.4, 연결 실기기 iPhone 17/iOS 27.2. 테스트 시각/시간대는 TravelDateTests의 고정 입력이며 저장 시험 UUID/DB 경로는 매번 새로 생성한다. 실제 사용자 자료를 fixture로 복사하지 않는다.

로그: `/private/tmp/kst-d04-d07/all-native-tests.log`, d07-red.log, d07-process-write.log, d07-process-read.log, D07-simulator.xcresult, D07-final-device.xcresult, d07-final-device.log. 임시 경로의 영구 보존은 보장하지 않는다.

## 남은 사항

- D04 실제 검수 콘텐츠 0건. 사진/권리·원문/종류/focus·4로케일 번역·퀴즈/정답 검수 자료가 필요하다. 시험 합성 자료를 실제 제공 자료로 승격하지 않았다.
- iOS 17 실제 런타임·다른 기종·실제 비행기 모드·저장 공간 부족·전원 차단·VoiceOver·미디어/알림/복원은 미검증.
- D08 이후 기능은 구현하지 않았다. 제품 화면/학습/여행 완성 상태가 아니며 기반 저장 계약만 제공한다.

## 최종 통합 상태 — 2026-11-02 (Asia/Seoul)

- 실기기 잠금 해제 후 최신 코드로 새 서명 빌드·설치·실행·재실행이 통과했다. 기존 잠금 대기 요청의 중단은 앱 assertion 실패나 통과로 세지 않는다.
- D04 실제 콘텐츠 공급만 미충족이며 D05~D07 승인 범위의 기반 코드·검증을 마쳤다. D08 이후 미착수.
- 최종 앱 UI는 저장소 열기와 기존 앱 이름, 열기 실패 시 안내/재시도만 제공한다. 학습·여행 업무 화면을 완성한 것으로 표시하지 않는다.
- 작업 단위 커밋을 위해 D06 코드만 포함한 임시 사본의 패키지 시험 33개·iPhone 컴파일도 별도 통과했다. 이는 최종 실기기 시험을 대체하지 않는다.
- 원본 검증: 시작 시 616개 여행 파일 중 기존 변경은 승인된 CHANGELOG·네이티브 구성/코드 6개뿐, 누락 0. SRS·기존 설계/계획서·HTML 전체 불변. 레거시 31개 추적 파일과 Git 상태·기존 staged gitlink 불변. 실제 사용자 저장소는 fixture로 읽거나 초기화하지 않았다.

커밋: D04 `afc10c3`, D05 `2913e76`, D06 `755587d`, D07은 이 문서를 포함하는 변경 묶음이다.
