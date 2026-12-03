# 나윤 발음 후보 — 실제 생성, 정식 승인 아님

사용자가 무료 크레딧 내 실제 생성을 승인한 후보 13건이다. 선택한 voice ID `tc_6aab6f4f07622ec83b7ec21a`의 공식 상세 이름은 Nayoon/나윤이며, 조회 시 지원 모델은 `ssfm-v31`이었다. `ssfm-v30`으로 임의 호출하거나 다른 목소리로 대체하지 않았다.

- 13개 요청, 한국어 원문 38문자. 먼저 약국 1건 생성 후 Mac 오디오 재생 명령 성공을 확인하고 나머지 12건 생성.
- 무료 API 계정: 생성 전 15,000/0, 생성 후 사용 38·잔여 14,962 크레딧. 결제·요금제 변경 없음.
- PCM WAV 13개, 총 1,420,592바이트. 파일/요청/간판 ID/원문/버전/해시를 대조하여 `app-development`에 연결.
- `source=api-page`, SDK의 `generatedBy=codex`(요청 attribution의 `generated_by`) 유지. API 키는 파일·메타데이터·앱에 포함하지 않음.
- `.pending.json`은 요청 중단·응답 유실 시 자동 재생성을 막는 이력이다. 성공 후에도 삭제하지 않았다. 각 `.json`의 generated-unreviewed 및 WAV 해시가 성공 파일 근거다.

실제 생성·디코딩·재생 명령 성공은 **발음의 자연스러움에 대한 사람 청취 검수와 다르다**. 모든 음성은 `reviewed=false`, `approved=false`로 유지한다. 사진·번역·문항·권리 승인도 별도이며 이 작업으로 승인하지 않았다.

무료 플랜은 비상업적 사용과 출처 표시가 필요하다. 시험 앱에는 AI 음성 생성 서비스, Nayoon, Typecast URL을 표시한다. 상업 출시 전 이용 조건과 콘텐츠 승인을 별도로 확인한다.

- 공식 조건: https://typecast.ai/pricing/api/
- 출처 표시: https://typecast.ai/guideline/
- 실행 증거: `../../../verification/final-readiness-20261111/REPORT.md`

정식 Release 콘텐츠 팩은 변경하지 않았다. 후보 음성은 메인 앱의 명시적인 Debug 후보 경로에서만 재생한다.
