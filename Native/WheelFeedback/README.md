# T300RS 휠 피드백

차량 탑승 시 Godot이 이 폴더의 도우미를 실행해. Windows x64에선
`longcrest_wheel.exe`와 `SDL3.dll`이 같이 있어야 해. 내보낸 게임에서는
둘을 게임 실행 파일 옆에 둬. Linux x64 도우미에는 SDL3가 필요해.

SDL이 휠로 분류한 첫 장치에 조향축 힘을 보내. 앞바퀴 접촉력과
킹핀 위치로 조향 토크를 계산해. 공기압 트레일 35 mm와 출력 배율은
초기 추정값이야. 엔진은 5기통 4행정의 점화 주파수를 써.
장치가 사인 효과를 지원할 때 엔진 진동이 추가돼.
`driving/ffb/gain`은 조향 출력 배율이고 `driving/ffb/invert`는
드라이버의 축 방향이 반대일 때 켜. 게임의 조향·페달 축은 Godot Input Map을 사용해.

SDL3 개발 패키지를 설치한 환경에서 다시 빌드할 수 있어.

    cmake -S Native/WheelFeedback -B build/wheel
    cmake --build build/wheel --config Release
    cmake --install build/wheel --config Release --prefix Native/WheelFeedback

장치가 없으면 도우미의 종료 코드는 2야. 하차 시 파이프를 닫고 효과를 정지해.
게임 갱신이 멈추면 마지막으로 보낸 효과는 100 ms 후 만료돼.
