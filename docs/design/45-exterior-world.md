# 45 · 바깥 세계 — 지상과 수직 갱 (`stages/exterior`)

> [구현] 관리국 바깥의 두 거대한 환경. 둘 다 **재사용할 수 있는 키트 + 완성된 조망 씬**으로 있다.
> 스테이지와 연출(조망 지점, 컷신, 창밖 풍경)이 이 씬을 인스턴스해서 쓴다. 퍼즐 로직은 없다.
> 스타일 바이블의 규칙을 따른다: 사진 같은 흑백, 주광 하나, 색은 시간의 균형이 있는 곳에만.

## 1. 지상 · 멈춘 거리 (`ExteriorSurface`)

`res://stages/exterior/surface/exterior_surface.tscn`

관리국 정문 앞 대로. 16시 47분에 멈췄다. 1980년대 서울을 닮았지만 실재하는 건물, 상표, 간판, 국기는 없다
(간판 이름은 전부 지어낸 것이다).

| 항목 | 값 |
| --- | --- |
| 좌표 | 대로는 x축(서 −, 동 +). 관리국은 북쪽(−z), 원점은 큰 횡단보도 한가운데 |
| 걸을 수 있는 길이 | x −94.5 … +86.5, **181 m**. 인도 포함 폭 z ±34 m(옆길 쪽) |
| 대로 | 왕복 6차로, 반폭 10 m, 인도 6 m, 연석 0.15 m(충돌은 경사로라 걸림 없음) |
| 한계 | 서: 멈춘 전차와 바리케이드. 동: 공사 가림막과 라바콘. 옆길: 바리케이드. 모두 보이지 않는 벽이 뒤에 있다. 그 너머는 안개 |
| 군중 | 횡단보도 위 36명 + 인도의 행인, 인물 10종(MakeHuman CC0 파이프라인), 9 m에서 LOD 전환 |
| 차량 | 정지선의 승용차/택시/트럭 줄, 회전 중 멈춘 버스(와이퍼 중간), 서쪽 끝의 전차 |
| 비 | 근경 42,000 + 원경 30,000개의 물방울(밀도 1 기준). 세계에 고정된 격자가 카메라 주변에서 반복된다. 지붕/우산/차 아래에는 없다. 지나가면 밀려났다가 2.2초에 걸쳐 돌아온다 |
| 빛 | 낮은 구름, 서쪽 역 시계탑 위로 터진 빛 한 줄기. 그림자 지는 방향광 1개(2분할, 70 m). 실시간 GI 없음 |
| 반사 | 젖은 노면은 반투명 평면이고 그 아래에 거리의 **뒤집힌 쌍둥이**(같은 메시 자원)를 그린다. SSR/프로브 없음 |
| 스카이라인 | 상자 1,800개 이하의 MultiMesh와 능선 두 겹. 4 km까지 안개 속으로 풀린다 |
| 시계 | 역 시계탑(42 m)의 세 면이 16:47 |
| 정문 | 폭 34 m, 높이 24 m의 콘크리트 포털, 회전문, 황동 명판 `시간 관리국` |

### 색

전부 무채색 재질이다(정점색: R 명도, G 거칠기, B 금속/발광, A 디테일 강도. glTF 재질은 `ext_mono` 하나).
색을 낼 수 있는 물건은 하나뿐이다: 관리국 계단 동쪽 가로등(9, −10.9)에 달린 **등록 포트**와 꼬리표
`지상 회수 예정 / 제 0001 호 / 시간 관리국`. 기본은 회색이고, 통합하는 쪽에서 켠다.

### API

```gdscript
var street: ExteriorSurface = preload("res://stages/exterior/surface/exterior_surface.tscn").instantiate()
street.set_colour_hint_enabled(true)   # 포트의 황동색과 꼬리표 색을 켠다
street.set_rain_density(1.0)           # 0..2로 잘린다. 0이면 비 없음
street.rain().wake_source = player_camera  # 이 노드가 지나간 자리의 비가 갈라진다
street.spawn_transform(&"BureauSteps") # 발 위치, −Z가 정면
```

| 스폰 마커 (`Spawns/…`) | 자리 |
| --- | --- |
| `BureauSteps` | 관리국 계단 위, 거리를 향함 |
| `Crossing` | 큰 횡단보도, 군중 한가운데 |
| `EastEnd` | 동쪽 끝 차도 |
| `WestEnd` | 서쪽 끝 남쪽 인도, 전차 앞 |

`own_environment = false`로 두면 WorldEnvironment와 해를 만들지 않는다(다른 씬의 창밖 풍경으로 쓸 때).
`build_collision = false`는 충돌체를 생략한다. `stats()`는 예산 검사용 수치를 돌려준다.

## 2. 수직 갱 (`ExteriorShaft`)

`res://stages/exterior/shaft/exterior_shaft.tscn`

관리국 아래로 뚫린 갱. 사무실 층이 사방을 두른다. 색은 맨 아래 저수조에만 있다.

| 항목 | 값 |
| --- | --- |
| 평면 | 60 m × 46 m 직사각형(x ±30, z ±23). 높이 0은 보행교 상판, B3과 B4의 경계 |
| 깊이 | 지붕 +108 m … B8 바닥 −180 m, 그 아래 저수조. 지붕에서 수면까지 **284–310 m** |
| 층 | B1…B8, 한 층이 36 m(4.5 m 사무실 8개 층). 층마다 벽 네 면에 9 m 스텐실 숫자와 `지하 n–m 층` |
| 벽 | 평면 네 장. 셰이더가 방마다 깊이 있는 사무실(천장 등, 서류장, 책상 두 줄, 앉은 서기)을 그린다. 방의 62 %가 켜져 있다 |
| 키트 | 층 경계의 링 보와 점검로, 층간 턱, 기둥, 배관 다발, 케이블 트레이, 화물 승강기 2기, 건너편 다리와 덕트, 신호등, 저수조 주관, 격자 지붕 |
| 보행교 | z −20 … +20, **40 m**, 폭 2.6 m, 난간 1.25 m. 상판은 뚫린 격자라 내려다보면 갱이 보인다. 양 끝에 3 m 승강장과 철문 |
| 안전 | 난간 충돌체 + 4 m 높이의 보이지 않는 벽. 뛰어도 넘어가지 않는다 |
| 저수조 | 과거 `#67BAFF`(서쪽, −x)와 미래 `#FFA659`(동쪽, +x)가 천천히 돈다. 빛은 안개 여섯 겹을 타고 올라오고 벽 아래쪽을 물들인다 |
| 움직임 | 승강기와 평형추가 150초 주기로 반대로 오르내린다. 신호등이 깜박인다. 지붕에서 내려오는 빛줄기 속에 먼지가 뜬다 |
| 빛 | 그림자 없는 방향광 1개(지붕 채광), 다리와 승강장의 작은 점광 7개. 실시간 GI 없음 |

### API

```gdscript
var shaft: ExteriorShaft = preload("res://stages/exterior/shaft/exterior_shaft.tscn").instantiate()
shaft.set_reservoir_level(0.5)   # 0..1로 잘린다. 수면 −202 m … −176 m, 빛의 세기도 함께 변한다
shaft.spawn_transform(&"BridgeNorth")
```

| 스폰 마커 | 자리 |
| --- | --- |
| `BridgeNorth` | 북쪽 승강장, 다리를 향함 |
| `BridgeMiddle` | 다리 한가운데, 동쪽(미래)을 향함 |
| `BridgeSouth` | 남쪽 승강장, 다리를 향함 |

`animated = false`는 승강기, 깜박임, 저수조 흐름을 멈춘다(반복 가능한 캡처용).

## 3. 파일

| 경로 | 내용 |
| --- | --- |
| `tools/blender/exterior/common.py` | 메시 빌더, 재질 표, glb 내보내기 |
| `tools/blender/exterior/build_surface_kit.py` | 건물 14종, 역, 관리국 포털, 거리 집기, 차량 7종(+LOD). `--buildings`, `--street`, `--vehicles`로 나눠 만든다 |
| `tools/blender/exterior/street_fronts.py` | 건물 정면: 가게, 간판, 차양, 창문, 옥상 |
| `tools/blender/exterior/render_shop_windows.py` | 가게 안과 위층 창문의 그림(게임에 든 CC0 모형을 Cycles로 찍는다) |
| `tools/blender/exterior/bake_street_textures.py` | 간판 한 장(`street_signs.webp`)과 재질 8종(`street_surfaces.webp`) |
| `tools/blender/exterior/build_figures.py` | 인물 10종(+LOD 2단). 인자로 MPFB와 CC0 자산 묶음을 받는다 |
| `tools/blender/exterior/build_shaft_kit.py` | 갱 구조, 설비, 다리 |
| `game/stages/exterior/kit/{surface,shaft}/*.glb` | 키트. `<이름>_lod1`은 원경용, `<이름>_col`은 충돌체 |
| `game/stages/exterior/shaders/` | 무채색 재질과 그 거울판, 하늘, 노면, 비, 스카이라인, 빛줄기, 갱 벽, 저수조, 안개, 먼지, 격자 상판 |
| `game/stages/exterior/shared/` | `ExteriorKit`(glb에서 메시와 충돌 꺼내기), `ExteriorBatcher`(MultiMesh 묶기), `ExteriorRecords` |
| `game/stages/exterior/surface/`, `shaft/` | 씬 스크립트와 배치 |
| `game/stages/exterior/testing/` | 시험용 걷기/날기 카메라, 고정 샷, 플라이스루, 프레임 측정 |
| `game/stages/exterior/tools/make_scenes.gd` | 씬 파일과 `tests/visual/scenes/exterior_*.tscn`을 표에서 다시 쓴다 |
| `game/tests/unit/exterior/` | gdUnit4 시험 17개 |
| `game/tests/visual/captures/exterior/` | 최종 캡처 16장 |

키트를 다시 만들려면:

```
blender -b --factory-startup --python tools/blender/exterior/build_surface_kit.py
blender -b --factory-startup --python tools/blender/exterior/build_shaft_kit.py
blender -b --factory-startup --python tools/blender/exterior/build_figures.py -- <mpfb.zip> <system_assets.zip>
godot --headless --path game --import
godot --headless --path game -s res://stages/exterior/tools/make_scenes.gd
```

걸어 보려면 `tools/play.ps1 -Scene surface` 또는 `-Scene shaft`. 정해진 자리의 사진은
`tests/visual/scenes/street_demo.tscn`이 찍는다.

면이 무엇을 보여 주는지는 UV가 말한다. u가 0~1이면 간판 그림의 한 자리, −(n+1)/8이면 재질 n번을 벽을 따라
미터 단위로 이어 붙인 것, −9/8은 무늬 없음, −10/8은 전선(멀어지면 굵게 그려 끊기지 않는다), −11/8은 젖은 천이다.

## 4. 성능

1280×720, Ryzen 5 4500U 내장 그래픽, Vulkan Forward+. `street_demo.tscn -- --bench`가 자리마다 60프레임의
중앙값을 낸다(`--balanced`는 균형 화질). 이 노트북은 그래픽 칩 속도가 온도와 다른 프로그램에 따라 바뀌어서
같은 장면도 실행마다 다르다. 그래서 가장 좋은 값과 가장 나쁜 값을 함께 적는다(2026-12-26, 그래픽 칩이 쓴 시간).

| 화질 | 건널목 | 가게 앞 | 비고 |
| --- | --- | --- | --- |
| 균형 | 12.7 ~ 18.8 ms | 11.8 ~ 15.9 ms | 0.85배로 그려 키울 때 잰 값. 지금은 0.8배라 이보다 짧다 |
| 높음 | 23.6 ms | 19.0 ms | 한 번만 쟀다. 원래 크기, MSAA 2배와 SMAA |

프로세서가 그리기에 쓰는 시간은 1~1.6 ms다. 갱은 아직 같은 방법으로 재지 않았다.
한 자리에서 보이는 삼각형은 많아야 79만 개(한도 90만), 그리기 노드는 539개(한도 700)다.

줄인 것:

- 노면 반사를 SSR이나 반사 프로브 대신 뒤집힌 쌍둥이 메시로 했다. 쌍둥이는 디테일 텍스처와 스페큘러, 그림자가 없다.
- 무채색 재질의 삼면 투영(텍스처 3장)을 면이 가장 향하는 축 하나로 줄였다.
- 빛줄기와 안개 판의 깊이 버퍼 읽기(소프트 파티클)를 뺐다. 프레임마다 깊이 복사가 한 번 들었다.
- 그림자 거리 110 m → 70 m, 인물 고해상 LOD 거리 16 m → 9 m, 노면 물결 고리는 26 m 안에서만.
- 갱 벽은 메시 대신 평면 네 장과 셰이더로 했다. 창 5,000여 개가 그리기 호출 1번이다. 멀리 있는 창은 방을 계산하지 않는다.
- 저수조 위 안개 판 9겹 → 6겹. 갱에는 그림자 지는 빛이 없다.
- 볼류메트릭 포그, SSAO, SSR, SDFGI는 쓰지 않는다. 글로우만 켠다.

## 5. 통합할 때

- `game/project.godot`은 건드리지 않았다. 입력 맵(`move_*`, `sprint`, `jump`)은 시험 카메라만 쓰며 프로젝트에 이미 있는 것이다.
- 두 씬 모두 자기 WorldEnvironment를 만든다. 렌더링 트랙의 품질 설정과 합칠 때는 `own_environment = false`로 두고 바깥에서 환경을 주면 된다. 지상의 하늘 셰이더는 아래 반구가 위의 거울상이어야 반사가 맞는다(`exterior_sky.gdshader`).
- 충돌은 레이어 1의 StaticBody3D 하나씩이다.
- 플레이어 컨트롤러가 비를 가르게 하려면 `rain().wake_source`에 카메라를 넣는다.
- 저수조의 색 두 개는 `ShaftPlan.COLOUR_PAST`, `COLOUR_FUTURE`에 있다. 전역 셰이더 값 `world_chroma`는 읽지 않는다.
