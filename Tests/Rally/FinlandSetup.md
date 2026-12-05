# S1 E2 핀란드 서스펜션 세팅

## 자료와 적용 범위

FIA B-264에는 앞·뒤 맥퍼슨, 코일 스프링과 유압식 댐퍼가 기록돼 있어. 이번에 찾은 자료로는 실차의 댐퍼 힘–속도 곡선, 모션비, 범프 스톱 및 압축·신장 스트로크를 확정할 수 없었어. [FIA B-264](https://historicdb.fia.com/sites/default/files/car_attachment/1601077801/homologation_form_number_264_group_b.pdf#page=8)

- DiRT Rally 2.0 커뮤니티의 옘새 세팅 두 개는 앞·뒤 스프링을 각각 80.96/66.24와 137.07/128.07N/mm로 잡았어. 두 세팅 모두 압축 구분 속도 1.08m/s를 사용했어. [옘새 세팅 A](https://www.rallysetupsgarage.com/classes/group-b-4wd/audi-sport-quattro-s1-e2/jamsa/group-b-4wd-audi-sport-quattro-s1-e2-jamsa) · [옘새 세팅 B](https://www.rallysetupsgarage.com/classes/group-b-4wd/audi-sport-quattro-s1-e2/jamsa/group-b-4wd-audi-sport-quattro-s1-e2-jamsa-kailajarvi-exact-frame-n0xpe8qc7uw)
- EA SPORTS WRC 커뮤니티의 S1 E2 세팅은 케냐에서 앞·뒤 60N/mm, 스칸디아에서 앞·뒤 158N/mm를 사용했어. 저속·고속 댐핑 클릭은 게임 내부 상대값이어서 LongCrest의 N·s/m로 환산하지 않았어. [케냐 세팅](https://wrcsetups.com/ea-sports-wrc/setups/audi-sport-quattro-s1-e2-safari-rally-kenya) · [스칸디아 세팅](https://wrcsetups.com/ea-sports-wrc/setups/audi-sport-quattro-s1-e2-rally-scandia)

## LongCrest에 넣은 값

`DynamicsFinland.tres`는 동일한 40:60 AWD와 질량, 기어, 제동, 타이어 조건에서 서스펜션만 비교하는 게임용 세팅이야.

| 필드 | 앞 / 뒤 또는 공통값 | 근거 |
|---|---|---|
| 유효 휠 스프링 | 81.0 / 66.25 kN/m | 옘새 세팅 A를 반올림한 초기 휠 강성 |
| 저속 압축 / 리바운드 | 3.20 / 3.00, 3.65 / 3.45 kN·s/m | 기존 값과 지지 질량을 기준으로 한 추정 |
| 고속 압축 / 리바운드 | 1.15 / 1.00, 1.65 / 1.50 kN·s/m | 충격·접지 회복을 비교하기 위한 추정 기울기 |
| 구분 속도 | 1.08 m/s, 양방향 | 압축 기준은 옘새 자료, 리바운드 적용은 LongCrest 실험 |
| 자유 길이 / 압축 / 신장 | 460 / 180 / 240 mm | 자유 길이는 기존 값, 나머지는 스트로크 추정 |
| 장착 높이 | 720 / 716 mm | 기존 차고를 기준으로 정적 여유를 확보한 추정 |
| 범프 스톱 | 144mm부터 110 kN/m | 끝단에서 강성이 급증하는 정도를 줄인 추정 |
| 모션비 / 프리로드 | 유효 1:1 / 0 N | 현재 직선 휠 모델의 가정 |
| 안티롤바, 캠버·토, 타이어 수직 컴플라이언스 | 런타임 미지원 | 다른 게임의 값은 참고 자료로만 사용 |

고속 감쇠 계수는 구분 속도 이후의 **기울기**야. 경계 속도에서 힘이 갑자기 변하지 않아. 제로 구분 속도인 기존 세팅은 기존 선형 감쇠를 사용해. 속도가 커질수록 추가 댐퍼 힘이 완만히 증가하고, 힘 방향은 여전히 스트로크 운동을 거슬러.

## 재현

    godot --headless --path . --fixed-fps 120 --script res://Tests/SuspensionDynamicsTest.gd -- --finland --tag=finland
    godot --headless --path . --fixed-fps 120 --script res://Tests/Rally/StageValidation.gd -- --finland --pace=club
    godot --headless --path . --fixed-fps 120 --script res://Tests/Rally/StageValidation.gd -- --finland --pace=race

`--finland`을 빼면 기존 40:60 기본 세팅과 비교할 수 있어.

## 검증 결과

기존과 후보 모두 40:60 AWD로 달렸어. 아래 수직가속도 단위는 m/s²야.

| 80mm 요철 | 120Hz 기존 → 후보 | 60Hz 기존 → 후보 |
|---|---:|---:|
| 동시 압축 10m/s | 51.5 → 27.0 | 41.6 → 24.6 |
| 한쪽 요철 10m/s | 17.5 → 9.6 | 17.8 → 10.7 |
| 전후 축 순차 통과 18m/s | 42.3 → 24.7 | 40.0 → 23.4 |

| 핀란드 120Hz | 기존 | Finland 후보 |
|---|---|---|
| Club | 151.12초 완주 | 1,355m에서 전복 |
| Race | 499m에서 이탈 | 1,025m에서 이탈 |

기존 섀시 세팅을 두고 고속 압축만 낮춘 추가 후보 둘도 Club에서 약 1.41km 지점에 이탈했어. 두 후보의 고속 압축 기울기는 각각 앞/뒤 1.15/1.00과 2.45/2.30kN·s/m야. 요철 최대 충격 감소가 코스 안정성 개선으로 이어지지 않아 메인 씬에는 기존 세팅을 유지했어. 자동 주행 결과는 운전 제어기와 차량의 상호작용을 포함해. 실제 휠과 페달로 느끼는 주행감은 이번에 측정하지 않았어.
