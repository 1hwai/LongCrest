# LongCrest 핀란드 랠리 자동 주행 검증

3.45km 테스트 코스에서 기본 V2.1과 Gravel 후보를 실제 Godot 물리로 주행시켰어. 120Hz 빠른 정방향 시험에서 두 세팅 모두 약 364–366m에서 전복됐어. 120Hz 기본 세팅에 입력을 재생했을 때 전복 틱과 위치가 같았어. 60Hz에서는 같은 속도 계획의 주행이 완주에 실패했지만 종료 원인은 코스 이탈이었어.

## 공개 자료에서 적용한 방법

- **BeamNG.tech**는 테스트 시나리오와 차량 제어를 스크립트로 구성하고, ScriptAI에서 차량 궤적과 속도를 편집할 수 있어. 공식 문서의 고정 시간 설정은 렌더링 프레임 변동에서 물리 스텝을 분리해. 이 구조를 참고해 LongCrest에서도 주행 입력, 고정 틱, 텔레메트리와 입력 재생을 분리했어. [시나리오 자동화](https://documentation.beamng.com/beamng_tech/) · [ScriptAI 궤적](https://www.documentation.beamng.com/beamng_tech/tools/scriptaieditor/trajectories_window/) · [고정 시간 모드](https://documentation.beamng.com/beamng_tech/deterministic_mode/)
- **EA SPORTS WRC**는 스테이지 진행도·구간 시간·결과 상태를 UDP 텔레메트리로 공개해. 일관된 비교를 위해 LongCrest에서도 차량이 실제로 이동한 거리와 별개로, 기준선에 투영한 진행거리와 500m 구간 기록을 남겨. [EA 공식 텔레메트리 변경 기록](https://forums.ea.com/discussions/wrc-general-discussion-en/ea-sports%E2%84%A2-wrc---version-1-8-0-patch-notes/8364298)
- **Richard Burns Rally** 커뮤니티 트랙 제작 도구는 스테이지 경로에 출발·구간·결승 지점을 정의하고, 별도 테스트 스테이지에서 주행하는 방법을 문서화했어. LongCrest에선 길의 기준선을 테스트 데이터로 분리했어. [RBR Track Exporter](https://richardburnsrally.github.io/blender-track-exporter/legacy/guide.html#driveline)
- **Assetto Corsa Rally** 개발사는 실차 데이터와 WRC 드라이버 Jon Armstrong의 참여를 핸들링 검증 근거로 공개했어. LongCrest 자동 완주는 회귀 검증이고, 실차처럼 느껴지는지는 별도로 사람이 검증해야 해. EA WRC와 Assetto Corsa Rally의 내부 자동 주행 QA 구현은 공개 자료에서 확인하지 못했어. [Assetto Corsa Rally 개발사 공개자료](https://assettocorsa.gg/assetto-corsa-rally-ea-07-out-now/)

## 시험 구성

DriveTest 핀란드 SS19 미리보기 경로의 850–1058번 지점을 역순으로 추출했어. 이를 기준으로 LongCrest 충돌 월드에서 도로를 가로질러 탐색해, 약 3m 간격의 유효 도로 중심점 1,147개를 만들었어. 경로 길이는 3,449.60m이고 마지막 5m 이내에 도달하면 완주야. DriveTest 파일, S1 E2 물성, 메인 씬은 변경하지 않았어.

운전 코드는 전방 경로 곡률과 제동거리를 보고 목표 속도를 정하고, 현재 차량 자세에서 목표점을 바라보는 방향으로 조향해. 스로틀·브레이크·조향·변속으로만 주행하고, 중간에 차를 옮기거나 복구하지 않아. 답사·Club·Race·Attack의 직선 목표 상한은 각각 23/25.5/33/40m/s야. Notes는 일부 크레스트와 285–510m 사고 구간을 낮추고, 나머지는 최대 28m/s와 종단 곡률을 적용한 시험용 속도 계획이야. 이 제어기는 인간 랠리 드라이버의 라인 선택이나 브레이크 조작을 재현하지 않아.

네 바퀴 모두 공중에 있음, 지면을 밟는 바퀴가 전부 도로를 벗어남, 차체 접촉, 차체 상단 방향이 수평 아래로 내려감은 별도 사건이야. 차량 중심이 도로 반폭보다 5m 더 벗어나면 시험을 멈춰. 단일 틱의 바퀴 접지 상태와 차축 하중을 남겨 충돌 이전의 변화를 볼 수 있어.

## 주행 결과

| 세팅 | 방향 · 페이스 · 틱 | 결과 | 기록 또는 종료 위치 | 최고 속도 |
|---|---|---|---:|---:|
| 기본 | 정방향 답사 120Hz | 완주 | 163.40초 | 86.9km/h |
| 기본 | 역방향 답사 120Hz | 완주 | 163.86초 | 85.8km/h |
| 기본 | 정방향 Club 120Hz | 완주 | 151.53초 | 95.2km/h |
| 기본 | 정방향 Notes 120Hz | 이탈 | 338.1m | 99.9km/h |
| 기본 | 정방향 Race 120Hz | 전복 | 365.9m | 118.4km/h |
| 기본 | 정방향 Race 60Hz | 이탈 | 531.1m | 118.6km/h |
| 기본 | 역방향 Race 120Hz | 이탈 | 231.0m | 106.3km/h |
| 기본 | 정방향 Attack 120Hz | 이탈 | 504.5m | 133.1km/h |
| Gravel | 정방향 Notes 120Hz | 완주 | 146.69초 | 103.4km/h |
| Gravel | 정방향 Race 120Hz | 전복 | 363.8m | 117.9km/h |
| Gravel | 역방향 Race 120Hz | 전복 | 214.1m | 105.7km/h |
| Gravel | 정방향 Attack 120Hz | 이탈 | 437.2m | 134.3km/h |

빠른 완주 기록 중에는 Gravel Notes가 가장 짧았어. 도로 이탈과 차체 접촉은 없었지만 수직가속도가 최대 62.4m/s²였어. 기본 Club은 151.53초 중 25.08초가 풀스로틀이었고, 최대 수직가속도 38.8m/s²와 네 바퀴 공중 시간 0.95초를 기록했어. 같은 Club 입력을 재생해 완주 시간과 저장된 좌표가 일치했어. 완주 기록만으로 주행감이나 서스펜션 적합성을 판정하기 어려워.

## 전복과 충돌의 순서

기본 Race는 354.5m에서 차체 중심이 기준선에서 0.26m 떨어져 있었어. 앞·뒤 왼쪽 하중이 0N으로 떨어진 상태에서 오른쪽 앞 30.47kN, 오른쪽 뒤 16.79kN에 하중이 몰렸어. 오른쪽 앞 압축량은 146.8mm로 최대 150mm와 범프 스톱에 가까웠어. 같은 틱의 오른쪽 앞 축 방향 댐퍼 힘은 1.27kN이어서 그 최대 하중을 댐퍼 피크 하나로 설명하기는 어려워.

같은 세팅, 같은 120Hz에서 조향·가속·제동·변속을 재생하니 저장한 좌표 기준 최대 차이가 0m였고, 15.492초에 다시 뒤집혔어. 입력을 놓고 물리를 3초 더 실행했을 때 첫 차체 접촉은 15.567초였고, 지면 접촉을 유지한 채 도로를 완전히 벗어난 첫 틱은 16.058초였어. 이 시험에선 전복이 첫 차체 충돌보다 75ms 앞섰어. 최초 전복 위치는 게임 좌표 약 (−4632.57, 179.64, 6257.02)m야.

Gravel 자체 제어에서도 같은 구간 전복이 나왔지만, 기본 차량의 기록 입력을 그대로 Gravel에 재생하면 324.4m에서 먼저 도로를 이탈했어. 차량 세팅에 따른 궤적 차이와 컨트롤러 반응이 둘 다 있기 때문에, 이번 결과는 **좁은 구간의 동적 하중 집중과 전복을 재현한 것**으로 봐야 해. 실제 구동 모델에서 그 힘을 처음 키운 요인이 노면 형상, 범프 스톱, 타이어 접촉 중 어느 쪽인지는 추가 분리 시험이 필요해. Attack 이탈과 전복 후 충돌도 각각 별도 실패로 남겼어.

## 재실행과 기록

    godot --headless --path . --import
    godot --headless --path . --fixed-fps 120 --script res://Tests/Rally/StageValidation.gd -- --pace=race
    godot --headless --path . --fixed-fps 120 --script res://Tests/Rally/StageValidation.gd -- --pace=race --replay=/tmp/longcrest-rally-validation/fixed_forward_race_120.csv --aftermath --suffix=_aftermath
    godot --headless --path . --fixed-fps 120 --script res://Tests/Rally/StageValidation.gd -- --pace=notes --gravel
    python3 Tests/Rally/SummarizeRuns.py /tmp/longcrest-rally-validation

옵션에 `--reverse`, `--60`, `--output=<폴더>`를 넣어 비교할 수 있어. CSV에는 차체 상태와 네 휠의 하중·댐퍼 힘·압축량·법선·슬립이 있어. 요약 스크립트는 공중 이벤트를 제외한 사건에 대해 직전 2초부터 직후 1초까지를 별도 CSV로 추출해. 마지막 틱에 시험이 끝난 사고는 이후 기록이 있는 `aftermath` 실행을 참조하면 돼.
