# LongCrest Vehicle Dynamics V2

S1 E2가 120Hz Jolt 강체 위에서 주행해. 앞은 −Z, 오른쪽은 +X, 위는 +Y야. 차체에는 접촉점의 힘과 공력을 적용하고, 테스트 복구 R에서만 위치와 속도를 초기화해.

## 실행과 계측

F5로 핀란드 월드를 열거나 `Tests/VehicleProvingGround.tscn`을 열고 F6으로 평지·경사로·요철·반경 12m 표식이 있는 테스트장을 열어. E로 탑승해. I는 시동·정지, Q는 클러치 페달, M은 자동 클러치 전환이야. 자동 클러치가 기본이고, 수동에서는 Q를 놓으면 클러치가 연결돼.

운전 중 F4로 물리 HUD, F7로 접지와 힘 벡터, F8로 CSV 기록을 전환해. CSV는 `user://vehicle_*.csv`에 저장되고 실제 경로는 Godot 출력에 표시돼. 하차하면 기록이 닫혀. CSV는 SI 단위를 사용해.

## 구조와 데이터

- `Scripts/Vehicles/Dynamics/`의 `DynamicsBody`가 강체 업데이트를 맡고 `DynamicsWheel`이 구형 ShapeCast와 서스펜션을 계산해. 타이어, 조향, 엔진, 클러치, 변속기, 차동기어, 브레이크, 공력은 각 모듈로 분리했어. `VehicleController.gd`가 입력과 자동 클러치를, `DriveableVehicle.gd`가 탑승·카메라·시각화·오디오를 맡아.
- V1의 VehicleBody3D·VehicleWheel3D, 차속 기반 RPM, 내장 휠 엔진 힘·제동 설정을 제거했어. 기존 모델과 부품 계층은 씬에서 180° 돌려 V2 규약에 맞췄어.
- 차량 데이터는 `Assets/Vehicles/QuattroS1E2/Dynamics.tres`에 있어. DriveTest의 `vehicle_config.json`, `Physics/{static_mass_properties,moving_parts,suspension,collision,aerodynamics}.json`, `Powertrain/{engine,transmission,differential}.json`, `Tuning/default.json`을 사용했어.
- 질량 1,176.965kg, V2 축 기준 무게중심 (0.01310, 0.59338, 0.04899)m, 합성 텐서의 대각 관성 (1567.08, 1691.31, 376.85)kg·m²를 적용했어. 휠베이스 2.1892m, 윤거 1.535m, 반경 0.31347m, 휠 관성 약 1.05449kg·m²를 사용해.
- 서스펜션은 기본 길이 0.46m, 압축 0.15m, 신장 0.32m, 앞·뒤 스프링 123/95kN/m, 압축·리바운드 댐퍼 3.0/3.6kN·s/m야. 앞·뒤 장착 높이 0.75/0.74m는 정적 하중과 허브 위치를 기준으로 추정했어.
- 기어비는 전진 3.60 / 2.30 / 1.65 / 1.28 / 1.00, 후진 3.20, 최종감속 4.11이야. 아래 V2 측정은 초기 AWD 50:50으로 했어. 현재 기본과 Gravel 세팅은 1986년 E2 운용 기록을 참고해 앞 40%·뒤 60% 고정 배분을 사용해. 좌우 오픈 차동은 유지해. [Graham Robson, Audi Quattro](https://porschecarshistory.com/wp-content/old/biblio4/25/Audi%20Quattro.pdf#page=70) 공통 토크 배분에서 FWD·RWD·AWD를 선택할 수 있어.
- 새 추정값은 590N·m를 정점으로 한 토크 곡선, 클러치 한계 650N·m와 점성 18N·m·s/rad, 범프 스톱 300kN/m, 시동 토크 115N·m, 엔진 마찰·공회전 게인, 일반 지형 마찰 배율 0.8이야. 기본 마찰 1.1은 원본을 사용했어. 항력 면적 1.25m²와 앞·뒤 다운포스 면적 0.10/0.20m²는 DriveTest의 추정값이야.

## 단계별 측정

Godot 4.7.2 Linux 헤드리스 자동 테스트 결과야. 정차 수직하중은 평지에서 안정된 뒤 1초 평균을 사용했어.

| 단계 | 검증 | 120Hz | 60Hz |
|---|---|---:|---:|
| A | 자유낙하 무접지, 정차 수직하중 합, 요철 후 최대·잔류 수직속도 | 11,545N, 0.544 → 0.001m/s | 11,544N, 0.557 → 0.003m/s |
| B | 자유 구름 종료 속도, 후진·횡력 부호, 마찰 상한과 운동 에너지 | 4.844m/s, 마찰·에너지 최대 100% | 4.846m/s, 마찰·에너지 최대 100% |
| C | 선회 반경, 횡가속도, 바깥쪽 하중 증가 | 11.98m, 1.92m/s², 1,575N | 12.00m, 1.91m/s², 1,795N |
| D | 공회전, 무부하 리미터, 클러치 부하 스톨 | 933rpm, 7,931rpm, 스톨 확인 | 933rpm, 7,931rpm, 스톨 확인 |
| E | AWD 1단·후진 가속과 2단 변속 후 속도 | 7.82 / 5.05 / 13.27m/s | 7.34 / 4.77 / 12.83m/s |
| F | 54km/h 제동, 휠 잠김, 경사 1초 정차 | 13.65m, 후륜 잠김, 5.5mm 이동 | 13.72m, 후륜 잠김, 11mm 이동 |
| G | 10·30m/s 항력과 30m/s 앞·뒤 다운포스 | 76.6 / 689.1N, 55.1 / 110.3N | 같은 힘, 강체 감속 확인 |
| H | 핀란드 비포장 1.4초 가속 거리·종료 속도 | 7.53m / 9.61m/s | 7.22m / 9.39m/s |

차량 중량은 11,546N이야. 제동 시 앞축과 뒤축 하중 차이는 최대 약 8.1kN이었고, 시험에서 휠의 비정상 역회전은 없었어. 비포장 통합 테스트에서 NaN·Inf가 없었고, 복합 마찰 사용률은 부동소수점 오차 범위에서 100% 이내였어. 두 틱에서 탑승, 카메라 전환, 주행 및 장애물에 따른 하차 차단, 복구, 하차 후 보행 복귀를 확인했어. Linux Forward+ 창에서도 탑승과 추적 카메라, F4 HUD를 확인했어.

## 물리 처리 시간

렌더링을 제외하고 같은 평지 씬에서 2,000틱씩 측정했어. 비활성 기준은 접촉 탐색과 차량 계산을 끈 동일 강체야.

| 틱 | 활성 / 비활성 전체 시간 | 틱당 차이 | 차량 계산 평균 |
|---|---:|---:|---:|
| 120Hz | 393 / 263µs | +130µs | 118µs |
| 60Hz | 551 / 407µs | +144µs | 132µs |

핀란드 통합에서는 차량 계산이 틱당 약 0.18ms였어. 120Hz는 초당 호출이 두 배고, 제동거리와 선회 반경은 두 틱에서 비슷했어. 짧은 가속에서는 60Hz가 120Hz보다 조금 느렸어.

## 재현 명령

    godot --headless --path . --import
    for stage in Suspension Tire Steering Engine Drive Brake Aero Integration; do
      godot --headless --path . --fixed-fps 120 --script "res://Tests/Vehicle${stage}Test.gd" || exit
      godot --headless --path . --fixed-fps 120 --script "res://Tests/Vehicle${stage}Test.gd" -- --60 || exit
    done
    godot --headless --path . --fixed-fps 120 --script res://Tests/VehicleBenchmark.gd
    godot --headless --path . --fixed-fps 120 --script res://Tests/VehicleBenchmark.gd -- --60

## 남은 검증

관성 텐서의 교차항은 Godot 강체의 대각 관성으로 근사했어. 휠마다 구형 탐색과 합성 접촉 하나를 사용해서 타이어 폭에 따른 연석·모서리 거동은 검증이 더 필요해. 차동기어 잠금과 토크 벡터링은 구현 범위 밖이고, 실차 계측과 비교하기 전에는 주행 측정값을 게임 내 기준으로 봐야 해. 실제 게임패드·스티어링 휠, Windows, 장거리 비포장 주행은 검증하지 않았어.
