# LongCrest

Godot 4.7.2 + Jolt 기반 심랠리. **물리 정확도가 최우선이고, 그래픽은 후순위야.**
비교 기준은 Dirt Rally 2.0, Assetto Corsa Rally의 주행 감각이야(그래픽은 따라가지 않아).
전신은 자체 C++ 엔진 DriveTest(`~/Documents/DriveTest`)이고, 차량 물리 일부를 거기서 포팅했어.

## 말투
- 편한 반말로 간결하게, 요점만. 어려운 말과 비속어는 쓰지 않아.

## 환경
- Godot: `~/Applications/Godot` (PATH에 없음). 헤드리스 테스트:
  `~/Applications/Godot --headless --path . --script Tests/<Test>.gd [-- --60]`
- 물리: 120Hz(`project.godot`), `--60` 인자로 60Hz 비교 가능.
- 개발 기기: 저사양 HP 노트북(Linux, RAM 약 6.6GiB). Godot 프로세스는 한 번에 하나만 돌려.
- 입력 장치: DS4 패드, 키보드. T300RS용 FFB 도우미는 `Native/WheelFeedback`.

## 주행 녹화·재생
- 운전 중 `\` = 녹화 시작·정지(Esc 메뉴 → 조작 설정에서 변경), F6 / DS4 터치패드 = "이상함" 마커.
- 저장 위치: `~/.local/share/godot/app_userdata/LongCrest/recordings/drive_*.csv` (+ 같은 이름 `.json`).
- 요약·마커 보기: `python3 Tests/Replay/CompareRuns.py <drive.csv>`
- 헤드리스 재생: `~/Applications/Godot --headless --path . --script Tests/Replay/ReplayDrive.gd -- --recording=<drive.csv> [--marker=N --pre=3 --post=2 | --from=s --to=s] [--setup=res://...tres] [--output=...]`
- 비교: `python3 Tests/Replay/CompareRuns.py <drive.csv> <replay.csv>`
- 같은 모델로 재생해도 처음 0.1초 안에 수 mm의 시작 오차가 생기고, 전복처럼 민감한 구간에서는 크게 벌어져. 긴 주행을 통째로 비교하지 말고 마커 앞뒤 몇 초 구간으로 비교해. 물리 모델을 바꿀 때 `DynamicsBody.restore_state()`는 유지해야 해.

## 좌표·순서 규약
- LongCrest(Godot): 전방 **−Z**, 위 +Y, 오른쪽 +X.
- DriveTest: 전방 **+Z**, 위 +Y, 오른쪽 −X. 포팅할 때 부호 변환을 꼭 확인해.
- 휠 배열 순서는 항상 FL, FR, RL, RR. 차축 인덱스는 0 = 앞, 1 = 뒤.
- SI 단위(m, kg, s, N, rad).

## 코드 지도
- 차량 동역학: `Scripts/Vehicles/Dynamics/` (DynamicsBody = 강체 루프, VehicleWheel = 서스·접지, Tire, 구동계)
- 셋업 데이터: `VehicleSetup.gd` 리소스, 차량 씬 `Scenes/Vehicles/S1E2.tscn`
- 테스트: `Tests/` (단위 시험), `Tests/Rally/` (코스 주행 진단), `Tests/Suspension/`

## 작업 원칙
1. **증거 없이 완료라고 하지 마.** 마지막 변경 이후 새로 실행한 테스트 결과로만 "고쳤다"고 말해. 실행 못 했으면 미검증이라고 밝혀.
2. **스크립트 자동주행 한 케이스 통과는 검증이 아니야.** 사용자 녹화 주행 재생, 여러 표준 시나리오(스키드패드, 스텝 조향, 착지, 연속 요철), 사용자 체감 피드백을 함께 봐. 사람 체감이 필요한 항목은 그렇다고 명시해.
3. **증상 부검보다 모델 검증을 먼저 해.** 코스의 특정 지점 사건을 쫓기 전에, 물리 모델이 표준 거동에서 맞는지부터 확인해.
4. **인위적인 보정항으로 증상을 덮지 마**(롤 댐퍼, 임의 스케일, 기준 완화 등). 원인을 고쳐.
5. 테스트가 구현의 가정을 그대로 베낀 거라면 그 증거는 무효로 보고, 테스트를 다시 설계해.
6. 같은 수정을 근거 없이 변형해 반복하지 마. 가설이 증거와 맞지 않으면 버려.
7. 큰 변경은 브랜치에서 하고, 기존 모델과 새 모델을 같은 입력으로 비교할 수 있게 유지해.
8. 커밋 전에 diff에 의도한 변경만 있는지 확인하고, 작업한 파일만 명시해서 스테이징해(`git add .` 금지). 커밋은 요청받았을 때만.
9. **하드코딩 금지.** 차량·월드·노면별 값은 리소스/씬/메타데이터로 빼고, 코드가 특정 차(S1E2)나 특정 월드(핀란드)를 가정하지 않게 해. 새 차나 월드를 추가할 때 코드 수정이 필요 없어야 해.
10. **테스트는 적고 의미 있게.** 실패를 실제로 잡아낼 수 있는 시험만 만들어. 잘게 쪼갠 테스트나 테스트를 위한 테스트, 일회성 진단 스크립트를 쌓아두지 마. 진단이 끝나면 정리해.
11. **엔진 기본 기능과 검증된 공개 기법을 우선해.** Godot/Jolt가 제공하는 걸 다시 만들지 말고, 참고 자료가 많은 표준 방식(예: 공개된 타이어 모델)을 택해.
12. 사용자 에셋, `.blend`, 대용량 생성물은 덮어쓰거나 커밋하지 마. 임시 출력은 프로젝트 밖에 둬.

## 보고 형식
변경 / 검증(실행한 것, 통과·실패·미실행) / 남은 미검증 항목(특히 사람 체감 필요 여부)을 짧게.
