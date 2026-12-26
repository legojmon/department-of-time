# 시간 관리국 · Department of Time

한 물체의 시간을 빼서 다른 물체에 넣는 1인칭 퍼즐 게임. 무언가를 고치면 다른 무언가가 그만큼 낡는다.

세계의 시간이 압류당했고, 압류를 집행한 기관만이 살아남아, 기억하지 못하는 직원들에게 남은 시간을 캐 오게 한다. 당신은 오늘 1,848번째로 처음 출근한다.

> 이 저장소는 리부트다. 세계관과 설계 문서, 그리고 Godot 4.8 프로젝트 골격(`game/`)과 개발 도구가 있다. 아직 플레이할 수 있는 스테이지는 없다. 이전 버전은 [C02-Flicker](https://github.com/Codex-Community-Korea/C02-Flicker)에 있다.

## 문서

| 문서 | 내용 |
| --- | --- |
| [확인 대장](docs/DECISIONS.md) | 확정한 것, 확인이 필요한 제안, 아직 열린 질문 |
| [00 세계의 원리와 사건](docs/story/00-world.md) | 네 줄 규칙, 대결산, 시간 배관, 단위와 규모, 용어 |
| [01 시간 관리국](docs/story/01-bureau.md) | 경제, 계급, 말과 의식, 부서, 거짓말과 진실 |
| [02 인물](docs/story/02-characters.md) | 주인공, 국장, 정합사, 038, 방송, 어제의 나 |
| [03 줄거리와 구조](docs/story/03-plot.md) | 구역의 다섯 박자, 프롤로그, 3막, 결말 셋 |
| [10 시간 등가교환 공식 규칙](docs/design/10-time-exchange.md) | 물체 모델, 이체 공식, 분류, 연출, 납부, 첫 교육실 |
| [11 게임적 허용 대장](docs/design/11-game-allowances.md) | 게임이 편의상 하는 모든 일의 세계 안 이유 |
| [12 도구, 소지품, 상호작용](docs/design/12-tool-inventory-interaction.md) | T-01 규격, 조작, 판정 순서, 소지품 |
| [20 UI와 글꼴](docs/design/20-ui-typography.md) | 글꼴 체계, 색, 플레이 화면, 시작 화면 |
| [엔지니어링 계약서](docs/tech/CONTRACTS.md) | 모듈이 공유하는 이름, 경로, 시그니처, 레이어, 입력, 오토로드 |
| [기술 결정 기록(ADR)](docs/tech/adr/README.md) | 엔진, 조명, 거울, 셰이더, 테스트, 데이터, 저장소 구조, 이미지 생성 |

## 진행 순서

1. 세계관과 규칙 확인 (지금)
2. 엔진과 에셋 파이프라인 결정
3. UI 시안
4. 수직 단면 30분: 프롤로그, 총무과, 신입교육부, 시설관리부 첫 구역

## Development

Windows 11, PowerShell, Git LFS, Python 3.11 이상이 필요하다. 명령은 저장소 루트에서 실행한다.

```powershell
git lfs install
# 고정된 Godot 4.8-stable(SHA-256 확인)을 .tools/godot에, gdtoolkit 4.8.0을 .tools/venv에 설치
powershell -NoProfile -ExecutionPolicy Bypass -File tools\setup.ps1
# 내보내기 템플릿(1.3 GB)까지 설치
powershell -NoProfile -ExecutionPolicy Bypass -File tools\setup.ps1 -Templates
```

`tools\dev.ps1 <명령>`이 모든 개발 작업의 입구다. Godot 실행마다 시간 제한이 있고(초과 시 종료 코드 124), 실패하면 0이 아닌 코드로 끝난다. 로그는 `build/logs/`, 테스트 보고서는 `build/reports/`, 캡처는 `build/captures/`에 남는다.

| 명령 | 하는 일 |
| --- | --- |
| `tools\dev.ps1 import` | 에셋 가져오기와 스크립트 클래스 캐시 생성. 새로 클론한 뒤 필요하고, 다른 명령은 파일이 바뀌었으면 스스로 실행한다 |
| `tools\dev.ps1 check` | 모든 스크립트를 경고=오류로 컴파일, `res://data` 검증, 모든 씬과 리소스의 UID 확인 |
| `tools\dev.ps1 lint` | `gdformat --check game`, `gdlint game` |
| `tools\dev.ps1 smoke` | 헤드리스 스모크 씬 `res://tests/smoke/skeleton_smoke.tscn` |
| `tools\dev.ps1 test` | gdUnit4 단위·통합 테스트(헤드리스). `-Windowed`는 창을 띄워 입력 이벤트 테스트까지 실행한다 |
| `tools\dev.ps1 capture` | 게임 화면 캡처. `-Start edu_01`은 타이틀을 건너뛰고, `-Scene res://...`는 그 씬만 캡처한다 |
| `tools\dev.ps1 export -Mode pack` | `build/windows/DepartmentOfTime.pck`. `-Mode release`나 `debug`는 템플릿이 필요하다 |
| `tools\dev.ps1 bake` | 라이트맵 굽기(`tools/bake/bake.ps1`, 렌더링 모듈이 추가한다) |
| `tools\dev.ps1 all` | lint, import, check, smoke, test를 차례로 실행하고 첫 실패에서 멈춘다 |

시험 플레이는 `tools\play.ps1`로 연다. 인자가 없으면 제1교육실부터, `-Scene ledge|ice|wearer|surface|shaft`는 그 장소부터 시작한다. `-Autopilot`은 화면 밖에서 스스로 끝까지 풀어 보고 검사한다.

각 명령은 `powershell -NoProfile -ExecutionPolicy Bypass -File tools\dev.ps1 <명령>`으로 실행한다. Godot를 직접 실행할 때:

```bash
GODOT=.tools/godot/Godot_v4.8-stable_win64_console.exe
# 게임 실행(타이틀). 렌더링할 때는 항상 Vulkan
"$GODOT" --path game --rendering-driver vulkan
# 타이틀을 건너뛰고 스테이지 시작
"$GODOT" --path game --rendering-driver vulkan -- --start=edu_01
# 30프레임 뒤 화면을 저장하고 종료(경로는 절대 경로나 user://)
"$GODOT" --path game --rendering-driver vulkan --fixed-fps 60 -- --start=edu_01 --capture="$(pwd -W)/build/captures/edu_01.png" --capture-frame=30
# 편집기
"$GODOT" -e --path game
```

타이틀의 `출근`은 `game/app/app.gd`의 `START_SCENE`(지금은 시험 플레이의 첫 방)을 연다. `App.start_scene`을 비우면 프로젝트 설정 `dot/start_stage`(기본 `edu_01`)의 스테이지를 불러온다. CI(`.github/workflows/ci.yml`)는 같은 검사를 Linux에서 헤드리스로 실행하고, `v*` 태그는 Windows 빌드를 만든다(`release.yml`). 이름, 경로, 레이어 규칙은 [엔지니어링 계약서](docs/tech/CONTRACTS.md)를 따른다.
