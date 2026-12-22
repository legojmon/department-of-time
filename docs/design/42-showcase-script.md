# 42 · 쇼케이스 대본

> 15분 프롤로그의 모든 안내 방송(PA), 화면 글자, 쪽지. 박자는 [40](40-showcase-prologue.md), 공간은 [41](41-showcase-rooms.md), 소리 처리는 [43](43-showcase-audio.md).
> 번역 키는 `game/loc`의 CSV 키로 그대로 쓴다. 한국어가 원문이고 영어는 번역이다.

## 1. PA는 누구인가

사십 년 전에 녹음된 초대 총무과장의 목소리다. 하십시오체. 대본은 그 뒤로 한 번도 바뀌지 않았다. 친절하고, 정확하고, 듣는 사람이 누구인지 모른다. 농담을 하지 않는다. 웃긴 것은 듣는 쪽 사정이다(C15).

### 1.1 쓰는 규칙

[온보딩 §2.3], [소리 §0-5], [소리 §0-8]

- 한 줄은 한 문장, 4초 이내. 두 문장이 필요하면 큐 둘로 나누고 사이를 둔다.
- **조작 키를 말하지 않는다.** 물건과 제도만 말한다.
- 방마다 들어설 때, 목표를 이뤘을 때, 나갈 때만 말한다. 그 밖의 반응 대사는 방마다 세 개까지, 각각 한 번만.
- 이체 중에는 말하지 않는다. 이체가 멈춘 뒤 3초, 지정이 바뀐 뒤 5초를 기다린다.
- 매 줄 0.4초 앞에 두 음 차임(높은 음 → 낮은 음). 힌트는 다른 차임(한 음 두 번)에 "안내드립니다"로 시작한다.
- PA가 나오는 동안 세계 소리는 6dB 내려간다. 줄이 겹치면 줄을 세운다(끊지 않는다).
- 풀이 직후의 줄은 물건의 마지막 소리가 끝나고 1.5초 침묵 뒤에 온다.
- 자막은 항상 켜져 있고 22px 이상, 띠 불투명도 75% 이상. 자막은 늙지 않는다.
- 퍼즐이 없는 구간(계단, 회랑, 중앙 홀)에는 힌트 사다리가 없다. 20초 동안 다음 단계로 가지 않으면 그 단계의 줄을 한 번만 되풀이한다. 새 녹음은 없다.

### 1.2 연기 지시 공통

속도는 느리게(분당 약 280음절). 문장 끝을 내린다. 숫자는 한자어로 또박또박("사십 년", "십이 시간"). 감정을 싣지 않는다. "잘하셨습니다"는 칭찬이 아니라 확인이다.

## 2. 대사 — 순서대로

표의 `§`는 41번 문서의 공간 번호.

### 2.1 지상과 현관 (§1, §2)

| 키 | 한국어 | English | 방아쇠 | 연기·처리 |
|---|---|---|---|---|
| `pa.surface.wake` | 출근 시각입니다. 직원은 정문으로 입장하십시오. | It is time to report for work. Staff will enter by the main doors. | 0:02, 검은 화면 위에서. 이어서 화면이 열린다. | 42m 밖 관리국 벽의 스피커 하나. 거의 안 들릴 만큼 멀다. 메아리 없음(멈춘 공기). |
| `pa.surface.rain` | 비는 등록되지 않았습니다. 지나가셔도 좋습니다. | The rain is not registered. You may walk through it. | 반응. 빗속에서 4초 넘게 멈춰 있을 때. 한 번. | 같은 먼 스피커. |
| `pa.surface.citizen` | 시민은 관리국의 고객입니다. 만지지 마십시오. | Citizens are customers of the Department. Do not touch them. | 반응. 시민에게 부딪혔을 때. 한 번. | |
| `pa.porch.hatch` | 신규 사원은 총무과 지급 창구에 손을 넣어 주십시오. | New staff: place your hand in the General Affairs issue window. | 캐노피 아래로 들어섰을 때. | 여기서부터 가깝다. 캐노피 천장 스피커 둘. |
| `pa.porch.port` | 접속구는 양호합니다. 귀하의 손목은 관리국의 자산입니다. | Your port is in good order. Your wrist is the property of the Department. | 클램프가 케이블을 꽂은 직후. | 두 문장 사이 0.6초. |
| `pa.porch.issue` | 휴대용 이체기 T-01을 지급합니다. 분실 시 근속으로 변상합니다. | You are issued one portable transfer unit, T-01. Loss is repaid in years of service. | 손을 뺀 뒤. | |
| `pa.porch.calib` | 검수가 있겠습니다. 가로등의 두 시계를 같은 시각으로 맞추십시오. | Inspection. Set the two lamp-post clocks to the same time. | `pa.porch.issue` 뒤 1초. | 목표를 말한다. 방법은 말하지 않는다. |
| `pa.porch.single` | 받는 쪽이 없습니다. 시간은 혼자 옮겨지지 않습니다. | There is no receiver. Time does not move alone. | 반응. 대상 하나만 정하고 F를 두 번째 눌렀을 때. 한 번. | |
| `pa.porch.apart` | 두 시계가 더 멀어졌습니다. 시간은 준 만큼 받습니다. | The clocks are now further apart. Time is received exactly as it is given. | 반응. 두 시계가 0시와 12시 끝에 닿았을 때. 한 번. | |
| `pa.porch.locked` | 사람은 인적자원부 소관입니다. | People are a matter for Human Resources. | 반응. 접속구 달린 시민을 겨눠 `잠김`이 떴을 때. 한 번. | |
| `pa.porch.done` | 검수 필. 시간은 만들 수도 없앨 수도 없습니다. | Inspection passed. Time can be neither made nor destroyed. | 두 시계가 맞은 뒤 1.5초. | "검수 필"은 도장 소리와 겹친다. 표어의 앞 절만. 뒷 절("그러니 당신 것을 주십시오")은 제3교육실 벽에 글자로 있다. |
| `pa.welcome` | 시간 관리국에 처음 오신 것을 환영합니다. | Welcome to your first day at the Department of Time. | 정문이 열릴 때. **그리고 정산 직후에 한 번 더.** | 같은 녹음 파일을 두 번 쓴다. 다시 녹음하지 않는다. 두 번째는 0.5초의 테이프 감기는 소리 뒤에. |

### 2.2 도착 홀, 승강기, 중앙 홀, 다리 (§3~§6)

| 키 | 한국어 | English | 방아쇠 | 연기·처리 |
|---|---|---|---|---|
| `pa.hall.stamp` | 출근이 기록되었습니다. 좋은 하루를 반납하시기 바랍니다. | Your attendance is recorded. Please return a good day. | 검표기가 카드를 찍은 직후. | 홀 잔향(긴 꼬리). 천장 스피커 셋, 거리 ÷ 343초씩 늦게. [소리 §5] |
| `pa.hall.reserve` | 현재 비축 시간은 여섯 시간 십사 분입니다. 동요하지 마십시오. | Current reserves stand at six hours and fourteen minutes. Do not be alarmed. | 반응. 전광판을 2초 바라봤을 때. 한 번. | |
| `pa.lift.enter` | 교육동은 지하 2층입니다. 승강기는 떨어지지 않습니다. | Training is on basement two. The lift will not fall. | 승강기 문이 닫힌 뒤. | 승강기 안 작은 스피커. 좁은 소리. |
| `pa.lift.glow` | 아래에 보이는 빛은 귀하가 오늘 벌어 주실 시간입니다. | The light below is the time you will earn for us today. | 하강 12초, B1 고리를 지날 때. | 이 방송의 유일하게 "아름다운" 줄. 그래도 평평하게. |
| `pa.b2.mirror` | 용모를 확인하십시오. 색이 묻어 있으면 신고하십시오. | Check your appearance. Report any colour on your person. | 거울 앞 2m 안을 지날 때(첫 방문). | |
| `pa.bridge.young` | 교육동은 다리 건너편입니다. 난간에 기대지 마십시오. | Training is across the bridge. Do not lean on the railing. | 다리에 첫 발을 디딜 때. | 갱 전체에 울리는 큰 스피커. 2초짜리 반사음 하나. |
| `pa.bridge.gate_young` | 근속이 부족합니다. | Insufficient service. | 반응. 젊은 몸으로 `장기 근속자 전용` 검표기에 손목을 댔을 때. | 검표기 자체의 작은 스피커. 짧게. |

### 2.3 제1교육실 「값」과 휴게 전실 (§7, §8)

| 키 | 한국어 | English | 방아쇠 | 연기·처리 |
|---|---|---|---|---|
| `pa.edu01.enter` | 제1교육실입니다. 출구는 서류함 뒤에 있습니다. 출구로 나가십시오. | Training Room One. The exit is behind the filing cabinet. Leave by the exit. | 입구 문이 닫힌 뒤 1초. | 세 문장을 큐 셋으로. 사이 0.5초. |
| `pa.edu01.cake` | 케이크는 귀하의 첫 출근을 축하하는 것입니다. 두 시간 전에 구웠습니다. | The cake is to celebrate your first day. It was baked two hours ago. | 반응. 케이크를 2초 바라봤을 때. 한 번. | 이 줄이 값을 아깝게 만든다. |
| `pa.edu01.clock_full` | 벽시계는 열두 시간까지만 근무합니다. | The wall clock works twelve hours and no more. | 반응. 시계가 가득 찼을 때. 한 번. | |
| `pa.edu01.solve` | 잘하셨습니다. | Well done. | 서류함이 서고 1.5초 뒤. | |
| `pa.edu01.solve_cake` | 케이크는 귀하의 것이었습니다. | The cake was yours. | `solve` 뒤 1.3초. 케이크가 `마르고 갈라짐` 이상일 때. | 과거형에 힘을 주지 않는다. |
| `pa.edu01.solve_alt` | 아직 드실 수는 있습니다. | It is still edible. | `solve` 뒤 1.3초. 케이크가 `크림 꺼짐`까지만일 때. | |
| `pa.edu01.solve_struck` | 드시지 마십시오. | Do not eat it. | `solve` 뒤 1.3초. 케이크가 `곰팡이` 이상이거나 말소일 때. | |
| `pa.edu01.exit` | 값은 치러졌습니다. 다음 교육실로 이동하십시오. | The price has been paid. Proceed to the next room. | 출구 문을 연 뒤. | |
| `pa.rest.coffee` | 커피는 사 분입니다. 신입 사원에게는 아직 사 분이 없습니다. | Coffee costs four minutes. A new employee does not yet have four minutes. | 전실에 들어선 뒤 1초. | |

### 2.4 제2교육실 「방향」과 검표 전실 (§9, §10)

| 키 | 한국어 | English | 방아쇠 | 연기·처리 |
|---|---|---|---|---|
| `pa.edu02.enter` | 제2교육실입니다. 출구는 얼음 뒤에 있습니다. 교육 녹음은 구십오 분째 재생 중입니다. | Training Room Two. The exit is behind the ice. The training tape is in its ninety-fifth minute. | 입구 문이 닫힌 뒤 1초. | 큐 셋. 방 안의 녹음기에서는 같은 목소리가 웅얼웅얼 강의하고 있다(§4.2). |
| `pa.edu02.worse` | 출구가 더 멀어졌습니다. 수고하셨습니다. | The exit is now further away. Thank you for your effort. | 반응. 얼음이 시작보다 젊어진 채로 이체가 멈춘 뒤 3초. 한 번. | 꾸짖지 않는다. 정말로 수고했다고 한다. |
| `pa.edu02.solve` | 잘하셨습니다. 방향은 직원이 정합니다. | Well done. Direction is decided by the employee. | 얼음이 뚫리고 1.5초 뒤. | |
| `pa.edu02.solve_tape` | 교육 녹음 제2강은 없던 일이 되었습니다. 수강은 완료로 처리합니다. | Lecture Two has not happened. It is recorded as attended. | `solve` 뒤 1.3초. | 방 안 녹음기는 이제 5분 지점을 처음처럼 읽고 있다. |
| `pa.edu02.solve_alt` | 벽시계도 이십 분을 보탰습니다. 절약은 미덕입니다. | The wall clock contributed twenty minutes. Thrift is a virtue. | `solve_tape` 대신. 시계의 잔고를 썼을 때. | |
| `pa.gate.seal` | 직원 부담선의 봉인을 해제합니다. | The staff liability line is now unsealed. | 칼날이 봉인지를 끊은 직후. | 검표기의 작은 스피커. |
| `pa.gate.approved` | 직원 부담에는 결재가 필요 없습니다. 이미 결재되어 있습니다. | Staff liability requires no approval. It has already been approved. | `seal` 뒤 0.8초. | 벽의 표어와 같은 문장. 무엇을 하라는 말은 없다. |

### 2.5 제3교육실 「그릇」 (§11)

| 키 | 한국어 | English | 방아쇠 | 연기·처리 |
|---|---|---|---|---|
| `pa.edu03.enter` | 제3교육실입니다. 출구는 사십 년 전에 닫혔습니다. 출구로 나가십시오. | Training Room Three. The exit closed forty years ago. Leave by the exit. | 입구 문이 닫힌 뒤 1초. | 제1교육실과 같은 틀의 문장. |
| `pa.edu03.pot_full` | 화분은 구십 일까지만 삽니다. | The plant lives ninety days and no longer. | 반응. 화분이 말소 직전에서 멈췄을 때. 한 번. | |
| `pa.edu03.pot_struck` | 화분 한 점이 말소되었습니다. 변상은 필요 없습니다. 기록만 남습니다. | One potted plant has been struck off. No repayment is required. Only the record remains. | 반응. 화분 말소. | |
| `pa.edu03.solve` | 잘하셨습니다. | Well done. | 셔터가 다 올라가고 **3초** 뒤. | 평소보다 긴 침묵. 플레이어가 자기 손을 볼 시간. |
| `pa.edu03.service` | 장기 근속을 축하드립니다. | Congratulations on your long service. | `solve` 뒤 1.5초. | P35. 진심으로 축하한다. |
| `pa.edu03.reclose` | 출구가 다시 닫혔습니다. 반납은 정산대에서 받습니다. | The exit has closed again. Returns are accepted at the settlement stand. | 반응. 연 뒤에 되돌려 줘서 셔터가 닫혔을 때. 한 번. | 답("지고 가라")을 말하지 않는다. 창구가 다르다고만 한다. |
| `pa.edu03.threshold` | 반출 결재. | Removal approved. | 문턱을 넘는 순간. | P28. 도장 소리와 함께. 두 낱말뿐. |

### 2.6 회랑, 다리, 중앙 홀 (§12~§14)

| 키 | 한국어 | English | 방아쇠 | 연기·처리 |
|---|---|---|---|---|
| `pa.stairs.old` | 계단은 스물네 단입니다. 장기 근속 사원께서는 천천히 오르십시오. | There are twenty-four steps. Long-serving staff may take their time. | 계단 첫 단. | 큐 둘. **PA는 늙은 귀에도 또렷하다.** 세계 소리만 먹먹하다. 관리국은 "어르신"이라고 하지 않는다. 주름은 직급이다. |
| `pa.remit.prompt` | 납부기입니다. 오늘 맡으신 교육실의 시간을 납부하십시오. | This is the remittance unit. Remit the time held in your training rooms. | 계단을 다 올랐을 때. | |
| `pa.remit.done` | 납부가 완료되었습니다. 관리국은 귀하의 실적에 감사드립니다. | Remittance complete. The Department thanks you for your performance. | 납부 장면이 끝나고 음악 M1의 마지막 화음 뒤. | 숫자는 말하지 않는다(풀이마다 다르다). 숫자는 전표에. |
| `pa.remit.you` | 귀하는 납부 대상이 아닙니다. 정산 대상입니다. 중앙 홀로 이동하십시오. | You are not subject to remittance. You are subject to settlement. Proceed to the central hall. | `done` 뒤 2초. 필수 대사. | 큐 셋. |
| `pa.gallery.gate` | 근속이 확인되었습니다. 장기 근속자 전용 통로입니다. | Service confirmed. This passage is for long-serving staff. | 회랑 끝 검표기가 열릴 때. | 3분 전의 "근속이 부족합니다"와 짝. |
| `pa.gallery.unpaid` | 납부가 확인되지 않습니다. 납부기는 계단 위에 있습니다. | Remittance not confirmed. The remittance unit is at the top of the stairs. | 반응. 납부하지 않고 회랑 끝 검표기에 손목을 댔을 때. | 검표기의 작은 스피커. |
| `pa.bridge.old` | 직원 여러분, 장기 근속 사원이 지나가십니다. 예를 갖추십시오. | Attention all staff. A long-serving employee is passing. Show your respect. | 다리에 발을 디딜 때. | 갱 전체 스피커. 건너편 고리의 회색 직원들이 고개를 숙인 채 멈춰 있다. |
| `pa.bridge.lean` | 난간에 기대셔도 좋습니다. | You may lean on the railing. | 다리 가운데(20m). | 젊을 때의 "기대지 마십시오"와 짝. |
| `pa.b2.colour` | 용모가 단정하지 않습니다. 색이 묻었습니다. | Your appearance is not in order. There is colour on you. | 거울 앞 2m(두 번째 방문). | |
| `pa.b2.photo` | 장기 근속 기념 촬영이 있겠습니다. 발자국 위에 서십시오. | A long-service photograph will be taken. Stand on the footprints. | `colour` 뒤 1초. | |
| `pa.b2.cradle` | 정산대에 손목을 올려 주십시오. | Place your wrist on the settlement stand. | 플래시 뒤 2초, 덮개가 물러난 뒤. | |
| `pa.b2.partial` | 정산은 끝까지 하셔야 합니다. 근속은 양도되지 않습니다. | Settlement must be completed. Service is not transferable. | 반응. 정산 도중 손을 뗐을 때. 한 번. | |
| `pa.b2.settled` | 정산이 완료되었습니다. 귀하의 근속 연수는 영 년입니다. | Settlement complete. Your length of service is zero years. | 정산이 끝나고 1.5초 뒤. | "영 년"을 또박또박. |
| `pa.welcome` (재사용) | 시간 관리국에 처음 오신 것을 환영합니다. | Welcome to your first day at the Department of Time. | 액자등이 다 켜진 뒤 1초. | 2분에 들은 것과 **같은 파일**. |
| `pa.b2.hang` | 근속 기록 사진은 빈 액자에 걸어 주십시오. | Please hang your service photograph in the empty frame. | 사진이 배출구에서 나온 뒤. | |
| `pa.end.first` | 본 안내 방송은 최초 출근자에게만 제공됩니다. | This announcement is provided to first-day staff only. | 사진을 걸어 화면이 꺼진 뒤 1초. 검은 화면. | 차임 없음. 잔향 없음. 가장 가까이에서. |
| `pa.end.surface` | 지상 복귀까지 이십사 일입니다. 등록은 색을 돌려드립니다. | Twenty-four days until the return to the surface. Registration gives you your colour back. | 마지막 지상 장면 4초 지점. | 첫 줄과 같은 먼 스피커. |

### 2.7 어디서나

| 키 | 한국어 | English | 방아쇠 | 연기·처리 |
|---|---|---|---|---|
| `pa.sys.reset` | 결재가 반려되었습니다. 처음부터 다시 올리십시오. | Approval denied. Please resubmit from the beginning. | R 되감기(700ms)가 끝난 뒤. 방마다 처음 한 번만 음성, 그 뒤로는 도장 소리만. | |
| `pa.sys.struck` | 물품 한 점이 말소되었습니다. 기록만 남습니다. | One item has been struck off. Only the record remains. | 말소(전용 줄이 없는 물건). | |
| `pa.sys.reassign` | 새 직원이 배정되었습니다. | A new employee has been assigned. | 착용자가 90년에 닿아 쓰러진 뒤 2초(P37). | 검은 화면 위에서. |
| `pa.sys.predecessor` | 전임자의 근속에 감사드립니다. | We thank your predecessor for their service. | `reassign` 뒤, 다음 복제가 걸어 들어올 때. | |
| `pa.sys.idle` | 자리를 비우셨습니다. 결근 처리됩니다. | You have left your post. You are marked absent. | 부스 모드, 무입력 90초. 초기화 직전. | |
| `pa.sys.limit` | 정년에 도달하셨습니다. 추가 부담은 불가합니다. | You have reached retirement age. No further liability is possible. | 자르는 순서 2를 탔을 때만: 90년 − 1ms에서 다시 누름. | |

## 3. 힌트 사다리

방아쇠는 [41](41-showcase-rooms.md) §0.4. 모든 줄은 힌트 차임 뒤에 온다. H1은 물건이 스스로 눈에 띄는 것과 함께 나온다.

| 키 | 한국어 | English | 함께 일어나는 일 |
|---|---|---|---|
| `pa.porch.hint1` | 안내드립니다. 시계는 두 개입니다. 이체기의 끝도 두 개입니다. | For your information: there are two clocks. The transfer unit also has two ends. | 두 시계가 한 번씩 째깍 소리를 낸다. |
| `pa.porch.hint2` | 안내드립니다. 늦은 시계에서 덜어 이른 시계에 주십시오. | For your information: take from the late clock and give to the early one. | |
| `pa.porch.hint3` | 안내드립니다. 아홉 시 시계를 과거로, 세 시 시계를 미래로 정하십시오. | For your information: mark the nine o'clock clock as past and the three o'clock clock as future. | 팔뚝의 파랑, 주황 띠가 번갈아 깜박인다. |
| `pa.edu01.hint1` | 안내드립니다. 서류함은 이틀 전에 넘어졌습니다. | For your information: the cabinet fell two days ago. | 서류함의 접속구가 반짝인다. |
| `pa.edu01.hint2` | 안내드립니다. 서류함의 이틀은 누군가 받아야 합니다. | For your information: someone must receive the cabinet's two days. | 케이크 유리 덮개에 빛이 스친다. |
| `pa.edu01.hint3` | 안내드립니다. 이 방에서 이틀을 받을 수 있는 것은 케이크뿐입니다. | For your information: in this room, only the cake can receive two days. | |
| `pa.edu02.hint1` | 안내드립니다. 얼음은 시간이 지나면 녹습니다. | For your information: ice melts as time passes. | 얼음에서 물 한 방울 소리. |
| `pa.edu02.hint2` | 안내드립니다. 얼음에 필요한 것은 과거가 아니라 미래입니다. | For your information: what the ice needs is not a past but a future. | 녹음기의 릴이 한 번 덜컥한다. |
| `pa.edu02.hint3` | 안내드립니다. 교육 녹음의 구십 분을 얼음에 주십시오. | For your information: give ninety minutes of the training tape to the ice. | |
| `pa.edu03.hint1` | 안내드립니다. 사십 년을 받을 그릇을 찾으십시오. | For your information: find a vessel that can receive forty years. | 미터의 착용자 줄이 한 번 밝아진다. |
| `pa.edu03.hint2` | 안내드립니다. 값을 치를 물건이 없을 때를 위한 제도가 있습니다. 직원 부담입니다. | For your information: there is a provision for when no item can pay. It is called staff liability. | 케이블 끝이 손목 쪽으로 움찔한다. |
| `pa.edu03.hint3` | 안내드립니다. 셔터 하나만 정하십시오. 나머지는 귀하가 받습니다. | For your information: mark the shutter alone. You will receive the rest. | 사원증 사진이 늙은 얼굴을 1초 보여 준다. |

## 4. 화면과 세계의 글자

### 4.1 미터와 멈춤 사유 (HUD)

글꼴: 한글 Pretendard, 숫자 IBM Plex Mono. 60세를 넘으면 한 단계 크게(`장기 근속자 복지`). [시간 §4.4]

| 키 | 한국어 | English | 언제 |
|---|---|---|---|
| `hud.past` | ◀ 과거 | ◀ PAST | 과거 대상 줄 머리 |
| `hud.future` | ▶ 미래 | ▶ FUTURE | 미래 대상 줄 머리 |
| `hud.wearer` | 사원 000001 | EMPLOYEE 000001 | 착용자 줄(봉인 해제 뒤) |
| `hud.wearer_sealed` | 직원 부담 — 봉인됨 | STAFF LIABILITY — SEALED | 착용자 줄(봉인 중, 회색) |
| `hud.sum` | Σ 0 | Σ 0 | 이체 중 가운데 표시 |
| `reason.no_pair_sealed` | 짝 없음 · 직원 부담선 봉인 중 | NO PARTNER · LIABILITY LINE SEALED | 대상 하나 + F (봉인 중) |
| `reason.no_port` | 접속구 없음 | NO PORT | 미등록 물건 |
| `reason.locked_hr` | 잠김 — 인적자원부 결재 필요 | LOCKED — HR APPROVAL REQUIRED | 다른 사람(P33) |
| `reason.range` | 범위 밖 — 12 m | OUT OF RANGE — 12 m | |
| `reason.full` | 그릇이 찼습니다 | VESSEL FULL | 미래 쪽이 life에 닿음 |
| `reason.empty` | 과거 잔고 없음 | NO PAST BALANCE | 과거 쪽이 floor에 닿음 |
| `reason.short` | 그릇 부족 | VESSEL TOO SMALL | 잔상 단계, 받는 쪽 그릇이 목표보다 작음 |
| `reason.last` | 말소 직전 | ONE STEP FROM STRIKE-OFF | K3로 멈췄을 때 |
| `reason.clearance` | 통로 확보 필요 | CLEAR THE DOORWAY | K6 |
| `reason.closed` | 결재 완료 · 장부 마감 | APPROVED · BOOKS CLOSED | K7 |
| `reason.relay` | 중계 범위 밖 | OUT OF RELAY RANGE | 다른 방의 물건(K8). 회랑에서 내려다본 교육실, 복도에서 본 제3교육실 |
| `reason.retire` | 정년 도달 — 추가 부담 불가 | RETIREMENT AGE — NO FURTHER LIABILITY | 자르는 순서 2 |
| `event.stamp` | (사건 이름) — 성립 / 해제 | (event) — IN EFFECT / LIFTED | 사건을 넘을 때 200ms |

### 4.2 간판, 팻말, 표어

글꼴: 간판 마루 부리, 번호와 층수 Barlow Condensed.

| 키 | 어디 | 한국어 | English |
|---|---|---|---|
| `sign.bureau` | 정면, B1 고리 | 시간 관리국 | DEPARTMENT OF TIME |
| `sign.hatch` | 현관 | 총무과 지급 창구 | GENERAL AFFAIRS · ISSUE |
| `sign.seal` | 케이블 봉인지 | 직원 부담선 · 봉인 · 인적자원부 | STAFF LIABILITY LINE · SEALED · HR |
| `sign.calib` | 가로등 | 검수 시계 (가) / (나) | INSPECTION CLOCK A / B |
| `sign.board` | 도착 홀 | 소진까지 06:14:45 | DEPLETION IN 06:14:45 |
| `sign.calendar` | 도착 홀 | 지상 복귀까지 24일 | 24 DAYS TO SURFACE RETURN |
| `sign.mirror` | 중앙 홀 | 용모 단정 | TIDY APPEARANCE |
| `sign.stand` | 중앙 홀 바닥 | 여기 서십시오 | STAND HERE |
| `sign.longservice` | 액자 벽 | 장기 근속 사원 | LONG-SERVICE STAFF |
| `sign.frame` | 액자 캡션 | 제{n}회 · 근속 {년}년 {일}일 | No. {n} · SERVICE {y} YEARS {d} DAYS |
| `sign.card` | 출근 카드의 도장 셋 | 검수 필 / 첫 출근 / 납부 필 | INSPECTED / FIRST DAY / REMITTED |
| `sign.gate_old` | 다리 끝 검표기 | 장기 근속자 전용 · 근속 20년 이상 | LONG-SERVICE STAFF ONLY · 20 YEARS OR MORE |
| `sign.cabinet` | 서류함 꼬리표 | 넘어짐 — 2일 전 | FELL — 2 DAYS AGO |
| `sign.cake` | 케이크 카드 | 축 첫 출근 — 총무과 일동 | CONGRATULATIONS ON YOUR FIRST DAY — GENERAL AFFAIRS |
| `sign.tape` | 녹음기 | 신입 교육 제2강 · 방향 · 120분 | INDUCTION LECTURE 2 · DIRECTION · 120 MIN |
| `sign.coffee` | 자판기 | 커피 — 4분 | COFFEE — 4 MIN |
| `sign.pocket` | 휴게 전실 | 주머니는 횡령의 시작입니다 | A POCKET IS WHERE EMBEZZLEMENT BEGINS |
| `sign.approved` | 검표 전실 | 직원 부담에는 결재가 필요 없습니다. 이미 결재되어 있습니다. | STAFF LIABILITY REQUIRES NO APPROVAL. IT IS ALREADY APPROVED. |
| `sign.shutter` | 방화 셔터 | 비상 폐쇄 — 40년 전 (교육용) | EMERGENCY CLOSURE — 40 YEARS AGO (TRAINING) |
| `sign.yours` | 제3교육실 벽 | 시간은 만들 수도 없앨 수도 없습니다. 그러니 당신 것을 주십시오. | TIME CAN BE NEITHER MADE NOR DESTROYED. SO PLEASE GIVE YOURS. |
| `sign.privilege` | 계단참 | 늙는 것은 특권입니다. 특권에는 결재가 필요합니다. | AGEING IS A PRIVILEGE. PRIVILEGES REQUIRE APPROVAL. |
| `sign.stand_closed` | 회랑 정산대 | 점검 중 — 중앙 홀 정산대를 이용하십시오 | OUT OF SERVICE — USE THE CENTRAL HALL STAND |
| `sign.proof` | 3인칭 전환 틀 | 직원 부담 증빙 · 000001 | PROOF OF STAFF LIABILITY · 000001 |

### 4.3 전표

납부 전표와 정산 전표의 문안과 숫자는 [41](41-showcase-rooms.md) §12.2, §14. 숫자는 플레이어의 실제 풀이에서 계산해 찍는다. 글꼴 IBM Plex Mono.

### 4.4 제목과 끝

| 키 | 한국어 | English | 처리 |
|---|---|---|---|
| `title.count` | {n}번째 첫 출근 (기본 1,848) | FIRST DAY NO. {n} | 검은 화면, 종이색 `#F5F4E9`, 마루 부리. 2초. 숫자는 출근 계수기에서 읽는다. P37 재배정이 있었으면 1,849. 부스 계수기가 켜져 있으면 판마다 오른다. |
| `title.name` | 시간 관리국 | DEPARTMENT OF TIME | 그 아래. 도장 빨강 `#B23A2E` 도장이 "쾅" 찍힌다. |
| `end.thanks` | 수고 반납하십시오. | Please return your effort. | 마지막 장면 뒤. 유인 화면으로 넘어가기 전 2초. |
| `attract.next` | 다음 출근: {n}번째 | NEXT ARRIVAL: No. {n} | 유인 화면. |

### 4.5 조작 그림

글자가 아니라 그림으로. 처음 세 번 쓸 때까지, 그리고 그 동작 없이 20초가 지나면 다시 뜬다. 걷기, 보기, 점프(지상에서 한 번), 지정(왼쪽·오른쪽 마우스), F(누르고 있기), Q(바꾸기), R(누르고 있기), E. [온보딩 §0-1]

## 5. 방 안의 다른 목소리

### 5.1 제2교육실의 강의 녹음

같은 성우, 같은 체인, 한 단계 더 낡게. 뜻이 들릴 듯 말 듯한 크기(−24dB)로 계속 돈다. 95분 지점의 내용:

> …따라서 방향은 직원이 정합니다. 물건은 방향을 모릅니다. 물건은 받은 만큼 늙고, 준 만큼 젊어질 뿐입니다. 다음은 구십육 분입니다…

되감으면 거꾸로 들린다. 5분 지점에 멈추면 이렇게 읽고 있다:

> …신입 사원 여러분, 제2강입니다. 오늘 배울 것은 방향입니다. 방향에는 두 가지가 있습니다…

플레이어가 지운 것이 바로 지금 배운 내용의 강의였다는 것은, 듣는 사람만 안다.

### 5.2 다른 직원들

말하지 않는다. 멈춘 자세로 서 있거나 앉아 있다. 인사말("처음 뵙겠습니다", "수고 반납하십시오")은 2막의 것이고 쇼케이스에서는 `end.thanks`의 글자로만 쓴다.

## 6. 쪽지 (복제들이 남긴 것)

전부 선택 사항이다. 읽지 않아도 아무것도 놓치지 않는다. 글꼴 나눔손글씨 펜. 작다. 자르는 순서 1번.

| 키 | 어디 | 한국어 | English | 비고 |
|---|---|---|---|---|
| `note.cake` | 제1교육실, 케이크 카드 뒷면 | 맛은 모른다. 한 번도 못 먹었다. | I don't know how it tastes. I never once got to eat it. | 유리 덮개를 돌아가 봐야 보인다. |
| `note.winch` | 제3교육실, 권양기 상자 옆면에 긁은 글씨 | 여기서 늙는다. 괜찮다. 건너가면 돌려놓는다고 한다. | You grow old here. It's all right. They say they put it back once you cross. | 젊은 눈으로만 읽힌다(0.5m 거리). |
| `note.rail` | 회랑 난간, 납부기 옆 | 돌려놓는 게 아니다. 가져가는 거다. —어제의 나 | They don't put it back. They take it. —Me, yesterday | 굵게 긁어 늙은 눈으로도 1.7m 밖에서 읽힌다. |
| `note.frame` | 중앙 홀, 빈 액자의 안쪽 | 나도 봤다. | I saw it too. | 사진을 걸려고 다가가면 보인다. 사진이 그것을 덮는다. |

## 7. 녹음 목록 요약

- 필수 대사 43줄(§2.1~2.6에서 "반응"이 아닌 것. `pa.welcome`은 파일 하나), 반응 대사 15줄, 어디서나 6줄, 힌트 12줄, 강의 녹음 2토막(각 25초). 합계 78개 파일, 총 길이 약 6분.
- `pa.welcome`은 한 번만 녹음한다. 두 번 쓰는 것이 이 대본의 반전이다.
- 숫자가 들어간 줄(`pa.hall.reserve`, `pa.end.surface`, `pa.rest.coffee`)은 세계 설정이 바뀌면 다시 녹음해야 한다. 전광판 숫자와 한 쌍으로 관리한다.
- 목소리를 사람으로 할지 합성으로 할지는 O4. 어느 쪽이든 마른 48kHz 원본을 받아 [43](43-showcase-audio.md) §4의 체인을 거친다.
