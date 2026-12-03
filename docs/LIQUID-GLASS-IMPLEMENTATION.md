# Liquid Glass 최소 적용 — 2026-11-04

사용자 승인 범위는 공통 시스템 내비게이션과 기존 사진 확대·닫기의 최소 적용이다. 현재 NavigationStack 이동 구조를 유지하고 Trip 날짜 컨트롤·하단 탭 변경·D78 이후 기능 개발은 보류한다. 기준 SRS v0.1.15 L-01/02/06/07, UX-03 및 접근성 요구를 보존하며 제품 정책/AC ID 변경은 없다.

## 변경

- 공통 NavigationStack/toolbar/sheet와 시스템 공유창은 기존 네이티브 효과를 그대로 사용한다. 배경을 덧씌우거나 새 탭 구조를 만들지 않는다.
- 학습/독립 퀴즈가 공유하는 LearningPhotoZoom의 하단 확대·축소 조작 묶음에만 iOS26+ regular Liquid Glass를 적용한다. 사진·간판·읽을 대상 표시는 변경하지 않는다.
- iOS17/18을 포함한 iOS26 미만, 투명도 줄이기 또는 대비 증가에서는 동적 시스템 불투명 색상과 테두리로 대체한다. 효과는 한 묶음에만 적용하며 커스텀 모핑·반짝임·반복 애니메이션은 추가하지 않는다.
- 확대·축소는 최소44pt, 큰 글자/긴 문구로 가로 배치가 맞지 않으면 세로로 배치한다. 100~400% 확대 상태를 접근성 값으로 제공하고 한계에서 해당 버튼을 비활성화한다.
- 닫기는 시스템 toolbar의 X 아이콘이며 기존 현지화 접근성 이름을 유지한다. 제목을 inline으로 두어 큰 글자에서 기존 large 제목 잘림을 줄인다. 사진 확대 시 학습 뜻 공개·평가·퀴즈 선택 기회를 바꾸지 않는다.
- UUID 시험 저장소에서만 활성화되는 DEBUG 전용 불투명 표현 시험 경로를 둔다. Release에는 제외된다. OS 버전 에뮬레이션이 아니라 같은 fallback View의 동작 시험이다.

근거: [Apple glassEffect](https://developer.apple.com/documentation/SwiftUI/View/glassEffect(_:in:)), [Reduce Transparency](https://developer.apple.com/documentation/swiftui/environmentvalues/accessibilityReduceTransparency). 최소 지원 iOS17은 그대로다.

## 검증 방식과 초기 실패

격리 iPhone17Pro/iOS26.4 시뮬레이터, 새 UUID 저장소와 합성 간판 자료를 사용한다. OS 실행일2026-11-04/Asia/Seoul이며 이 변경은 시각·날짜 계산에 의존하지 않는다. 사진 제어 시험은 확대 경계/비활성 상태/접근성 값/닫기/재실행 후 원래 카드와 뜻 비공개 상태를 대조한다. 기존 공개 상태·퀴즈 완료 저장/재실행·Home 각 기능 이동 회귀를 함께 수행한다.

1. red: 새 접근성 제어 시험이 zoom-out 식별자를 찾지 못해 실패했다. 기존 버튼 자체가 없었다는 뜻은 아니다.
2. 첫 구현 시험: 기존 회귀는 통과했으나 시스템 닫기 버튼의 AX 사각형 높이가36pt여서44pt 검사가 실패했다. controlSize(.large)로도 같았다. 두 실패 로그는 보존한다.
3. AX 사각형을 실제 터치 영역과 동일하게 간주한 시험 한계를 수정했다. 커스텀 확대·축소 버튼은44pt 사각형을 검사하고, 시스템 닫기는 중심의 위/아래21pt 지점을 각각 실제 탭하여 화면이 닫히고 원래 학습으로 복귀하는지 검사한다. 단순히 허용 수치를36으로 낮추지 않았다.
4. 큰 글자 캡처에서 large 제목 잘림을 발견해 inline 제목과 현지화 이름을 가진 X 닫기로 보완했다. 원래 화면 이동/저장 동작은 유지한다.

## 한계와 보존

설치된 시뮬레이터 런타임은 iOS26.4만이다. iOS17/18 실제 실행, 실기기 VoiceOver 낭독/OS 접근성 설정 전환, 야외·다크 모드 대비 측정, GPU/발열/프레임 성능은 미검증이다. 불투명 fallback 및 큰 글자 자동 시험이 이 항목의 통과를 뜻하지 않는다. 실제 사용 사진과 사용자 저장소는 사용하지 않는다.

기존 HTML·Trip 날짜/하단 탭·Core/저장 모델은 수정하지 않는다. 기존 project.pbxproj 사용자 변경과 상위 저장소 staged korean-signs 항목을 그대로 보존하며 이번 커밋에 포함하지 않는다. E/F/G/H의 실기기 대기와 실패 기록도 그대로 유지한다.

## 최종 결과

- Swift Core95 + Infrastructure50 =145개 통과. 임시 Core Data/사진 저장소 기존 회귀 포함.
- Python10개, Core 의존성 경계35파일, 요구사항90/AC49 연결 검사 통과. 연결 검사는 제품 인수 통과가 아니다.
- 최종 격리 UI4/4 통과: Home 각 기능 이동, 퀴즈 완료/사진 닫기/재실행 이력, 새 사진 접근성·확대 경계·fallback, 기존 뜻 공개/비공개 사진 확대. 2026-11-04 01:20:43 종료,109.8초.
- Release generic iOS 빌드 통과(SDK27.2, 최소iOS17, CODE_SIGNING_ALLOWED=NO). 서명·실기기 설치 검증이 아니다.
- 최종 합성 사진 캡처2개를 직접 검토: inline 제목/X 닫기, 일반 가로 glass 및 큰 글자 세로 불투명 제어의 잘림 없음. 실제 사진 대비/성능 검증과 구분한다.
- 코드 리뷰: 공유 호출부 Learn/Quiz, 저장 상태·화면 복귀 영향, iOS availability, Release 시험 플래그 제외를 확인했다. 저장/라우팅 코드 변경 없음.

압축 원본 로그와 최종 캡처는 `verification/liquid-glass/`에 보존한다. 초기 red/green/close-size 실패와 최종 통과를 분리한다. 원본 xcresult는 `/private/tmp/kst-glass/`에 남겨 두며 임시 경로의 영구 보존은 보장하지 않는다.
