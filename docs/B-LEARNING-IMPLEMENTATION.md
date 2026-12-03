# B. 학습·복습·저장 구현 기록

승인 범위: D11~D20. 기준 SRS v0.1.8, 2026-11-02(Asia/Seoul).
D11 `c80f994`와 D29 `cf50758`은 재구현하지 않는다. C·D30 이후는 제외한다.
검수 제공 콘텐츠는 0건이며 시험 자료는 합성 자료다. 기존 미커밋 진행 기록은 보존한다.
작업 시작 전 714개 기존 파일 해시와 기존 staging을 `/private/tmp/kst-b/`에 기록했다.

## D12 — 복습 순수 규칙

- 사용자 확정: 알아요는 평가 시점부터 24시간 × 1/3/7/14일; 시계 역행은 기존 기한 유지·새 평가 허용·순번·안내; 다시 학습은 다음 세션 즉시 후보.
- SRS v0.1.7 및 기존 설계·계획·변경 이력을 `docs/history/v0.1.7/`에 원문 보존한 뒤 v0.1.8과 설계/계획의 관련 정책만 갱신했다.
- 검수 후보 ID에 한해 복습 5+신규 5/부족분 보충, 최대 10평가, 다른 카드 3평가 뒤/최대 2노출. 재노출이 밀어낸 신규 카드는 평가로 세지 않는다.
- TDD: 없는 타입으로 red → 63개 green. 추가 경계 시험에서 연속 횟수가 4로 잘리는 실패를 확인·수정했다. Optional Double/Int 비교 시험은 같은 기대 간격을 명시적 Double로 비교하도록 정정했다.
- 최종 전체 Swift 63개(Core36+Infrastructure27) 통과. 요구 추적·Core 경계 통과. 원본: `/private/tmp/kst-b/d12-{red,streak-red,final,verified}.log`.
- 실제 평가 저장/순번·역행 안내는 D13, Undo는 D14, 실제 화면은 D16 이후다. 제품/실기기 완료를 주장하지 않는다.

## D13 — 평가 원자 저장·입력 보호

- D12 커밋 `ba903ea`. D13은 기존 LearningStore에 이벤트/진도/큐/공개 상태/최신 Undo 후보를 한 번에 저장한다. 성공 후만 다음 카드로 바뀐다.
- revision·세션·간판 token과 저장 중 잠금으로 연속/중복/오래된 입력을 거부한다. 실패 중에는 원래 상태를 유지하고 동일 후보·작업 ID로 재시도한다. 성공 응답 유실 후 재시도/재시작도 중복 평가를 만들지 않는다.
- 시계 역행은 실제 시각과 증가 순번을 함께 기록하고 안내 상태를 반환한다. 다른 카드의 기한은 그대로다.
- TDD: 타입 없음 red → 전체 Swift 67개(Core40+Infrastructure27) 통과. 공개 전/확대 중 거부, 8개 동시 입력, 저장 실패/응답 유실/재시도·재조회 검증. `/private/tmp/kst-b/d13-{red,green,final}.log`.

## D14 — 최신 평가 Undo

- D13 커밋 `84df77b`. 최신 eventID만 취소 가능하며 이전 진도/기한/큐와 같은 카드의 공개 상태를 원자 복원한다. 이벤트는 취소 표시로 보존하고 studied 조회에서 제외한다.
- 다음 평가·세션 완료 뒤 오래된 Undo 및 같은 Undo 재사용은 거부한다. Undo 저장 실패 후 동일 후보 재시도도 검증했다. 언어 적용 시 만료는 D19에서 연결한다.
- 메서드 없음 red → 전체 Swift 69개(Core42+Infrastructure27) 통과. `/private/tmp/kst-b/d14-{red,green}.log`.

## D15 — 재시작·중단·학습 초기화

- D14 커밋 `531088d`. 단순 화면 이동은 세션을 끝내지 않는다. 명시 종료만 저장 후 큐/Undo를 닫고 기존 평가·진도를 남긴다. 학습 초기화는 학습 checkpoint만 교체하며 언어 선택은 유지한다.
- 실제 SQLite의 close/reopen, 초기화 전 저장 실패, 재실행 후 초기화 성공을 검증했다. 같은 UUID의 여행·퀴즈·초안 payload는 바이트/리비전 그대로다. 잘못된 학습 저장 자료는 빈 상태로 대체하거나 새 학습으로 덮어쓰지 않는다.
- TDD red → 전체 Swift 72개(Core43+Infrastructure29) 통과. 별도 StorageProbe 프로세스의 학습 저장→종료→재읽기→원래 카드 공개 상태 Undo까지 통과. `/private/tmp/kst-b/d15-{red,green,process-write,process-read}.log`.
- 프로세스 재시작은 정상 종료 후 재실행이며 전원 차단/저장 중 강제 종료 시험은 아니다.

## D16 — 카드 공개·스와이프 UI

- D15 커밋 `cacaf13`. Learn에 실제 후보·사진·공개/평가·Undo·실패/재시도를 연결했다. 가로 25% 기본안을 사용하며 수직 의도/공개 전/취소는 평가하지 않는다. SwiftUI GestureState는 종료·취소 때 끌기만 초기화하고 정상 onEnded에서만 평가한다. 접근성 동작·키보드도 같은 엔진을 호출하며 보이는 평가 버튼을 추가하지 않았다.
- 정상 앱은 검수 자료가 없어 기존 빈 상태를 유지한다. DEBUG UI 시험은 유효한 격리 저장소 UUID와 명시적 testOnly 팩/사진 환경 입력을 함께 요구하고 별도 임시 디렉터리에만 만든다. 기본 ContentPackLoader는 여전히 testOnly를 거부한다.
- TDD: Core 타입 없음 및 실제 시뮬레이터에서 `Learning start is missing` 실패 확인 → 전체 Swift 73개(Core44+Infrastructure29), 기존 UI 2개+새 공개/스와이프/재실행/Undo UI 1개 모두 통과.
- `/private/tmp/kst-b/d16-core-{red,green}.log`, `d16-ui-{red,green}.log`, `D16-{red,green}.xcresult`. iPhone17Pro/iOS26.4 격리 시뮬레이터이며 실제 iPhone/VoiceOver 실행 증거는 아니다.

## D17 — 사진 확대·초점·접근성 대체

- D16 커밋 `b08cf4f`. 사진 전체를 잘라내지 않고 맞추며 검수된 focus 위치에 읽기 영역 테두리를 표시한다. 확대는 별도 sheet의 pinch/scroll 및 접근 가능한 확대/축소 버튼으로 제공한다. 확대 sheet에는 평가 조작이 없고 Core도 확대 중 평가를 거부한다.
- 공개 전에는 접근성 공개 동작만, 공개 후에는 동일 평가 유스케이스의 접근성 동작을 제공한다. 보이는 평가 버튼은 없다. 1~4배는 구현 초기값이며 시각 디자인의 확정 수치로 승격하지 않는다.
- 실제 시뮬레이터에서 Zoom 버튼 없음 red → 확대 전후 숨김/공개·현재 간판·평가/Undo 불변 시험과 D16 카드/재실행 회귀 2개 통과. `/private/tmp/kst-b/d17-{red,green}.log`, `D17-{red,green}.xcresult`.
- VoiceOver 음성 사용성·하드웨어 키보드·실기기 멀티터치 감도는 미검증이다.

## D18 — 결과·복습 요약·Home 복귀

- D17 커밋 `291043c`. 현재/마지막 세션의 실제 평가·고유 간판·알아요·다시 학습 건수와 검수 후보의 남은 복습/신규/다음 기한을 표시한다. Undo는 결과에서 제외하고 방문 실적이나 숙련도로 환산하지 않는다. 명시 종료 확인과 Home의 저장된 세션 집계를 연결했다.
- Core red → 전체 Swift 74개(Core45+Infrastructure29) 통과. UI red는 종료 경로 없음. 최초 green 시도에서 확인창의 중첩 Button 때문에 시험 선택자가 실패했고, sheet 내부 첫 일치 대상으로 한정했다(집계 기대값 유지).
- 그 뒤 같은 시험이 Home 집계 없음으로 실패하여 실제 Home 표시/재진입 갱신을 수정했다. 동일 UI 시험 최종 통과. 기존 5개 화면 왕복 시험도 통과했다. `/private/tmp/kst-b/d18-core-{red,green}.log`, `d18-ui-{red,green,confirm-selector,home-refresh}.log`와 해당 xcresult.

## D19 — 언어·설정·초기화 안내

- D18 커밋 `e568ee1`. 언어는 저장 성공 후 적용하고 Undo를 만료한다. 같은 ID의 진도/이벤트는 유지하고 번역 누락 카드만 큐에서 제외·안내한다. 현재 카드가 그대로면 공개 상태를 유지한다. 재실행 시 저장 언어 복원, 초기화 취소/확인과 범위 안내를 연결했다.
- 일반 앱에서는 registry에서 검수/선택 승인된 UI 언어만 활성화한다. 현재 실제 검수 언어/콘텐츠가 없으므로 후보 4개는 비활성이다. 합성 UI 시험에서만 4개 언어 콘텐츠를 주입한다. 일본어/중문 실제 UI 번역을 제작·검수 완료로 표시하지 않는다.
- Core red → 전체 Swift 76개(Core47+Infrastructure29) 통과. 실제 시뮬레이터에서 설정 없음 red → 언어 적용·Undo 만료·재실행·초기화 취소/성공/재실행, D18 회귀 2개 통과. `/private/tmp/kst-b/d19-core-{red,green}.log`, `d19-ui-{red,green}.log`.
- G-10의 미완료 퀴즈 언어 적용 정책은 C 범위여서 확정/구현하지 않는다. B의 학습 언어 변경에는 이를 임의 승계하지 않는다. D96 신고 화면/전송도 범위 밖이다.

## D20 — 여행 진입·실패 보호·최종 통합 회귀

- D19 커밋 `357bb4f`. Learn에서 기존 Trip 화면 뼈대로 들어갔다 돌아오는 경로를 연결했다. 여행 생성/계획 추가(D30 이후/D34)는 추가하지 않았다. 읽기 이동과 재조회는 학습 checkpoint의 바이트·revision·공개·큐·Undo를 바꾸지 않는다.
- DEBUG의 명시적 UUID 격리 시험에서만 N번째 저장 실패를 주입한다. 실패 상태로 Trip 왕복→원래 카드/공개 복원→재시도 1회→다시 Trip 왕복→Undo→평가 0 결과까지 실제 UI로 검증했다. Release에는 이 실패 주입 코드가 없다.
- 무결성 시험의 최초 실행은 중첩 `#require` 매크로 컴파일 오류였다. 시험 표현을 분리한 뒤 알 수 없는 session 필드와 위조된 Undo 이전 진도가 허용되는 실제 실패 2개를 확인했다. 미지원 필드 거부와 마지막 이벤트를 재생한 Undo 일관성 검증으로 같은 시험을 통과시켰다.
- 추가 UI 시험으로 해시가 일치하는 비이미지 파일이 학습 후보로 나오는 실패를 재현했다. iPhone UI 경계에서 이미지 읽기/유효 크기를 확인하도록 보완하여 제외했다. 기존 실제 제공 자료/HTML은 바꾸지 않았다.
- 최초 실기기 전체 시험은 7개 중 5개 통과, 2개 실패였다. 실패 첨부의 접근성 트리에서 종료 버튼이 iOS의 `TopOverflowBarButtonItem`(More) 안으로 이동했음을 확인했다. 기기별 메뉴를 열지 않은 시험 선택 문제여서 앱 기능은 유지하고 시험이 More를 열도록 보완했다. 최종 전체 재실행 8개가 모두 통과했으며 단독 통과로 대체하지 않았다.

## 최종 검증 — 2026-11-02 (Asia/Seoul)

| 항목 | 결과 | 근거 |
|---|---|---|
| Swift 전체: 기존 D04~11/D29 + B | **78/78 통과** (Core48 + Infrastructure30) | `verification/b-learning/b-verified-core.log` |
| Python 검증 도구 | **10/10 통과** | `verification/b-learning/python-final.log` |
| 의존성/요구 추적 | Core15개 Foundation 경계, 요구90/AC49 연결·보존 해시 통과 | 같은 폴더 `boundary-final.log`, `contracts-final.log` |
| 최종 시뮬레이터 UI 전체 | **8/8 통과**, 143.912초 | `/private/tmp/kst-b/B-verified-simulator.xcresult` |
| 최종 실제 iPhone UI 전체 | **8/8 통과**, 153.776초; 설치·실행·재실행 포함 | `/private/tmp/kst-b/B-verified-iphone.xcresult` |
| iPhone Debug 서명 빌드 | 통과 | 실기기 test 명령 및 `b-final-device-build.log` |
| iPhone Release 컴파일 | 통과, 서명/배포 없이 빌드만 수행 | `/private/tmp/kst-b/b-verified-release.log` |
| 별도 프로세스 저장·재실행·Undo | 통과 | `verification/b-learning/final-process-{write,read}.log` |

환경: Xcode27.2/Swift6.4.2, 최소 iOS17 설정, iPhone17Pro/iOS26.4 격리 시뮬레이터 및 연결된 실제 iPhone17/iOS27.2. UI 시험마다 새 UUID 저장소와 합성 팩을 사용하며 재실행 시험 안에서만 같은 UUID를 재사용한다. 기기 시계/시간대/접근성 설정은 변경하지 않았다. UI 시험 시각은 실제 실행 시각이며 복습 경계는 Core 고정 Instant(기본 epoch 1700000000, 역행 1699000000)로 검증했다. 기존 D05의 자정·시간대/DST 행렬도 전체 회귀에 포함된다.

명령은 `swift test --package-path ios/Packages/TravelCore --scratch-path /private/tmp/kst-b/core`, `PYTHONPATH=scripts python3 -m unittest discover -s scripts/tests -v`, 두 verify 스크립트, 그리고 `xcodebuild -project ios/KoreanSignsTravel.xcodeproj -scheme TravelApp -destination <격리 simulator 또는 승인 iPhone> -derivedDataPath /private/tmp/kst-b/<Simulator 또는 Device> -resultBundlePath <고유 경로> test`다. Release는 `-configuration Release -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build`로 확인했다.

실패 이력·최종 요약은 `verification/b-learning/test-evidence.txt`, 전체 원본 로그의 해시는 `log-index.json`에 보존한다. 기기/서명 정보·실패 첨부를 포함한 원본은 `/private/tmp/kst-b/`에만 남겼으며 임시 파일의 장기 보존은 보장하지 않는다. 제품 전체 AC 완료와 이번 B 기능 시험을 구분한다.

## 보존·미완료·재개 경계

- 기존 korean-signs·HTML·실제 제공 manifest/locale registry·사용자 저장소는 변경하지 않았다. 714개 시작 파일을 대조했고 SRS v0.1.7과 설계/계획/변경 이력의 원문 보존 해시가 일치한다.
- 기존 미커밋 `docs/IMPLEMENTATION-PROGRESS.md`의 종료 기록과 상위 저장소 staged gitlink는 그대로 두었다. 작업 중 발견한 Xcode `project.pbxproj`의 미커밋 형식 변경은 plist 내용이 동일함을 확인했으며 덮어쓰거나 이번 커밋에 포함하지 않았다. 발생 주체는 단정하지 않는다. 최신 B 상태는 이 기록을 따른다.
- B의 D12~D20 기능 코드는 구현·검증했으며 D11은 기존 완료본을 재사용했다. 실제 검수 사진/종류/뜻/권리 자료와 영어 포함 기본 4로케일의 UI·콘텐츠 검수가 없어 **실제 제공 팩/다국어 출시 승인은 미완료**다. 일반 앱의 학습 자료는 0건이고 Release manifest도 비어 있음을 확인했다. 필요한 자료는 D04 콘텐츠 문서의 공급 목록을 따른다.
- 실물 VoiceOver 사용성·하드웨어 키보드·실제 통화/시스템 터치 취소·비행기 모드·iOS17 런타임·대규모 검수 팩 성능·저장소 소진/전원 차단은 미검증이다. 취소/접근성 대체 코드·순수 경계 시험 통과를 수동 시험 완료로 바꾸지 않는다.
- B의 복습 시간 정책은 이번 답변으로 확정됐다. 미완료 퀴즈의 언어 변경(G-10)은 C 착수 시 별도 결정 사항이다. C(D21~28), D30 이후, 신고 전송(D96), 실제 계획 추가 연결(D34)은 진행하지 않았다.

| 작업 | 커밋 |
|---|---|
| D12 | `ba903ea` |
| D13 | `84df77b` |
| D14 | `531088d` |
| D15 | `cacaf13` |
| D16 | `b08cf4f` |
| D17 | `291043c` |
| D18 | `e568ee1` |
| D19 | `357bb4f` |
| D20 | 이 기록을 포함하는 `feat(travel): verify D20 learning navigation and integrity` 커밋 |
