# 타이어 접촉 및 리바운드 수정

기본 기계식 S1 E2에 반경 방향 타이어 탄성과 양방향 댐퍼를 적용했어.

- 스프링과 범프 스톱은 압축될 때 밀어. 댐퍼는 계산된 압축·리바운드 힘의 크기를 상한으로 Jolt의 스트럿 축 속도 제어를 사용해. 목표 축 속도가 0이라 솔버가 실제 움직임을 양방향에서 제동하고, 한 틱에 댐퍼만으로 움직임이 반전되는 것을 막아. 기존 댐핑 곡선과 계수는 유지했어.
- 지면에는 48면 충돌체 대신 바퀴 반경과 폭 277.12mm를 쓰는 실린더가 닿아. 림과 실린더의 회전·좌우 위치는 함께 움직이고, 반경 평면의 두 축만 스프링과 댐퍼를 통해 변위가 생겨. 타이어가 지면에서 받는 힘은 림, 축, 너클과 기계식 링크로 전달돼.
- 반경 방향 강성 200kN/m, 감쇠 900N·s/m, 두 축 각각 ±45mm 이동 한계, 접촉부 질량 8kg은 초기 추정값이야. 타이어와 림으로 기존 휠 질량과 대각 관성을 나눠서 합계와 초기 무게중심은 유지했어. 8m/s 평면 시험에서 측정된 타이어 최대 변위는 약 15~16mm야. 타이어 어깨의 곡률은 현재 실린더에 들어 있지 않아.
- CSV의 applied_axial_N은 직접 적용한 축력이야. 새 모델에서는 스프링과 범프 스톱의 합을 담고, solver_damper_limit_N은 Jolt에 전달한 제동 상한을 별도로 담아. 관절이 최종 적용한 제동력은 이 API에서 읽지 않았어.

## 같은 타막 조건에서 한 단계씩 비교

평지는 8m/s에서 속도를 초기화한 뒤 중립으로 굴렸어. 요철은 높이 30mm, 길이 0.75m로 동일해. 차체 RMS는 시작 후 2~3초 구간이야.

| 구성 | 평지 차체 수직가속도 RMS 120Hz / 60Hz | 8m/s 요철 차체 수직가속도 피크 120Hz / 60Hz |
|---|---:|---:|
| 기존 48면 및 합력 잘림 | 1.32 / 2.60m/s² | 13.19 / 12.89m/s² |
| 양방향 댐퍼, 기존 48면 | 0.61 / 1.35m/s² | 10.73 / 6.56m/s² |
| 양방향 댐퍼 및 강체 실린더 | 0.02 / 0.22m/s² | 9.97 / 9.37m/s² |
| 양방향 댐퍼 및 탄성 실린더 | **0.03 / 0.12m/s²** | **6.62 / 5.70m/s²** |

- 8m/s 요철의 합력 잘림은 기존 26회 / 46회에서 최종 구성 모두 0회가 됐고, 접지 상실은 0회 / 3회에서 둘 다 0회가 됐어.
- 50mm 낙하 후 2~3초의 차체 가속도 RMS는 둘 다 0.01m/s²였어. 전체 피크는 기존 9.89 / 10.05m/s²에서 12.63 / 15.25m/s²로 올라, 급착지 충격이 줄었다고 볼 수는 없어.
- 120Hz 메인 씬 도로 주행, 탑승·카메라·복구 회귀와 가속·조향·제동·후진·전복 시험이 통과했어.
- 60Hz 타막 시험은 안정됐어. 60Hz 비포장 도로 가속은 휠스핀과 함께 평가 기준에 미달했고, 전복 충격을 포함한 최대 볼조인트 오차 44.4mm도 기준 35mm를 넘었어. 120Hz가 프로젝트 기본 주기야.
- 120Hz 핀란드 자동 주행은 97.75m에서 코스 이탈로 끝났어. 최고 80.8km/h, 최대 롤 9.0°였고 완주는 확인되지 않았어.

## 재현

    godot --headless --fixed-fps 120 --script res://Tests/Suspension/TarmacChatterTest.gd -- --output=/tmp/tarmac-compliant
    godot --headless --fixed-fps 120 --script res://Tests/Suspension/TarmacChatterTest.gd -- --cylinder --output=/tmp/tarmac-cylinder
    godot --headless --fixed-fps 120 --script res://Tests/Suspension/TarmacChatterTest.gd -- --faceted --output=/tmp/tarmac-faceted
    godot --headless --fixed-fps 120 --script res://Tests/Suspension/TarmacChatterTest.gd -- --faceted --clamp-rebound --output=/tmp/tarmac-baseline
    python3 Tests/Suspension/TarmacChatterSummary.py /tmp/tarmac-compliant

60Hz는 실행 프레임과 사용자 옵션을 각각 60과 --60으로 설정해.
