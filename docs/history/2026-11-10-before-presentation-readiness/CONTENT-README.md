# 후보 콘텐츠·Typecast 발음 도구

이번 도구는 앱 밖의 오프라인 자산 준비용입니다. 앱에는 API 키나 Typecast 호출을 넣지 않습니다. 기존 구 프로젝트의 생성 스크립트/설치된 공식 SDK를 읽기만 하고 별도 도구로 구현했습니다. 구 스크립트는 기존 프로젝트 전용 저장 경로와 자동 생성 절차를 갖고 있어 이번 승인 경계에 그대로 실행하지 않습니다.

## 현재 상태
- 실제 TTS/계정 API 호출 0회, 생성 음성 0개.
- 후보 9표현, 중복 제거 후 9요청/21문자. 실제 API 요금·잔여량·나윤 ID 미확인.
- `ssfm-v30`, `kor`는 공식 규격에서 확인. 나윤은 실제 인증된 voice 목록의 `voice_name.kor == 나윤`과 모델 일치가 필요합니다. 예제 ID로 대체하지 않습니다.
- API 키는 TYPECAST_API_KEY 환경변수. 이 작업에서 인증 정보가 없어 read-only 계정/voice 조회도 하지 않았습니다. 키를 채팅에 보내지 마십시오.
- SDK: 기존 설치된 `@neosapience/typecast-js` 0.4.15 재사용. 다른 환경에서는 TYPECAST_SDK_PATH로 설치된 공식 SDK 경로를 지정합니다. 자동 설치하지 않습니다.

## 미호출 검사
프로젝트 루트에서:
```sh
node scripts/content/typecast-audio.mjs --dry-run content/candidates/legacy-nine/manifest.json
node --test scripts/content/audio.test.mjs
```
모의 시험은 fetch와 클라이언트를 가짜 응답으로 바꿉니다. 조작된 무음 PCM은 형식 검사 자료이며 발음이 아닙니다.

## 실제 생성 전 승인 절차
1. 인증된 read-only `--inspect-account tc_6aab6f4f07622ec83b7ec21a`로 나윤·모델과 계정 상태를 확인합니다. 표시된 계정 필드만으로 비용을 확정하지 않고 공식 가격/잔여량을 대조합니다.
2. 실제 voice_id로 dry-run을 다시 만들고 **정확한 표현/voice/model/설정/요청 수/사용량/비용 가능성/출력 디렉터리**를 보여드립니다. 현재 null voice 계획 해시는 생성 승인이 아닙니다.
3. 사용자가 제한 샘플을 승인하면 그 샘플만 든 manifest와 승인 파일을 만듭니다. approval 필드는 approved, planHash, requestKeys, voice(공식 응답의 voice_id/voice_name/models)입니다. 저장 경로는 `content/candidates/legacy-nine/generated-audio/`를 제안하되 아직 생성하지 않았습니다.
4. 승인 후 `--generate manifest output approval.json`. 실제 나윤 ID를 재조회하고 정확한 계획 일치 확인 뒤 요청합니다. 승인 파일은 사용자 동의를 대신하지 않습니다.
5. 소량 청취 검수 후 나머지 생성은 별도 승인 범위에서 진행합니다. 한 번에 9개를 자동 생성하지 않습니다.

## 보존·중복 방지
- 표현+voice+모델+설정 해시로 중복을 막고, 동일 음성은 signID/콘텐츠 버전 연결만 추가합니다.
- 생성 전 pending journal, 동시 실행 lock. 응답 불확실·중단·기존 파일 불일치는 자동 재요청하지 않습니다. 계정 사용량과 journal을 사람이 대조하기 전 lock/journal을 임의 삭제하지 않습니다.
- 정상 음성은 덮어쓰지 않습니다. WAV PCM16/mono/44100Hz·전체 chunk 길이·checksum을 검사합니다. 형식 검사는 발음 정확성 검수가 아닙니다.
- 결과 JSON은 요청 본문, ID/버전, 경로/해시/크기/길이, generated-unreviewed·reviewed=false·approved=false와 attribution을 보존합니다. .tmp 및 pending은 복구 근거이며 자동 성공 처리하지 않습니다.
- 승인된 음성을 콘텐츠 manifest의 pronunciation에 연결할 때 텍스트/kor/콘텐츠 버전/해시/검수·승인·근거를 모두 요구합니다. 생성만으로 자동 편입하지 않습니다.
- attribution은 공식 SDK 옵션 `{source:'api-page', generatedBy:'codex'}`로 보내며 공식 User-Agent의 `generated_by=codex`로 전달됩니다. 임의 body 필드를 추가하지 않습니다. 인터뷰 source=integrated와 구분합니다.

## 공식 근거와 남은 검수
- https://typecast.ai/docs/llms.txt
- https://typecast.ai/docs/sdk/javascript
- https://typecast.ai/pricing/api/
- https://typecast.ai/docs/agent-interview.md

요금/나윤 실제 voice_id/생성 성공/발음/상업 사용 권리/기기 스피커 출력은 아직 확인되지 않았습니다. 21문자는 현재 원문 길이 계산이지 청구 금액이나 무료 사용 보장이 아닙니다.
