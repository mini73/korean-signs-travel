# D01 — 기준·추적·합성 시험 자료

2026-11-01 (Asia/Seoul). 승인 범위 D01~D03, D04 이후 착수 금지.

## 완료 범위

- SRS v0.1.7: 별도 검증 후 전체 교체·기존 데이터 복구 사본 보존, 복습 10회/5+5/3회 뒤/최대 2노출/1·3·7·14일 채택 반영.
- v0.1.6 SRS·브리프·CHANGELOG의 바이트 동일 사본을 `docs/history/v0.1.6/`에 보존.
- `contracts/traceability.json`: 기능 요구 ID 90개→화면→향후 인수시험 ID 49개 연결. 미실행 시험은 planned/policy-pending/html-only로 구분.
- `contracts/baseline.json`: 이전 문서 및 최신 안정화 HTML/실행 의존 파일의 고정 해시. HTML은 기존 읽기 전용 입력으로 유지한다. 새 체크아웃에서 검사하려면 같은 해시의 참조 파일도 준비해야 한다.
- `contracts/fixtures/README.md`: 사용자 기록을 쓰지 않는 합성 fixture 명세 11개. 콘텐츠 manifest나 기능 구현은 아직 없음.
- 기존 설계서/계획서는 작성 당시의 기록으로 보존하며 최신 SRS와 이번 작업 결과가 우선한다. 지원 iOS·설치 범위의 착수 질문과 후속 단계 정책을 구분한다.

## 실제 검증

1. 추적 검증기 테스트를 먼저 작성. 구현 전 import 실패 확인(6개 동작 시험이 실행돼 실패한 것으로 집계하지 않음).
2. 최소 검증기 구현 후 6/6 통과. 누락/중복 요구, 알 수 없는 시험 ID, 빈 화면 연결, 미실행 인수시험의 passed 오표시를 거부한다.
3. 현재 명세 대조: 요구 90/90, AC 49/49, 보존 해시 일치.
4. SRS 이전/이후 ID 집합과 기존 Mermaid 블록 전체 동일. 명세 수치/복원 계약 및 이번 승인 범위 외 기능 변경 없음.

재실행:

```sh
PYTHONPATH=scripts python3 -m unittest discover -s scripts/tests -v
python3 scripts/verify_contracts.py
```

명령은 프로젝트 루트에서 실행한다. 이 검증은 추적 도구와 문서 무결성 검사이며 앱의 AC 통과가 아니다. 지원 iOS·실기기/시뮬레이터 범위는 D02 기록에서 확인한다. D04 콘텐츠 구조·D05 날짜 규칙·D06 저장·D12 복습·D78 복원은 구현하지 않았다.

## Git 보존

프로젝트는 상위 `/Users/imgyeongmin/ai work` 저장소 아래에 있다. 시작 시 `korean-signs`의 별도 스테이징 항목이 존재했다. 이번 경로만 지정해 커밋하며 기존 항목을 포함하거나 해제하지 않는다. 기존 HTML·사용자 저장소·레거시 프로젝트는 변경하지 않는다.
