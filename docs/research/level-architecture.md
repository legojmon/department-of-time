# 레벨 = 건축 · Level design as architecture, wayfinding and map structure

Key: `level-architecture`. Covers architecture theory for levels, wayfinding research, light and colour guidance, map structures and hubs, blockout, pacing. It ends with a facility map for the whole game and a 5-space showcase map.

Tags: **[Study]** empirical research · **[Practitioner]** developer talks, commentary, postmortems · **[Secondary]** journalism, encyclopedias, summaries · **[Not opened]** cited only through another source. Repo decisions are cited by id (`C19`, `P26`) from `docs/DECISIONS.md`.

---

## 0. 요약 · Ten findings

1. **The central shaft is the organizing principle for the whole facility.** Navigation in large virtual worlds improves when the world is split into distinct parts, under one simple organizing principle, with frequent directional cues [Darken & Sibert 1996, Study].
   - Up the shaft is grey light from the frozen surface.
   - Down the shaft is the colour glow of the reservoir.
2. **In a black-and-white world, colour is the strongest weenie (visual magnet).**
   - Spend it only on registered objects, so it keeps meaning "time level" (P20).
   - Mirror's Edge guided players by turning objects red against mostly white outdoor environments [Wikipedia, Secondary].
3. **Light the critical path brighter.**
   - In VR, people chose lit and wider corridors at T-junctions [Vilar et al. 2012, Study].
   - In one Portal chamber, Valve put warm light on the target box against cool chamber light and aimed shadows at it [Portal commentary, Practitioner].
4. **Tall ceilings (C19) carry one risk: players rarely look up** [Portal commentary, Practitioner]. Keep puzzle-critical items at eye level and use the height for atmosphere and landmarks.
5. **Keep routes between landmark sightings to two turns or fewer.**
   - Direction estimates got clearly worse after three 90° turns.
   - A compass did not help [Ruddle et al. 1998, Study].
6. **Use "chambers on a spine" as the map structure.**
   - Portal-style readable puzzle rooms.
   - Hung off a believable, interconnected vertical facility, like Talos I and the Souls/Prime worlds [Game Developer 2017; Kollar 2011].
7. **Teach one concept per room in four beats: introduce, develop, twist, conclude** [Nutt 2012, Practitioner].
   - The showcase's three classrooms plus the first payment fit these beats exactly.
8. **Tension is a lighting curve.**
   - Rising contrast builds tension, and falling contrast releases it [Seif El-Nasr et al. 2007].
   - Payment flattens the light. It should be a release that feels wrong (C15).
9. **Schedule relax beats.**
   - L4D's director holds 30 to 45 s of low threat after each peak [Booth 2009, Practitioner; a co-op shooter].
   - Players learn better when not stressed [Swift & Wolpaw 2008; a slide bullet from playtesting, Practitioner, not a study].
10. **The first blockout will fail; plan for it.** The cycle is sketch, build, playtest with new players, art pass, then announcer lines last [Reeves 2010; Level Design Book].

---

## 1. 건축적 원리 · Architectural principles

### 1.1 Prospect, refuge, shadow, shade (Totten)

Totten, an architect, builds on Hildebrand's work [Totten 2011, Practitioner]:

- **Prospects** are exposed spaces with long views.
- **Refuges** are partly enclosed spots for looking out unseen.
- **Sequence:** good levels alternate refuge → prospect → secondary refuge.
- **Shadow** hides objects and the nature of a space, and breeds dread. **Shade** is the middle ground between light and shadow: it obscures things and invites curiosity.
- Shadow alone can divide a space: the shadowed part of one room reads as a second room.

Refuges set a calmer rhythm, and prospects carry tension [Reeve 2018, Secondary].

What this means for us:

- **Each dead-zone entrance is a refuge.** A 2.4 m-high vestibule where sound dulls (`00-world` §7) overlooks the room before the player steps in. The room beyond is the prospect: tall, still, dust in one shaft of light.
- **The watcher has the refuge; the player stands in the prospect.** Portal's frosted observation rooms were built to make players feel watched at all times [Portal commentary, Lovejoy, Chamber 00].
  - Each classroom gets a dark frosted window high on one wall, the instructors' gallery (교관 통로).
  - Nobody is in it. The 안내 방송 seems to come from it.
- **Live corridors get shade; dead zones get shadow.** Live corridors use diffuse fluorescent shade. Dead zones use one hard key and real shadow (style bible §5). Dread lives in the corners, never on the puzzle objects.

### 1.2 Withheld views and "pancaking"

Totten cites Alexander's "Zen View": a glimpsed view rewards more than an open one, so show the goal and make the player earn it. He warns against floors that repeat across a complex ("pancaking"). He also criticises Final Fantasy XIII's long linear tunnels, which lost the sense of geographic progress that the older world map gave [Totten 2010, Practitioner].

- **Zen View here:**
  - The elevator ride shows a far-off colour glow at the shaft bottom, the reservoir (reached in Act 3).
  - The arrival hall frames the stopped clock tower in a window: visible and never reachable.
- **Anti-pancaking is mandatory for ten department floors.** Every floor differs in plan type, section, material, fixtures, sound and pipe count. Only the elevator lobby stays identical (§6.3).

### 1.3 Molding and the four-beat lesson

I could not open Totten's book, so "molding" here is my reading: shaping habits through repeated, rewarded spatial patterns [Totten 2014/2019, Not opened]. The practitioner evidence:

- **Four beats.** Hayashida describes the structure as introduce, develop, twist, conclude, likening it to the four-panel kishōtenketsu form, and insists on "a core concept" per level [Nutt 2012, Practitioner].
- **Split hard lessons.** Portal broke a double energy-ball redirection that testers struggled with into a three-section progression. Later testers then grasped it much quicker [Swift 2008, Practitioner].
- **Clean room first.** Portal 2 chambers start from one key aspect of one mechanic. A new mechanic is first taught in a clean room; later chambers take a learned rule and turn it on its head [Reeves 2010, Secondary].
- **Remove false lessons.** Half-Life 2 removed a zombie flinch because it taught testers that the gravity gun was a weapon [HL2 commentary, Kerry Davis].

Habits to mold in the first 15 minutes:

- A brass port glint means you can aim at it.
- A lit door frame means forward.
- The time clock (출근 기록기) is a checkpoint.
- The mirror is where you check yourself.
- A grey pipe leads to work.
- Flowing colour leads back to the shaft.

### 1.4 Ceiling height vs. where eyes go (C19)

- **Evidence for height.** In consumer-research experiments, high ceilings primed "freedom" and relational processing, and low ceilings primed confinement and item-specific processing [Meyers-Levy & Zhu 2007, Study; not games, so transfer is speculative]. That modestly favours tall puzzle rooms (seeing relations between objects) and lower alcoves for reading notes.
- **Evidence against.** Valve: "without some serious prompting, players will rarely look up" (Barnett, Escape Part 2, where a ladder is the prompt). Valve also moved fixed exit portals onto pistons because testers would not look up to find them (Van Buren, Chamber 10) [Portal commentary, Practitioner].
- **Scale warning.** Level Design Book warns that copying real architecture makes levels feel too big [Level Design Book, Metrics page, Practitioner].

**Resolution.**

- Rooms are tall in section and compact in plan.
- Everything a puzzle needs sits in a **0.4 to 2.6 m interaction band**.
- Above that band go the gallery, pipes, light shafts and hanging dust.
- Anything critical above 3 m gets a motion-plus-sound prompt (§7, Ed3 flange).

---

## 2. 도시의 이미지 · Lynch's five elements in the bureau

Lynch's *The Image of the City* (MIT Press, 1960) describes the mental image of a city as five elements:

- paths (channels of movement)
- edges (boundaries)
- districts (areas with a shared character)
- nodes (enterable focal points)
- landmarks (reference points you do not enter)

[Lynch, Not opened; Wikipedia summary, Secondary]. Darken and Sibert cite Lynch and ask that maps show the organizational elements; they name paths, landmarks and districts, not edges or nodes [Study].

| Element | In the bureau | Rule |
| --- | --- | --- |
| Path | Spine (elevator + shaft), ring corridor per floor, **pipes** | A grey pipe leads from the trunk to its dead zone. A live pipe carries visible colour toward the shaft. "Follow the pipe" works everywhere |
| Edge | Shaft rail, dead-zone threshold, gallery glass | The live/dead edge has one signature everywhere: bulkhead with pipe flange, 2.4 m soffit, audio low-pass, dust stops, cool 2% shift |
| District | Departments B1–B10 | Identity from form, value, material and sound. **Never from hue**, which is reserved for time |
| Node | Elevator lobby per floor, 반납 조회 hall | The lobby layout is the same on every floor, so players learn it like a bonfire |
| Landmark | Global: shaft glow (down), clock tower 16:47 (up). Local: PA booth, mirrors, giant door numerals | Global landmarks are not entered until the story needs it |

---

## 3. 위니 · Weenies

Disney's "weenie" is a striking structure that pulls guests toward it. One article says Walt Disney named it after his love of hot dogs [Game Developer 2019, Secondary]; whether other accounts of the origin disagree is (unverified). Scott Rogers' GDC 2009 talk, as recorded in Doctorow's notes [Practitioner via Secondary notes], makes these points:

- The castle is the first weenie, and more appear at the hub.
- Main Street is a linear, orienting approach full of small rewards.
- Narrow spaces signal danger; wide ones invite exploring.
- A "squint test" checks that the main path is the brightest part of the screen.
- After the fireworks, the park dims everywhere except the exit.

Super Mario Odyssey stages its weenies in sequence: each is clearly staged on reaching the previous one, and the main set pieces are also visible from the start of the level [Game Developer 2019, Secondary]. The warning case is Half-Life 2: testers often missed the Citadel, the goal meant to be visible from the start, so Valve added birds flying toward it to draw the eye [HL2 commentary, Kirchmer, Practitioner].

Application:

- **The B1 corridor is Main Street,** with the mirror as its weenie at the end of the axis.
- **In a frozen world, motion is a weenie.** Only a few things move: the departure-board digits, the elevator needle, colour flowing in a live pipe, the "방송 중" lamp. Place each one deliberately.
- **Inside a room, registered objects are the weenies.** Colour stays under about 5% of the frame (style bible), so a coloured object pulls the eye unaided. A colourful unregistered prop would lie about the rules.

---

## 4. 길찾기 연구 · Wayfinding research

**Darken & Sibert, CHI '96 [Study]**

- **Setup:** 10 participants searched five virtual seascapes. Conditions were none, radial grid, map, and both.
- **Results:** time, distance and sketch-map accuracy differed significantly by condition. Without aids, people re-covered ground.
- **Behaviour:** people followed edges and coastlines as paths and dead-reckoned.
- **Their principles:**
  - Distinct parts.
  - A simple organizing principle.
  - Frequent directional cues.
  - Maps that show your position, oriented forward-up.
- **Structure over freedom:** fully unrestricted movement made people uncomfortable and often disoriented. The authors add that this is not a call for rigid restriction.
- **For us:**
  - Players will hug walls, so put doors, notes and pipes along walls.
  - If there is a floor directory, it shows "현 위치" and is mounted forward-up.

**Ruddle, Payne & Jones, Presence 1998 [Study]**

- **Turns:** in virtual buildings (Experiment 1, 16 participants), direction estimates were reasonably accurate with one or two turns and significantly less accurate with three.
- **Compass:** in Experiment 2 there were no significant differences with and without a compass.
- **Landmarks:** the paper reports that landmarks at every junction improved route-finding, but even with them people still struggled after hours of practice [1997 study, via 1998].
- **For us:**
  - A maximum of two 90° turns between landmark views.
  - No HUD compass.
  - Structure, meaning the shaft and consistent nodes, carries the load.

**Steck & Mallot, Presence 2000 [Study; abstract only, Not opened]**

- Both local junction landmarks and global landmarks (hill, tower) were used.
- People differed in which kind they relied on.
- **For us:** provide both. Global: shaft glow, clock tower. Local: door numerals, the fallen cabinet, the vending machine.

**Vilar et al. 2012 [Study, abstract]; Vilar et al. 2013 [Not opened]**

- At neutral T-junctions, choices were random. People tended to follow the wider corridor. With light added they preferred the lit corridor, and lit corridors were chosen most when both cues were present (abstract only; no effect sizes seen).
- In the 2013 emergency study (64 participants, a virtual hotel with 12 two-choice intersections), a search abstract reports that 65.6% took the wider corridor over the exit sign at the first junction. Compliance with the signs rose along the route, so the effect is strongest at the first decision.
- **For us:** space can beat signs, most of all at the first decision. The next required door is the widest, brightest opening.

**Disagreement on maps.**

- Darken and Sibert show that maps help when they follow those principles.
- Control, a brutalist bureau game, was criticized for a confusing map (Wikipedia cites GameSpot and GamesRadar+), while its in-world signage was called helpful for navigation (cited to GameSpot and one other review) [Wikipedia: Control, Secondary].
- **Priority:** architecture first, consistent diegetic signs second, a map last.

**Quality.**

- These are small samples, mostly in abstract 1990s desktop virtual environments. Treat them as directional evidence, not exact numbers.
- The two-turn result transfers best, because it concerns basic orientation.

---

## 5. 빛과 색 · Guiding with light and colour

**Portal commentary [Practitioner]**

- **Light sources:** observation rooms double as logical light sources (Lovejoy).
- **Warm light on targets:** warm light from a ceiling source makes a box stand out in cool chamber light, and the observation-room light casts shadows that point at it (Jensvold, Ch. 14).
- **Shape contrast:** round points of interest sit against sharp backgrounds (Graham, Ch. 09).
- **Clutter:** clutter distracted testers, so art was simplified (Maggiore, Ch. 05).
- **Sound cue:** a ticking timer sound told players the puzzle expected them to act within that window (Brashill, Ch. 11).
- **Hallway edge:** a visual wall edge was added where a hallway seemed to narrow and testers panicked (Graham, Ch. 19).
- **Contrast as progress:** clean chambers against grimy backstage areas create a sense of progression (Bennett, Ch. 13).
- **Postmortem rule:** the companion-cube level rule was to always see the button [Swift & Wolpaw 2008].

**Half-Life 2 commentary [Practitioner]**

- **Hidden route, then light (Speyrer):** Valve hid the way forward in an early plaza, then guided players with lighting, layout and a crate cue they had learned, and set sightlines by playtest.
- **Motion and sound (Riller):** crows drew eyes to a solution. Smoke, a klaxon and a spinning light were added because testers who had solved the gate puzzle did not notice the gate had opened.
- **Vistas (Kirchmer):** dedicated vista spaces gave long sightlines.
- **3D skybox (Stelly):** a small hidden box of 1/16-scale geometry made the world feel much larger than the playable space.
- **Reference maps (Lundeen):** reference maps fixed wall and door dimensions, interior lighting, and jump and crouch heights.

**Research and practitioner guides**

- **Contrast and tension.** Seif El-Nasr et al. analysed over thirty films: a move from low to high brightness or warm/cool contrast raises tension, and a move back to low contrast releases it (the patterns describe change between shots). In an informal CHI 2005 demo, some experienced FPS players felt adaptive light gave away too much, while many non-FPS players enjoyed it [Game Studies 2007; qualitative analysis plus an informal demo, not a controlled study].
- **Warm vs. cool.** Knez & Niedenthal found players performed best and fastest, and felt most pleasant, under warm (reddish) rather than cool (bluish) light in a digital game world. A regression only tentatively linked that pleasantness to the better performance [2008, Study; PubMed abstract, https://doi.org/10.1089/cpb.2007.0006]. That the world was built in Half-Life 2 comes from secondary coverage, not the abstract (unverified).
- **Guidance patterns.** Milam & Seif El-Nasr compiled movement-guiding patterns from designer interviews [Not opened].
- **Light in passes.** Level Design Book recommends lighting in passes: global, wayfinding, encounters, mood. Big exits get more important-looking light [Practitioner].

**In a world without coloured light** (lights are achromatic, `CONTRACTS.md`), four tools remain:

1. **Value.**
   - The next opening is the brightest region (squint test).
   - Finished or locked doors drop to mid-grey.
   - In dead rooms the key light makes registered objects the highest local contrast.
2. **The 2% temperature shift** (style bible). Live areas are warm grey, dead areas cool grey. Given Knez & Niedenthal, keep a slightly warmer key where the player thinks (around registered objects) and push coolness to the edges.
3. **Saturation of registered objects.** This is a diegetic, honest version of Runner Vision.
4. **Motion and sound.** Flowing colour in live pipes; a fast-forward tick while a time-eating door stays open (Portal Ch. 11 maps directly onto G3).

**Risk:** over-guidance annoys skilled players (Seif El-Nasr). Keep optional content (notes, the vending joke) off the bright path. The H hint is the fallback.

---

## 6. 맵 구조 · Map structure

### 6.1 Models

- **Interconnected (Dark Souls, Metroid Prime).**
  - Miyazaki found the seamless world hard to build but enjoyed making connections and hidden routes. Entering a too-hard area early is deliberate feedback [Kollar 2011].
  - Metroid Prime's director, Mark Pacini, said the challenge was finding your way around (Wikipedia cites a 2007 Edge interview). The game won the 2003 Game Developers Choice Award for level design, but GamePro's review, among others, criticised its backtracking [Wikipedia, Secondary].
- **Linear chambers (Portal).**
  - One idea per room, readable from the entrance.
  - Stumbling around almost always ends at a dead end, so players cannot pass a chamber without grasping its concept. Valve says this gating made the learning curve more consistent [Portal commentary, Walker, Chamber 01].
- **Open island (The Witness).**
  - Regions can be played in any order; puzzles inside a region run in sequence.
  - Blow wanted the mountain seen early. The first bunker's exit faced away from it; the team tried moving and rotating the bunker, then replaced it with a simpler start that climbs out with the mountain in full view.
  - Cables between panels show where to go next, and no text or dialogue explains the puzzle rules (the game does have audio logs) [Wikipedia, citing Kerr 2016, Nutt 2011 and others, Secondary].
- **Believable facilities.**
  - **BioShock:** the plane-crash opening was added after a late playtest in which testers felt no connection to the protagonist [Wikipedia, citing a 2016 Glixel piece, Secondary].
  - **Prey's Talos I** is "one big mega-dungeon". Its overall look draws on neo-deco hotels of the 1960s and 70s, and the deeper the player goes, the more Eastern Bloc-style brutalism appears [Game Developer 2017, Secondary]. Ricardo Bare: "We know where everybody's sleeping quarters are, where they eat, where they work." [Cork 2016]
  - **Control's Oldest House** is a brutalist government monolith with sectors built around large central areas [Wikipedia, Secondary].

### 6.2 Recommendation: chambers on a spine

The grammar (`13`) needs closed, resettable, readable rooms. The story needs a building whose missing colour the player slowly understands (`00` §3).

- **Rooms are chambers.**
  - One grammar focus per room.
  - Goal visible from the threshold.
  - One entrance and one exit.
  - R resets the room (ADR 0010).
- **The building is a spine with rings.** The shaft and elevator form the hub. Chambers hang off each floor's ring like beads on a string, the "beaded necklace" typology [Level Design Book].
- **Restored pipes open shortcuts.** Each floor's restored trunk powers its service stair to the next floor, a Souls-style shortcut with a reason. Late in the game, catwalks inside the shaft link floors, the way Prey lets players go outside the station to find shortcuts between its parts [Wikipedia: Prey, Secondary].
- **Loading is the elevator** (`11`). As with Metroid Prime's elevators and BioShock's bathysphere, the ride should be a reveal, not dead time (my own comparison from the games; no source opened, unverified).

### 6.3 Facility section · 시설 단면

```
 G   총무과 출근 홀 ── 고창: 멈춘 도시, 시계탑 16:47 (전역 랜드마크·위)
 │   승강기 + 중앙 수직갱 (조직 원리)
 B1  신입교육부   교육 복도 + 교육실 (구슬 꿰기)
 B2  시설관리부   배관 갤러리, 밸브실            ┐
 B3  운송관리부   기계실, 화물 궤도               │ 깊을수록
 B4  자원분배부   온실(화분 예금), 숙성실          │ 흐르는 색 배관이
 B5  안전관리부   사고 기록실                     │ 늘어난다
 B6  시간연구부   기억정합실, 배양조               │
 B7  폐기물처리부 소각로                          │
 B8  인적자원부   원본 보관소                     ┘
 B9  중앙시간저장소 저장조: 방 전체가 색 (전역 랜드마크·아래)
 B10 중앙정산부  국장실: 유일하게 온전한 색의 사람 ▼ 원자로
```

- **Vertical compass.** Grey light comes from above and colour from below. Live pipes multiply with depth (style bible §4), so pipe count tells depth, and the story's point that the colour went down reads directly in the space.
- **Fixed node.** Every elevator lobby has the same layout:
  - time clock (checkpoint, `11`)
  - forward-up floor directory
  - mirror left of the doors ("용모 단정")
  - speakers
  - departure board (`소진까지`)
  - shaft window

  Never have two mirrors facing each other (`rendering.md`).
- **Varied floors.** Plan, section and fixtures by floor:
  - B1: a school wing.
  - B2: catwalk pipe galleries.
  - B3: a machine hall with rail.
  - B4: greenhouse terraces.
  - B6: a vat hall.
  - B8: archive stacks.

  Ceilings run from 4.5 m offices to 12 m halls.
- **Dead zones sit at the periphery.** Supply weakens with distance from the shaft, so toward the shaft means live and away means dead, where the work is. Each dead zone has a grey pipe to its trunk. After payment that pipe carries flowing colour back toward the shaft: the Witness cable idea, in reverse.
- **Mirrors** sit in every lobby plus a few set-pieces. They sample the protagonist's colour at each floor change (`02`).
- **방송실 (PA booth).**
  - A frosted glass booth over the ground-floor hall: visible in minute one, unreachable.
  - The player enters it in Act 3, when the broadcasts go off-script (`03`), and looks down on where the game began.
- **Director's office.** Unseen until the end. It is foreshadowed by the shaft-bottom glow and by one warm saturated light seen through a B9 floor grate.
- **16:47.** The surface clock tower, and I suggest the Director's desk clock as a bookend. Facility clocks show 09:00 to 18:00 (`01` §4).

**How the route reveals the story**

| Where | Seen | Implied |
| --- | --- | --- |
| G hall | Frozen city, 16:47, clones saying "처음 뵙겠습니다" | The world stopped; staff forget |
| Elevator | Colour glowing far below | Colour is down there |
| B1 corridor | Pristine grey classrooms 4–9 | Looks tidy. It is the result of payment (`13` §5 #1) |
| First payment | Colour drains, plants become seeds | Payment is not cleaning (#2) |
| B2–B4 | Thicker live pipes, savings plants | Time flows down and belongs to someone (G14) |
| B6 | Own face in the vat glass | Clone reveal |
| B9 | A room drowned in colour | Where the building's colour went |
| B10 | One person in full colour | Whom it paid for |

---

## 7. 쇼케이스 맵 · Showcase map (5 spaces, about 15 min, C14)

```
[A] 지상 출근 홀 24×16 m, 천장 9 m
 ┌──────────────────────────────────────────────┐
 │ [고창] [고창] [고창: 시계탑 16:47] [고창]       │
 │                          ┌방송실 유리 부스 5 m┐ │
 │            ● 출근 기록기 (축, 키 라이트)         │
 │ [창구: T-01]              [전광판] [승강기]═══▶ B1
 │            ▲ 현관 전실 4×4 m, 천장 2.6 m (시작)  │
 └──────────────────────────────────────────────┘
[C] B1 교육 복도 36×8 m, 천장 7 m, 4.5 m 높이 교관 통로(유리)
 ┌──────────────────────────────────────────────┐
 │ 승강기 ▶ ═ 형광등 줄·배관 트렁크가 소실점으로 ═ ▶ [거울] │
 │ (맞은편) 교육실 4–9: 문 유리 너머 납부된 회색 교실    │
 └─1A─┬─1B──2A─┬─2B──3A──┬──3B──[자판기 곁방]──────┘
    [D] 교육실1  [E] 교육실2  [F] 교육실3 + 납부기
    10×8×6.5 m  12×10×7 m   14×12×9 m
```

Each room has an entrance (A) and a separate exit (B) further down the corridor, so progress always runs toward the mirror. Each entrance is a 2.4 m refuge vestibule.

**[A] Arrival hall (ground floor).**

- **First frame (SL1):** from the low vestibule, the central window frames the clock tower at 16:47. The time clock stands on the axis under one key light, the way The Witness's redesigned opening climbs out with the mountain in full view. This also answers "where am I?" at once; Carson, a former Disney show designer, says the audience should be able to answer it within the first 15 seconds [Carson 2000, Practitioner].
- **Route:** stamp, then take the T-01 at the west counter, then the east elevator under the departure board. Two turns.
- **Colour:** only a registered plant at the counter (a silent "colour = registered" hint) and the T-01 beam.
- **Above:** the frosted PA booth at 5 m (SL3).

**[B] Elevator, 25–35 s.**

- A glass cage descends the shaft past lit floors toward a coloured glow far below (SL4), BioShock's bathysphere move.
- Depth comes from a scaled diorama and cards, like HL2's 3D skybox.
- The PA welcome plays here. Valve learned in Portal 1 playtests that players do not want to listen to GLaDOS while actively thinking through a puzzle [Reeves 2010, Secondary].

**[C] B1 corridor: Main Street and hub.**

- **Axis:** a 36 m axis ends at a full-height mirror (SL5), with light strips and the grey pipe trunk converging on it.
- **Next door:** classroom 1's entrance is the brightest opening. Doors 2 and 3 show a dim "교육 중" lamp until the previous room is done.
- **Opposite wall:** pristine grey classrooms 4–9 seen through door glass (SL10).
- **Detail at eye level:** posters, benches, and a nook with the 4-minute coffee machine.

**[D] Classroom 1 "값" (P26 in a taller volume).**

- **Light:** fluorescents off. The corridor light through the door is the key, the emergency light is the fill, and the gallery window is a black rectangle up high.
- **Threshold view (SL7):** cabinet, cake, clock and the blocked exit are all visible at once.
- **Clutter rule:** within 3 m of a registered object, no unregistered prop has higher value contrast (Portal Ch. 05).

**[E] Classroom 2 (G2, develop).** Familiar object types plus one new one. Swapping beams undoes a transfer for free. The pre-image (잔상) does the teaching.

**[F] Classroom 3 + payment (G3 twist, G6 conclusion).** The tallest room, saved for the climax.

- **Twist:** the exit door stays open only while it receives time, and something beside it ages while you pass (`13` §5 #4). A fast-forward tick plays while it is open.
- **Payment:** at the payment machine (납부기), colour drains up into a brass flange at 6 m and out along the corridor trunk. The fluorescents stutter on and the light goes flat: release that looks like a show home.
- **Look-up prompt:** the flange sits above the interaction band, so motion (rising colour) and sound (a draining hiss) prompt the look (SL8).

**Return to [C].**

- The trunk now flows toward the shaft, the only moving thing in the corridor, leading the eye back to the mirror (SL9).
- The last 6 m dim down. A key light in front of the mirror lights the painted footprints ("여기 서십시오"), so the reflected player is the brightest figure against a dark ground.
- The reversal happens here (§11). Cut to title.

**Sightlines (each also a trailer shot)**

| ID | View | Purpose |
| --- | --- | --- |
| SL1 | Vestibule → clock tower | Premise |
| SL2 | Hall → time clock | First act |
| SL3 | Hall → PA booth | Watched |
| SL4 | Elevator → shaft glow | Zen View |
| SL5 | B1 → mirror at 36 m | Weenie, bookend |
| SL6 | Corridor → room 1 door | Next goal |
| SL7 | Threshold → all objects | Readable chamber |
| SL8 | Ed3 → flange at 6 m | Prompted look-up |
| SL9 | Exit → flowing trunk | Consequence |
| SL10 | Corridor → rooms 4–9 | Foreshadow |

**iGPU budget (from `rendering.md`)**

- One LightmapGI and one ReflectionProbe (`UPDATE_ONCE`) per room. At most 8 lightmaps visible.
- At most 2 shadowed real-time lights visible on Low.
- One active mirror, with updates disabled when it is off-screen. Possibly a reduced-resolution mirror until within about 12 m (measure this).
- Room thresholds act as occluders (`BoxOccluder3D`).
- Coarser texel density on tall ceilings.
- The city outside is a diorama behind glass.

---

## 8. 페이싱 · Pacing

**L4D (Booth 2009, Practitioner; a co-op shooter).** The director cycles through four phases:

- Build up.
- Sustain the peak for 3–5 s.
- Fade.
- Relax for 30–45 s.

The reasoning: constant action fatigues and long inactivity bores.

**Davies (2009, Practitioner).** Splits pace into movement impetus, threat, tension and tempo. In his Call of Duty 4 case study, pace held because threat, tension or movement impetus was high at every point. Long corridors speed movement; open spaces with several routes slow it.

**Portal (Swift & Wolpaw 2008, Practitioner).** A high-intensity boss attempt alienated players who liked the slower, cerebral pace.

**HL2 (Casali, Practitioner).** The jump into Ravenholm was too abrupt, so Valve slowed the pacing and focused on art and lighting.

With no combat, the curve here is made of light contrast, sound and the PA's tone (tension), plus lit doors and moving weenies (impetus).

| Time | Beat | Phase |
| --- | --- | --- |
| 0:00–2:00 | Hall, stamp, T-01 | Relax / wonder |
| 2:00–2:40 | Elevator | Build |
| 2:40–3:40 | Corridor, first mirror | Build |
| 3:40–6:30 | Classroom 1 (one hard light, cake pre-image) | Peak |
| 6:30–7:15 | Corridor, PA praise, vending nook | Relax |
| 7:15–9:30 | Classroom 2 (reversal lowers stakes) | Smaller peak |
| 9:30–10:00 | Corridor | Relax |
| 10:00–12:30 | Classroom 3 (ticking door) | Highest peak |
| 12:30–13:30 | Payment, light flattens | Fade, uncanny release |
| 13:30–15:00 | Walk to mirror, reversal | Quiet, then sting |

---

## 9. 블록아웃 · Documents and blockout

- **Portal 2 process** [Reeves 2010]:
  1. Goal: one aspect of one mechanic.
  2. Isometric whiteboard sketch, team review.
  3. Build in the editor.
  4. Playtest. Keep clever unintended solutions, remove buggy-feeling ones.
  5. Art pass, then re-test.
  6. GLaDOS dialogue at the tail end of production.

  Portal brought in a first-time tester every week, or whenever significant new content existed [Swift 2008].
- **Level Design Book** [Practitioner/Secondary]:
  - A scale figure in every room and a coarse grid.
  - Hallways at least twice the player's width.
  - Test at real speed with gravity, not by flying.
  - Layout comes before 3D: parti thumbnails, bubble diagram, floor plan, gameplay markup.
  - "99% of the time, your blockout will not survive a playtest."
  - Metrics (Unity scale): player box 1.0 × 1.8–2.0 m, eye height 1.5–1.7 m, minimum hallway 2 m, door 1.25 × 2.5 m, stairs 30–35°. Jump height and distance are verified in-engine.
  - It cites Shaver & Yang, GDC 2018, "Invisible Intuition" [Not opened].
- **Modular kits.** Burgess's GDC 2013 Skyrim kit talk could not be opened. The repo measured that identical mesh and material pairs instance automatically in Godot 4.8, so a shared brutalist kit is also the performance plan: 1 m wall panels, frames, soffits, pipe runs, gallery glass.
- **Jump (C20)** — starting values, unsourced; tune in-engine:
  - automatic step-up 0.3 m
  - jump clears 0.75 m
  - 1.3 m or more is a hard barrier
  - gaps up to 1.5 m

  No puzzle depends on a jump. Every rail sits above barrier height.

**Showcase blockout order:**

1. Parti and bubble diagram for the five spaces.
2. 1 m grid with 0.25 m snapping, and a capsule figure in every room.
3. CSG or kit boxes at final heights, with a painted stripe marking the 0.4–2.6 m band.
4. Full-saturation proxy boxes for registered objects.
5. Neutral key and fill per room, then the squint test from every threshold.
6. Real-speed playtests. Log where testers look in each room's first 5 s.
7. Iterate. Only then the art pass, then the PA lines.

---

## 10. 의견 차이 · Disagreements and evidence quality

- **Landmarks vs. structure.** Ruddle: landmarks help but are not enough. Steck & Mallot: individuals differ. Darken & Sibert: organizing structure and maps help strongly. Use landmarks plus a legible structure.
- **Signs vs. space.** Vilar found the environment beat signs at the first decision point, with sign compliance rising along the route. Control's map drew criticism, its signs praise. Architecture guides; signs confirm.
- **Warm vs. cool.** Warm light helped performance (Knez & Niedenthal), while horror and our dead zones lean cool. Keep the shifts at 2% and keep the solving area slightly warm.
- **Guidance vs. agency.** Seif El-Nasr's skilled players felt over-guided, while Valve's commentary shows players miss the obvious. Guide the critical path firmly and leave optional content dim.
- **Real vs. game scale.** C19 wants tall rooms, and Level Design Book warns real scale feels too big. Go tall in section, compact in plan.
- **Quality.** The studies are small and abstract. Valve's evidence is playtest-backed but uncontrolled. Facts about Prey, BioShock, The Witness, Metroid Prime and Control are secondary. The 30 to 45 s relax figure comes from a co-op shooter's AI director, so for a puzzle game it is a starting value, not a finding.

---

## 11. 결정 · Decisions for the owner

1. **What the mirror shows at the reversal:**
   - (a) fingertip colour (conflicts with `03`, where first colour comes in Act 2);
   - (b) the reflection lags;
   - (c) the reflection holds the pocket watch;
   - (d) the mirror shows the corridor still in colour, before payment.
2. **One mirror at the corridor end** (recommended: cheaper, stronger bookend), or also keep the mirror inside classroom 1 as `30` specifies.
3. **Classroom height vs. the `30` spec of 3.2 m.** Either 6.5–9 m rooms with 2.4 m vestibules (recommended), or only the hall and corridor tall.
4. **Institutional teal** (`20` wall bands): grey in the world (recommended), or one allowed hue, which bends the style bible.
5. **16:47 clocks:** only the surface tower and the Director's desk, or every dead-zone clock as well.
6. **Opening floor:** ground floor with windows onto the frozen city (recommended for the hook and the trailer), or already underground.
7. **PA booth:** visible over the hall and reached in Act 3, or the voice stays placeless.
8. **Shaft glimpse:** how much colour to show at the shaft bottom during the elevator ride.

---

## Checklist for 시간 관리국

1. From each room's threshold, every object the solution needs is visible within 90° of view.
2. All puzzle-critical objects sit 0.4–2.6 m high. Anything above 3 m has a motion-plus-sound prompt.
3. No route between two landmark sightings needs more than two 90° turns (check on the plan).
4. On a heavily blurred screenshot, the next required opening is the brightest region in each corridor view.
5. No unregistered object exceeds the black-and-white saturation threshold (zero exceptions in the shader debug view).
6. Coloured pixels stay under about 5% of frame at every showcase camera position, except during payment and at the reservoir.
7. Every dead-zone threshold has the same signature: 2.4 m soffit, low-pass audio, frozen dust, cool 2% shift.
8. Elevator lobbies are identical on every floor: clock, directory, mirror, speakers, board, shaft window.
9. No two floors share the same plan type, section and fixture pattern.
10. The shaft is visible from every lobby: grey light above, colour below.
11. Each classroom has a one-page sheet naming exactly one grammar item and its beat (introduce, develop, twist or conclude).
12. A 30–60 s low-demand walk follows every puzzle peak (a starting value extrapolated from L4D's 30–45 s relax phase; tune it by playtest).
13. The PA is silent while F is held or a transfer runs.
14. A continuous audio cue plays while a time-eating door is open.
15. Paying flattens the room's fill light within 2 s, and the corridor trunk shows flowing colour toward the shaft.
16. With jump enabled, no tester leaves the playable volume. Test every rail and ledge.
17. No HUD compass or minimap. The floor directory shows "현 위치", mounted forward-up.
18. Optional content is never brighter than the critical path.
19. At most one mirror renders at a time, and it is disabled off-screen (verified in the profiler).
20. Each room has one LightmapGI and one ReflectionProbe, with at most 2 shadowed real-time lights visible on Low.
21. Five first-time testers finish the showcase blockout. Log first-5-second gaze per space and every stall longer than 60 s.
22. At least 4 of 5 testers notice the clock tower (SL1) and the mirror (SL5) unprompted. If not, add motion.
23. At least 3 of 5 testers can explain afterwards why classrooms 4–9 were grey.
24. The showcase runs 13–17 min for first-time players (C14).
25. No wall validated in blockout changes in the art pass without a re-test.

---

## Sources

Opened:

1. Totten, C. W. (2011). "Designing Better Levels Through Human Survival Instincts." Game Developer. https://www.gamedeveloper.com/design/designing-better-levels-through-human-survival-instincts
2. Totten, C. W. (2010). "Towards a Digital Architecture." Game Developer blog. https://gamedeveloper.com/design/towards-a-digital-architecture
3. Reeve, J. (2018). "Prospect and Refuge." Game Developer blog (secondary). https://www.gamedeveloper.com/design/prospect-and-refuge
4. Darken, R. P., & Sibert, J. L. (1996). "Wayfinding Strategies and Behaviors in Large Virtual Worlds." CHI '96, 142–149, DOI 10.1145/238386.238459. https://www.chi1996.chistatic.hosting.acm.org/proceedings/papers/Darken/Rpd_txt.html
5. Ruddle, R. A., Payne, S. J., & Jones, D. M. (1998). "Navigating Large-Scale 'Desk-Top' Virtual Buildings." Presence 7(2), 179–192, DOI 10.1162/105474698565668. https://eprints.whiterose.ac.uk/id/eprint/76428/ (full text: https://eprints.whiterose.ac.uk/id/eprint/76428/1/presence-v7-2-1998.pdf)
6. Vilar, E., Teixeira, L., Rebelo, F., Noriega, P., & Teles, J. (2012). "Using environmental affordances to direct people natural movement indoors." Work 41, 1149–1156 (abstract page). https://ciencia.iscte-iul.pt/publications/using-environmental-affordances-to-direct-people-natural-movement-indoors/16073
7. Seif El-Nasr, M., Niedenthal, S., Knez, I., Almeida, P., & Zupko, J. (2007). "Dynamic Lighting for Tension in Games." Game Studies 7(1). https://gamestudies.org/0701/articles/elnasr_niedenthal_knez_almeida_zupko
8. Knez, I., & Niedenthal, S. (2008). "Lighting in digital game worlds: effects on affect and play performance." CyberPsychology & Behavior 11(2), 129–137 (abstract via PubMed, PMID 18422403). https://doi.org/10.1089/cpb.2007.0006
9. Meyers-Levy, J., & Zhu, R. (2007). "The Influence of Ceiling Height." Journal of Consumer Research 34(2), 174–186 (abstract). https://doi.org/10.1086/519146
10. Valve. Portal developer commentary (fan-hosted transcript). https://theportalwiki.com/wiki/Portal_developer_commentary
11. Valve. Half-Life 2 developer commentary (fan-hosted transcript). https://combineoverwiki.net/wiki/Developer_commentary/Half-Life_2
12. Swift, K., & Wolpaw, E. (2008). "Integrating Narrative and Design: A Portal Post-Mortem." GDC slides. https://cdn.fastly.steamstatic.com/apps/valve/2008/GDC2008_PortalPostMortem.pdf
13. Swift, K. (2008). "Thinking With Portals: Creating Valve's New IP." Game Developer (the page byline names Kim Swift only; first printed in Game Developer magazine, January 2008; republished online 2008-11-04). https://www.gamedeveloper.com/design/thinking-with-portals-creating-valve-s-new-ip
14. Reeves, B. (2010). "Thinking With Portals: Making A Portal 2 Test Chamber." Game Informer (secondary). https://gameinformer.com/b/features/archive/2010/03/17/thinking-with-portals-making-a-test-chamber.aspx
15. Nutt, C. (2012). "The secret to Mario level design" (Hayashida). Game Developer. https://www.gamedeveloper.com/design/the-secret-to-i-mario-i-level-design
16. Booth, M. (2009). "The AI Systems of Left 4 Dead." Valve slides. https://steamcdn-a.akamaihd.net/apps/valve/2009/ai_systems_of_l4d_mike_booth.pdf
17. Davies, M. (2009). "Examining Game Pace: How Single-Player Levels Tick." Game Developer. https://www.gamedeveloper.com/design/examining-game-pace-how-single-player-levels-tick
18. Carson, D. (2000). "Environmental Storytelling: Creating Immersive 3D Worlds Using Lessons Learned from the Theme Park Industry." Gamasutra. https://www.gamedeveloper.com/design/environmental-storytelling-creating-immersive-3d-worlds-using-lessons-learned-from-the-theme-park-industry
19. Doctorow, C. (2009). Notes on S. Rogers, "Everything I learned about level design I learned from Disneyland," GDC 2009 (secondary notes). https://craphound.com/disneylandleveldesign.txt
20. Game Developer staff (2019). "What Mario Learned from Mickey Mouse, Part 3: Decision Making and Weenies" (secondary). https://www.gamedeveloper.com/design/what-mario-learned-from-mickey-mouse---part-3-decision-making-and-weenies
21. Kollar, P. (2011). "Afterwords: Dark Souls." Game Informer. https://gameinformer.com/b/features/archive/2011/11/12/afterwords-dark-souls
22. Game Developer staff (2017). "Designing Prey's sci-fi space station to be like a mega-dungeon" (secondary). https://gamedeveloper.com/design/designing-i-prey-i-s-sci-fi-space-station-to-be-like-a-mega-dungeon-
23. Cork, J. (2016). "Building Prey's Interconnected World." Game Informer. https://gameinformer.com/b/features/archive/2016/12/09/building-preys-interconnected-world
24. Level Design Book: "Blockout," "Metrics," "Lighting," "Layout" (practitioner/secondary). https://book.leveldesignbook.com/process/blockout · /process/blockout/metrics · /process/lighting · /process/layout
25. Wikipedia (secondary): "The Image of the City"; "Metroid Prime"; "The Witness (2016 video game)"; "BioShock"; "Prey (2017 video game)"; "Control (video game)"; "Mirror's Edge"; "Koichi Hayashida." https://en.wikipedia.org/wiki/The_Image_of_the_City (and the same pattern for each title)
26. Repo: `docs/story/00`–`04`, `docs/design/10`–`13`, `20`, `30`, `docs/art/style-bible.md`, `docs/DECISIONS.md`, `docs/tech/research/rendering.md`.

Not opened (cited only as described):

- Totten, *An Architectural Approach to Level Design* (CRC 2014; Routledge 2nd ed. 2019): publisher page 404, O'Reilly 403.
- Lynch, *The Image of the City* (MIT Press 1960): the book itself.
- Ruddle et al. (1997), J. Exp. Psych.: Applied 3(2): reported via the 1998 paper.
- Steck & Mallot (2000), Presence 9: abstract-level only.
- Vilar et al. (2013), DOI 10.1007/978-3-642-39238-2_23: figures from a search abstract.
- Milam & Seif El-Nasr (2010), Sandbox '10.
- Burgess (2013), GDC Skyrim modular talk.
- Shaver & Yang (2018), GDC "Invisible Intuition."
- Valve Developer Community, Portal test-chamber design page: 403.
- Kerr (2016); Van Buren (2015); Antonio (2014) on The Witness: via Wikipedia only.
- Disney weenie origin pages: search snippets only.

---

## Verification notes

Fact check run 2026-12-21 to 2026-12-22. About 27 cited sources (33 pages) were opened again, covering every number and quote. Every cited source exists; none was invented. Nothing was deleted outright. The claims below were wrong against their source and were corrected in place:

- **Totten 2011:** shadow, not "light alone", divides a space; shade is the middle ground between light and shadow.
- **Totten 2010:** no general rule about "tunnels with no geographic progress"; it criticises Final Fantasy XIII.
- **The Witness:** the opening bunker was replaced, not reoriented (§6.1, §7).
- **BioShock:** the late addition was the plane-crash opening, cited to Glixel 2016, not Eurogamer 2014.
- **Prey:** neo-deco is the station's overall look, not its "upper decks". The exterior-shortcut claim now cites Wikipedia.
- **Portal commentary:** Walker's node is about gating. The warm light comes from a ceiling source. The look-up quote is Barnett's; the pistons are Van Buren's.
- **Half-Life 2 commentary:** the gate cues were added because testers missed that the gate had opened. The skybox entry is about scale, not cost.
- **Reeves 2010:** the "no dialogue while solving" finding came from Portal 1 playtests.
- **Davies 2009, Carson 2000:** two "rules" were the report's reading, not the authors' words.
- **Control, Metroid Prime, Darken & Sibert, Swift 2008:** attribution details fixed.

**Marked (unverified):** disagreement over the origin of "weenie"; that the Knez & Niedenthal world was built in Half-Life 2; the Metroid Prime elevator comparison.

**Confirmed as written:** Darken & Sibert; Ruddle et al. (two turns, compass, and the 1997 landmark result, read in the full paper); Vilar 2012 and the 64-participant, 65.6% figure for 2013; Meyers-Levy & Zhu; Seif El-Nasr et al.; Knez & Niedenthal's abstract; Booth's 3–5 s and 30–45 s; Hayashida; the Portal post-mortem bullets; Doctorow's notes; Kollar; the Cork quote; all Level Design Book metrics and the "99%" sentence.

**Evidence labels:** L4D pacing, Valve commentary, the Portal post-mortem, Hayashida, Davies and Level Design Book are practitioner sources and are now labelled so. Checklist item 12 is flagged as an extrapolation from a co-op shooter. All 25 checklist items stay.
