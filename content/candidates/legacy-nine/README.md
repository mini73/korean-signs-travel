# 구 프로젝트 9개 간판 후보 — 정식 콘텐츠 아님

2026-11-10. 기존 `sign-01`~`sign-09`와 원본 사진 바이트를 재사용한 검토용 후보 팩입니다. 사용자 요청의 야간 15개 후보 묶음과 동일한 자료라는 근거는 찾지 못했습니다. 9개를 임의 최소 수량이나 정식 납품 수량으로 정하지 않습니다.

- `manifest.json`: 실제 TravelCore 로더용 testOnly 팩. 간판·번역·문항의 reviewed는 모두 false입니다.
- `review.json`: 사진별 출처·저작자·라이선스·사용 조건·원문 확인 상태·검수/승인 상태.
- `source.json`: 구 자료 경로와 해시. `photos/`: 기존 사진 바이트 복사본.
- 한국어는 기존 전사 자료입니다. 원시 OCR 결과를 찾지 못했으므로 OCR로 만들어내지 않았습니다. rawOCR=null, 교정 이력은 미확인입니다. 사진의 전체 가게명이 아니라 학습 대상 종류 표현을 읽습니다.
- 영어·일본어·간체·번체 및 9문항은 초안입니다. 각 언어에 정답 ID 1개가 있는지 자동 검사했으나 번역의 자연스러움·오답의 유일성·간판 영역은 사람 검수가 필요합니다.
- 원본 출처 페이지의 라이선스 표기는 8개 확인, sign-03은 이번 조회 실패로 기존 표기만 보존했습니다. 소스 이미지와 보관 파일의 직접 일치/변환 이력 및 제3자 권리까지 승인한 것은 아닙니다. sign-05는 건축물 저작권 안내도 별도 확인이 필요합니다.
- 음성은 0개입니다. 기존 macOS Yuna 임시 파일이나 성공 효과음을 넣지 않았습니다.
- 테스트에서 검수 플래그를 켜는 경우 UUID 임시 사본에만 적용합니다. 이 팩·정식 번들에는 반영하지 않습니다.

| ID | 읽을 표현 | 라이선스 원자료 | 확인 상태 |
|---|---|---|---|
| sign-01 | 약국 | [CC0 1.0](https://commons.wikimedia.org/wiki/File:2020-03-14_08.55.20_%EB%A7%88%EC%8A%A4%ED%81%AC%EB%A5%BC_%EA%B5%AC%EC%9E%85%ED%95%98%EA%B8%B0_%EC%9C%84%ED%95%B4_%EA%B5%AC%EA%B3%A1%EC%8B%9C%EC%9E%A5%EC%95%BD%EA%B5%AD_%EC%95%9E%EC%97%90%EC%84%9C_%EC%A4%84%EC%9D%84_%EC%84%9C%EC%84%9C_%EA%B8%B0%EB%8B%A4%EB%A6%AC%EB%8A%94_%EC%9B%90%EC%A3%BC%EC%8B%9C%EB%AF%BC%EB%93%A4.jpg) | page-license-observed / 내용·권리 최종 검수 대기 |
| sign-02 | 편의점 | [CC0 1.0](https://commons.wikimedia.org/wiki/File:2020-03-28_11.46.35_%EC%9A%A9%EC%9D%B8%ED%9C%B4%EA%B2%8C%EC%86%8C_%ED%8E%B8%EC%9D%98%EC%A0%90.jpg) | page-license-observed / 내용·권리 최종 검수 대기 |
| sign-03 | 은행 | [CC0 1.0](https://commons.wikimedia.org/wiki/File:20200806_172202_things_places_in_south_korea_IMG_9714.jpg) | fetch-unavailable / 내용·권리 최종 검수 대기 |
| sign-04 | 환전 | [CC BY-SA 3.0](https://commons.wikimedia.org/wiki/File:SK_%E5%8D%97%E9%9F%93_Korea_tour_%E6%98%8E%E6%B4%9E_Myeong-dong_July-2013_shop_signs.JPG) | page-license-observed / 내용·권리 최종 검수 대기 |
| sign-05 | 병원 | [CC BY-SA 4.0](https://commons.wikimedia.org/wiki/File:Seoul_National_University_Hospital_Main_Gate_20200128.jpg) | page-license-observed / 내용·권리 최종 검수 대기 |
| sign-06 | 화장실 | [Public domain](https://commons.wikimedia.org/wiki/File:%ED%99%94%EC%9E%A5%EC%8B%A4.jpg) | page-license-observed / 내용·권리 최종 검수 대기 |
| sign-07 | 마트 | [CC BY 2.0](https://commons.wikimedia.org/wiki/File:Korea-Jejudo-Citrus-01.jpg) | page-license-observed / 내용·권리 최종 검수 대기 |
| sign-08 | 빨래방 | [CC0 1.0](https://commons.wikimedia.org/wiki/File:20200806_171606_things_places_in_south_korea_IMG_9693.jpg) | page-license-observed / 내용·권리 최종 검수 대기 |
| sign-09 | 포장 | [CC0 1.0](https://commons.wikimedia.org/wiki/File:20200806_170238_things_places_in_south_korea_IMG_9650.jpg) | page-license-observed / 내용·권리 최종 검수 대기 |

## 정식 편입 전
1. 사진 사용 권한·출처 대응·표시 의무 확인.
2. 한국어 전사, 4개 locale 번역, 문제·정답·힌트·설명 및 초점 영역을 사람 검수.
3. 실제 나윤 voice_id와 비용 확인 후 별도 승인된 소량 TTS 생성·청취 검수.
4. 간판 ID/버전/텍스트/해시별 음성 검수·사용자 승인 기록.
5. 사용자 승인 후 별도 정식 팩 편입 작업. 지금은 정식 팩 0개 문제를 해결했다고 처리하지 않습니다.

## selection_40 및 야간 자료 대조

`comparison-index.json`은 구 후보 9개와 selection_40 목록 40개를 출처 URL 기준으로 묶습니다. sign-04/ks-photo-040, sign-08/ks-photo-008, sign-09/ks-photo-017의 3쌍이 같은 출처이며, 합계 49행은 46개 출처 그룹입니다. 원본 행·ID·파일은 삭제하지 않습니다. selection_40의 실제 사진 바이트는 포함하지 않아 이미지 해시/시각 중복 제거 완료는 아닙니다. 현재 로컬 후보 사진은 9개입니다.

사용자는 야간 `korean-signs-night-results-20261109.zip`에 후보 15개, 실제 확보·OCR 3개가 있다고 알려주셨습니다. 이는 사용자 제공 정보이며 파일 확인 결과가 아닙니다. ChatGPT 파일 라이브러리 ZIP을 가져올 연결 도구가 없고 로컬 Downloads/첨부에서도 찾지 못하여 대화 첨부를 요청했습니다. 수신 후 README.txt → evidence/photos/ → evidence/ocr/를 확인하고 실제 3개 사진의 원본 해시·출처·전사와 이 후보를 비교합니다. 누락 자료를 재생성하거나 15장을 실제 확보 사진으로 세지 않습니다.
