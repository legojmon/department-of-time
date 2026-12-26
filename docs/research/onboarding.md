# Onboarding · 글 없이 가르치기와 첫 5분 (Onboarding, wordless teaching, and the first five minutes)

Research report for **시간 관리국 / Department of Time**. Scope: prologue ("어제") plus `edu_01` "값", read against the repo docs (`00-world`, `01-bureau`, `02-characters`, `03-plot`, `10`–`13`, `20`, `30-stage-edu-01`, style bible, `DECISIONS.md`) and the `Events` signal list in `docs/tech/CONTRACTS.md`. Evidence labels: **[study]** controlled or large-sample study, **[qual]** qualitative research, **[practice]** developer talk, commentary, or postmortem, **[secondary]** journalism or blog about someone else's work. Sources I could not open are marked as such in the Sources list.

---

## 0. 요약 (Summary)

1. **We are a "Foldit-class" game, so a tutorial is worth building, and it works best when it arrives in context.** In the largest A/B study of tutorials (45,000+ players), tutorials only paid off in the most unusual and complex game, and paid off most when the instructions appeared in context (+75% levels completed in context, +25% when shown up front) [study, Andersen et al. 2012]. "One thing gets better and another gets worse by exactly the same amount" is not a convention any player brings with them.
2. **Teach through the room and use words only for the goal.** Valve, Nintendo, Blow and Playdead all teach mechanics through a space that has been stripped down until only one reading is possible [practice]. Our colour rule (only registered objects have colour) is a gift here: it can act as a perfect affordance channel, as long as we never break it.
3. **The PA speaks at the start and the end of a room, and never while the player is thinking.** Valve's finding from Portal [practice, Reeves 2010] fits the multimedia-learning research, which favours brief narration over on-screen text [study, Mayer & Moreno 2002], once we limit narration to the moments when the player is not solving.
4. **Get the core rule across by about 4:30 of play.** At its documented 5 minutes the prologue pushes the core mechanic past minute 8. I recommend a 2:15 prologue that teaches the controls (look, E, right-click, left-click, hold F) through a single self-transfer in a mirror, followed by a 65-second bridge, with `edu_01` cleared around 4:30–4:50 (beat sheet in §2.2).
5. **The first frame of `edu_01` has to show the goal, the obstacle, and the price.** That means the exit sign, the green cabinet and the cake on one sightline from the doorway. The Age of Empires II tutorial broke for the very first tester because the trees were off-screen [case study, Medlock et al. 2002].
6. **Edu rooms have no failure states, no timers, and no score.** Valve's Portal postmortem lists low stress as a condition for learning [practice, Swift & Wolpaw 2008]. Fortnite had to rebuild a timed tutorial for exactly this reason [practice, Hodent].
7. **Check comprehension by what players do, not by what they say.** Hook the existing `Events` signals and log time to first correct selection, previews before committing, partial transfers, glances back at the cake, aiming at the mirror, and checking the drawer. Pair that with a teach-back question and run RITE-style iterations [case study, Medlock et al.; practice, Valve 2006/2009].

---

## 1. 근거 (What the evidence says)

### 1.1 Do we need a tutorial at all?

**Andersen et al., CHI 2012** [study] ran eight tutorial variants across three games (Refraction, Hello Worlds, Foldit) with more than 45,000 players. In Foldit, the most complex and unconventional of the three, context-sensitive tutorials led players to complete 75% more levels and play 29% longer than with no tutorial. Context-insensitive tutorials (instructions shown up front) managed +25% levels and +12% time. In the two simpler games, tutorials had no significant effect. Blocking tutorials, which restrict freedom until the player performs the taught action, did not change median progress (in Foldit the difference in levels was statistically significant but the median stayed at 7; the other two games showed no effect). On-demand help was tested most directly by comparing a help button with no other tutorial against no tutorial and no button: it helped Foldit (+12% play time) but **hurt** Refraction (−12% levels, −15% time) and lowered the return rate in Hello Worlds by about 3%. Only 31% of the Refraction players who had the button ever used it. The authors offer two guesses (knowing help exists lowers effort, or only already-frustrated players click it) and say plainly that these are speculation. Their conclusion: "players seem to learn more from exploring than from reading text." Caveats: they measured engagement (levels, play time, return rate), not learning; the tutorials were pictures and text only; none of the three was a purchased commercial game (Refraction and Hello Worlds were casual Flash games, Foldit a free download that the authors do not call casual); and the authors say each game's self-selected audience may explain part of the difference.

**Cheung, Zimmermann & Nagappan, CHI PLAY 2014** [qual] coded 212 Amazon reviews, 35 minute-by-minute "first hour" reviews, and 6 industry interviews. Their main points:
- *Pitfalls* are information failures that look like design failures. One player hated a game because of cutscenes he did not know he could skip.
- *Deal-breakers* (such as unskippable cutscenes) end play outright.
- The reviews show demand both for clear direction and for freedom to discover. The authors' recommendation is **direction while skills are being learned, with room for discovery after the first hour**. This is their assertion from the coded reviews, not a measured preference.
- "Intrigue and engagement trump enjoyment": a first element should promise depth, and an early taste of power should show what the rest of the game will be good at, not just feel nice for a moment.

**Later CHI PLAY studies.** Frommel et al. (2017, n=39, VR) [study] found that a context-sensitive tutorial produced more positive emotion, less negative emotion, and higher motivation than an instruction screen, with no difference in performance or immersion (abstract only). Kao, Magana & Mousas (2021, 4 VR games, 433 Mechanical Turk participants) [study] found that tooltips **anchored spatially on the player's virtual controllers** improved controls learnability and performance over text-only instructions in a puzzle game (and in a third-person shooter). In a wave shooter and a rhythm game the differences were negligible, so the effect depended on game type.

**For us.** T-01 is unconventional, so we sit with Foldit, not Refraction. Teaching matters, and it should appear in context. The Kao result is about VR controllers, so applying it to a first-person viewmodel on a flat screen is an extrapolation. With that caveat, it supports printing the direction glyphs on the tool itself: a blue `◀` on the left emitter and an orange `▶` on the right, matching `12-tool` §1. Floating UI then becomes a backup.

### 1.2 Teaching through the level: Valve, Nintendo, Blow, Playdead

**Portal developer commentary** [practice, fan transcription of in-game audio]:
- The first portal is placed so that players always see themselves through it, because testers grasped the concept faster after glimpsing themselves (Kim Swift, ch. 00).
- Early chambers were gated so that players could not stumble through without learning (Robin Walker, ch. 01).
- Players ran down the stairs without noticing what was creating the portals, so a forced pause, particles and a sound were added (ch. 02).
- Players assumed orange portals were exit-only, so a room forces them to enter one (ch. 03).
- Clutter was removed because it distracted from training (ch. 05).
- A chamber that introduced too many concepts at once frustrated testers, so two extra training chambers were inserted before it (ch. 08).
- Kim Swift (ch. 15): "Overwhelmed players tend not to digest new information."
- Players rarely look up without prompting (Jeep Barnett, Escape part 2).

Robin Walker describes the whole game as one long, layered training exercise.

**Valve on Portal 2's test chambers** [practice via secondary, Reeves 2010]: a new mechanic first gets a checklist pass that breaks it into the parts a player must understand (the article's example is the tractor beam, in a very clean room built for safe experimentation). Designers then list the interesting uses and build twists on rules the player has already learned. Players often miss obvious cues, so Valve draws more attention to them.

**Half-Life 2 commentary (20th-anniversary update)** [practice, fan transcription]:
- Designers used gates disguised as natural environment (cn_113).
- One tutorial accidentally taught players to stack objects, which caused problems later; the commentary calls this misteaching (cn_117).
- Players worry about "a step they can't take back" (Kerry Davis, cn_120).
- The can-pickup moment is a throwing tutorial and a story beat at once. Most players complied or refused, some avoided the confrontation, and the scene was kept small, in both its space and the actions available, so that the game could respond sensibly to most choices (cn_124).
- Early sequences make promises to the player that later moments pay off (cn_125).
- Moments that serve several goals at once worked best because they did not feel like lessons (cn_119).

**Super Mario Bros. 1-1** [practice via secondary]: Miyamoto describes 1-1 as built to let players understand gradually and then make the game their own (Kerr 2015, summarising Eurogamer's 2015 video, which I could not open). In Nintendo's own *Iwata Asks* interview on New Super Mario Bros. Wii, Tezuka says the Goomba was made last, as an enemy that can be squashed in one blow, because testers found the two-step Koopa Troopa tricky as a first encounter [practice, source 32].

**Kishōtenketsu** [practice, Nutt 2012]: Koichi Hayashida (Super Mario 3D Land) describes Nintendo stages as "very similar to a narrative structure that you find in four-panel comics". One element is introduced, developed, twisted, and then concluded with a show of mastery, all inside one level. He says Miyamoto always talked about thinking ahead to the surprising third step, and admits he himself only recognised the pattern recently.

**The Witness** [practice via secondary]: Blow wanted "extreme clarity, at least around the first layer of puzzles". The player cannot jump, pick things up or carry an inventory (Peckham 2016). In the same interview he says he decided against red herrings and kept puzzles minimal, but there he is describing *Braid*, not The Witness. He also says nothing in the environment is random and things stand out only when the designers intend them to (Alexander 2014).

**Inside / Limbo**:
- A blog analysis [secondary, Simas 2016] counts about 8 minutes in which Inside teaches moving, jumping, climbing, hiding and dragging with no text. For example, the fridge to be dragged stands out by its placement and contrasting colour, and a bird resting on it flies off, which catches the eye.
- Jeppe Carlsen (Limbo) [practice via secondary, Sheffield 2010] calls Limbo "learning-by-dying". Deaths cost nothing, and wrong approaches should look clearly wrong so players do not become attached to them.

**For us.**
- **One room, one rule.** `edu_01` teaches only "값" (cost), matching `30-stage` §0. Never add a second concept to it.
- **Gate with the space, not with UI.** The cabinet physically blocks the exit. That is an Andersen-safe gate (no locked freedom) and the same kind of gate Portal ch. 01 uses.
- **Expect misteaching.** Every lesson we teach will be over-applied somewhere (§2.5).
- **Plan for comply, refuse and avoid** whenever the PA tells the player to do something (HL2 cn_124; Stanley Parable in §1.4).

### 1.3 Where the eye goes

- Hodent [practice, her Fortnite UX slides in Japanese translation]: perception is subjective, attention is narrow (inattentional blindness), and memory fades (the forgetting curve). Learning works best with **context and meaning**, and players should **not be penalised while learning**.
- Portal: players rarely look up. Seeing themselves made the concept click.
- RITE / Age of Empires II [case study]: a tutorial asked players to chop wood with no trees on screen. The first tester was lost for a long time. After trees were placed in view, the problem never came back in the next 15 sessions.
- Carson 2000 [practice]: answer *Where am I?* within the first 15 seconds, using environmental clues rather than exposition.

**For us.**
- The colour rule is our attention budget. Under 5% of the screen is coloured (style bible §1), so the eye goes to colour first.
- That rule is broken if anything that is *not* interactable carries saturated colour or a brass port, or if the thing that *is* interactable (the cake, at about 2 hours of a 12-day life, "거의 무색에 가까운 파스텔") is too pale to read.
- Light is the second channel: one key light with a beam through dust (style bible §5).
- Composition is the third: the goal, the obstacle and the price share one sightline (§2.4).

### 1.4 The voice: PA as teacher

- **GLaDOS.** Valve added an antagonist after 14 working levels because playtesters kept asking "when does the game start?". The voice gave introduction and reward [practice via secondary, Kerr 2017, quoting Robin Walker].
- **When GLaDOS speaks.** Valve almost always has GLaDOS talk at the start and end of a puzzle, because players "don't want to listen to her while they're actively thinking through a puzzle" [Reeves 2010].
- **Dialogue as a hint of last resort.** The Portal postmortem slides say to hint with the environment first and fall back on good dialogue when that fails. The Weighted Companion Cube box marathon only worked after dialogue was added [practice, Swift & Wolpaw 2008].
- **Bastion.** Kasavin: "Our narrator is a storyteller but a terse man." Lines are short, no line is repeated, the narrator never describes what the player can already see, and he never tutorialises directly; he reinforces training that happens elsewhere [practice, Kasavin 2010].
- **The Stanley Parable.** At GDC 2014 Wreden and Pugh described three reactions to the narrator's first instruction (the left door): some players go through automatically, some sprint for the other door to rebel, and some stand still for a while before acting [secondary, Cork 2014].
- **Mayer & Moreno 2002** [study, lab, students learning short scientific explanations]:
  - Words as narration beat on-screen text (modality: 4 of 4 tests, median effect size 1.17).
  - Adding on-screen text that repeats the narration hurt transfer (redundancy: 2 of 2, 1.24).
  - Narration works best at the same time as the matching visual (contiguity: 8 of 8, 1.30).
  - Cutting extra words and sounds helps (coherence: 3 of 3, 0.90).

**Disagreement and how to resolve it.** Mayer supports narration that plays alongside the visual it explains. Valve says never narrate during problem-solving. The two contexts differ: Mayer's learners watched a passive explanation, while Valve's players were solving. The resolution that fits both:
- Narrate goals, results and meaning at the start and end of a room.
- During the act itself, let **sound effects** do the "narration". The reversed sound of the cabinet and the fast-forwarded sound of the cake carry the cause-and-effect pairing, which satisfies contiguity without words.

**For us.** Our PA has an in-world reason to tutorialise: it is a 40-year-old training broadcast (`01-bureau` §4, `02-characters`). It should still follow Bastion's rules: never name a button and never describe what is on screen. The comedy should come from the gap between script and reality, which is the PA's design brief. A recording cannot react, but the room's relay (중계기, `11-allowances`) can **cue pre-recorded segments**. That stays diegetic while giving us Stanley-style responses to players who refuse.

### 1.5 Environmental storytelling

**Smith & Worch, GDC 2010** [practice; slides and speaker notes opened]:
- Definition: "staging player-space with environmental properties that can be interpreted as a meaningful whole."
- Four functions: the player connects separate elements; perception plus problem-solving builds investment; the space invites interpretation; and it can **telegraph** danger or direction.
- Design advice: make the chain of events readable, and have every vignette echo the premise.
- Avoid scenes that make the player want to do something the game does not allow (their example: dead NPCs squashed by doors, which invites the player to try the same).
- Build *systemic* storytelling so players see their own marks persist. They quote Raphael Colantonio: players value coming back to see their own mess.

**Carson 2000** [practice]: "the story element is infused into the physical space"; cause-and-effect vignettes; *following Saknussemm* (a trail of clues); never break the world's rules, or immersion breaks.

**For us.**
- The paid-up grey rooms (`13-grammar` §5.1–5.2) are textbook systemic environmental storytelling. The ruined cake left behind in `edu_01` is the first instance, so leave it ruined and visible from the corridor window of `edu_02`.
- Vignettes that teach a rule must be unambiguous (telegraphing). Backstory vignettes (the empty photo frame, the calendar stuck on 24일) can stay open to interpretation.
- Smith & Worch's warning about showing actions the player cannot perform applies directly to the prologue's self-targeting (§2.5).

### 1.6 Safe sandboxes and failure

- Gee [theory, 2005]: "Good video games lower the consequences of failure." Problems are ordered so that early ones build hypotheses that work later; information arrives just in time or on demand; play stays *pleasantly frustrating*; and **performance comes before competence**.
- Gee 2004's *fish tanks* and *sandboxes* match this, but I saw them only in secondary listings (unverified).
- Swift & Wolpaw: the incinerator room doubled as boss training because "Players Learn Better When Not Stressed."
- Hodent: Fortnite's building tutorial was first a timed defend-the-tractor task that set players up to fail. It was rebuilt as a get-out-of-the-hole task with ample time.
- HL2 cn_120: fear of irreversible steps.

**For us.** Our world already supplies the sandbox: frozen dead zones, no timers, R/Q reversibility (`11-allowances`, `13-grammar` §6). What is missing is **telling the player early that transfers are reversible**, because HL2 shows that players hesitate when they fear an action is permanent. `edu_01` should *let* the player discover reversal (Q works there) even though `edu_02` *teaches* it.

### 1.7 Where sources disagree, and how strong the evidence is

| Question | Position A | Position B | Our call |
|---|---|---|---|
| Exploration or direction? | Andersen: exploration teaches; blocking does not help [large A/B, free non-commercial games] | Cheung: direction while learning, discovery after [qual]; Portal ch. 01 gates [practice] | Direction comes from the **space** (one sightline, one gate). No UI blocking. |
| On-demand help | Helps complex games (Foldit +12%) | Hurt Refraction (−12% levels, −15% time) | Keep H diegetic and quiet in `edu_01`, and A/B test it. |
| Narration timing | Mayer: narration alongside the visual [lab] | Valve: silence while solving [practice] | PA at start and end; sound effects narrate the act. |
| Narrator tutorialising | Portal: dialogue as last-resort hint | Bastion: never tutorialise | The PA states goals and consequences, never buttons. |
| Ambiguity | Smith & Worch: invite interpretation | Blow: extreme clarity in the first layer | Rule vignettes must be unambiguous; backstory may be ambiguous. |

Evidence quality:
- Andersen measures engagement (not comprehension) in three free, non-commercial games (two casual Flash games and Foldit), with pictures-and-text tutorials only.
- Cheung et al.'s advice to give direction first and discovery later is the authors' recommendation from qualitative coding, not a measured effect.
- Frommel 2017 and Kao 2021 are VR studies; carrying them over to a flat-screen first-person game is an inference.
- Mayer's effects come from short science lessons with students. The redundancy result rests on 2 tests (later summaries report smaller effects; unverified).
- RITE is one case study (n=16).
- Practitioner commentary is post-hoc and suffers from survivorship bias, but it is the only source tied to 3D first-person puzzle play.

---

## 2. 권고 (Recommendations for 시간 관리국)

### 2.1 Structure

- **Prologue = performance before competence, plus a promise.** The player performs a late-game act (rewinding their own day into the pocket watch) with help from glyph hints. That gives Cheung's early taste of power and HL2's promise to the player in one sequence and teaches all five verbs (look, E, right-click, left-click, hold F) before the first puzzle.
- **Kishōtenketsu across the education wing:**
  - *Ki*, `edu_01`: the price.
  - *Shō*, `edu_02`: reversal.
  - *Ten*, `edu_03`: a door that stays open only while it is fed. The price is paid *while you walk*, which turns the rule into movement.
  - *Ketsu*, `edu_04`: payment (납부). The room's colour drains away, a twist in both mechanics and story.
- **Kishōtenketsu inside `edu_01`:**
  - Ki: the cabinet blocks the exit.
  - Shō: the player pairs it with something.
  - Ten: the cheap option, the wall clock, fills up at 12 hours with a clunk.
  - Ketsu: the player pays with the cake, and the PA names whose cake it was.

### 2.2 Beat sheet: the first five minutes

Times are target medians for a first-time player who has played the prologue. "Glyph" means a key hint next to the crosshair, shown on the first 3 uses only (`20-ui` §3).

| t (m:ss) | Beat | Player does | Eye goes to (designed focal) | Audio / PA | Teaches |
|---|---|---|---|---|---|
| 0:00–0:06 | Black, then fade in. Room 037, 17:5x. No date, no name | nothing | — | fluorescent hum; distant PA chime and a muffled "반납 조회 10분 전입니다." | stakes, tone |
| 0:06 | **Control given** (input in under 10 s; no unskippable cinematic, Cheung's deal-breaker) | look | brass glint in the half-open drawer, 4 m ahead at eye level: the only colour | room tone | look |
| 0:06–0:25 | Walk to the desk. E opens the drawer (glyph "E 열기") | WASD, E | the pocket watch; the crosshair turns port-shaped; label "회중시계 · 인식표 없음" | drawer slide | move, E |
| 0:25–0:40 | Glyph "▶ 미래 · 우클릭". Right-click the watch; orange ring; the lower lifeline appears | right-click | watch, then the bottom lifeline | T-01 click (future timbre) | future target |
| 0:40–0:55 | The mirror above the washbasin, lit from the corridor, shows the player with **faint warm colour on cheeks and hands** (a clone's lived day, `00-world` §4). Aiming at the reflection: "사원 000001". Glyph "◀ 과거 · 좌클릭" | left-click | own reflection (Portal ch. 00); the upper lifeline | past timbre | past target, mirror (seeds G19) |
| 0:55–1:10 | Glyph "F 누르고 있기". Hold for about 5 s: the warmth drains from the reflection along the beam into the watch; the hands spin; the body **replays its own recent walk backward** toward the door; **the drawer stays open** (objects persist, people do not, `01-bureau` §1); lifelines move in opposite directions | hold F | the two lifelines; the watch | reversed footsteps against forward ticking (sound effects do the narrating) | the transfer, equal and opposite, colour as time |
| 1:10–1:35 | Back at the desk. E on the memo pad: handwriting appears, "미안. 네 오전을 조금 썼어." E puts the watch into a false bottom; close the drawer | E ×2 | handwriting (Nanum Pen) | pen scratch | intrigue (memo, watch) |
| 1:35–2:00 | Walk out. Cut to the 18:00 return assembly: grey clones in line, applause, PA chant "오늘 하루를 반납하게 되어 영광입니다." Only forward input works; place a hand on the collector (E) | W, E | the collector's light at the end of the line | chant, applause | tone, the ritual |
| 2:00–2:15 | Collector hum rises, white-out, a stamp lands: **시간 관리국 / DEPARTMENT OF TIME** | — | title | stamp | — |
| 2:15–2:30 | 09:00 chime. Same room 037, same mirror; the player is **fully grey**. PA: "시간 관리국에 처음 오신 것을 환영합니다." … "본 안내 방송은 최초 출근자에게만 제공됩니다." | look | mirror: missing warmth (contrast with 0:40) | PA (the first laugh) | recontextualisation |
| 2:30–2:50 | Top drawer, label "어제의 나": only a handover note ("09:10까지 총무과. 처음 뵙겠습니다라고 할 것."). The watch is hidden until the end of Act 1. Corridor: 038 says "처음 뵙겠습니다." | E (optional), walk | drawer, then 038 | one line from 038 | **comprehension probe** (does the player check the drawer?) |
| 2:50–3:10 | 총무과 window, stamp (E). T-01 slides through the slot with an **intact** brass safety seal tagged "안전 잠금 — 생물·사람" | E | the seal | stamp; clerk silent | lock (sets up §2.5) |
| 3:10–3:20 | Elevator to B1 (load). Wrist slip prints: "B1 신입교육부 · 제1교육실 · 출구로 나가십시오" | — | floor indicator | printer chatter | goal |
| 3:20–3:28 | `edu_01` threshold: low-pass on sound, dust freezes in the corridor beam. **First frame (§2.4)**: cake (centre), green cabinet across the exit behind it, white "비상구" sign above. The lit mirror on the left wall shows the player | walk in | cabinet (colour), then cake, then sign | room tone drops | dead zone |
| 3:28–3:32 | PA (on crossing the threshold): "첫 과제입니다. 출구로 나가십시오." | — | — | PA ~3 s | goal |
| 3:32–3:45 | PA (after the crosshair rests on the cabinet 1 s, or 6 s pass): "이 방에는 흐르는 시간이 없습니다. 방 안에서 찾으십시오." **Then the PA is silent until the room is clear** | aim | cabinet label "넘어짐 — 2일 전" | PA ~4 s | rule hint without buttons |
| 3:45–4:05 | Left-click the cabinet (no glyph: a retention test; glyph only after 20 s without it). Look for a payer. Right-click the cake: the **잔상** (ghost) shows the cake 2 days on | left-click, right-click | cake ghost | silence | prediction before commitment |
| (branch) | Player tries the clock first: hold F, the clock fills at 12 h with a clunk, "미래 여유 0", the cabinet only partly rises. Re-target the cake (the split solution is valid, `30-stage` §4) | right-click clock, F, right-click cake | clock face, partial cabinet | mechanical clunk | G4 container; the cost is unavoidable |
| 4:05–4:15 | Hold F about 4 s: papers fly back into the cabinet and it rights itself; the cake slumps and cracks; **green flows along the beam into the cake**; −2일 / +2일 | hold F | split attention between cabinet and cake (we log glances at the cake) | reversed crash against fast-forwarded creak | **값** |
| 4:15–4:25 | Door revealed. **1.5 s silence**, then (cake in view, or 3 s pass) PA: "잘하셨습니다." … "케이크는 귀하의 것이었습니다." | look | cake (look-back) | PA ~4 s | meaning (Hodent) |
| 4:25–4:50 | Walk to the door, E opens it. The ruined cake stays visible through the corridor window of `edu_02` | walk, E | — | — | persistence (Smith & Worch) |

Slower players (no prologue, showcase walk-up) should still clear `edu_01` within **2:30** of entering. Glyph hints cover the verbs they did not see.

### 2.3 PA script and rules (방송 규칙)

**Rules (implement as a `PaDirector` listening to `Events`):**
1. Lines only at room entry, after the objective is done, and at exit, plus at most 3 one-shot reactive segments per room.
2. Never while `transfer_started` is active, within 3 s after `transfer_stopped`, or within 5 s of any `coupling_changed` (the player is thinking).
3. One sentence per line, 4 s or less, no line ever repeated (Kasavin). Never name an input; never describe what is visible.
4. A two-tone chime 0.4 s before every line acts as an attention cue. Duck ambience by 6 dB.
5. Subtitles go through `Events.subtitle` (min size 22, band opacity 75%+, `20-ui` §1).

| Room | Trigger | Line (KR) | Why |
|---|---|---|---|
| Prologue | 0:02 (distant, muffled) | "반납 조회 10분 전입니다." | stakes without exposition |
| Prologue | assembly | "오늘 하루를 반납하게 되어 영광입니다." (chant) | tone |
| 037 | 09:00 | "시간 관리국에 처음 오신 것을 환영합니다." / "본 안내 방송은 최초 출근자에게만 제공됩니다." | the joke lands the premise |
| edu_01 | threshold | "첫 과제입니다. 출구로 나가십시오." | goal only |
| edu_01 | cabinet focused 1 s, or 6 s | "이 방에는 흐르는 시간이 없습니다. 방 안에서 찾으십시오." | rule without buttons |
| edu_01 (react) | player walks back out the entrance | "출구는 반대편입니다." | refusers (Stanley Parable / HL2 cn_124) |
| edu_01 (react) | 3 beam hits with no vessel (`beam_fired`, `vessel == null`) | none; T-01 shows "접속구 없음" | UI handles affordance errors, the voice does not |
| edu_01 (react) | 90 s with no `coupling_changed` | none; yesterday's memo on the lectern glints (H) | quiet, on-demand help (Andersen) |
| edu_01 | objective done + 1.5 s, cake in view | "잘하셨습니다." / "케이크는 귀하의 것이었습니다." | meaning lands after the act |
| edu_01 | door opened | "다음 교육실로 이동하십시오." | close |

Yesterday's memo in `edu_01` (H): "시계는 작다. 케이크는 크다. —어제의 나". It names the containers, not the solution.

### 2.4 Where the player looks first: `edu_01` composition spec

- **One axis.** Entry corridor, lectern and exit door sit on one line, about 7 m. From the threshold, the cake is in the lower-centre third (about 3.5 m away), the cabinet across the door in the upper-centre third (about 6.5 m), and the "비상구" sign at the top. The goal, obstacle and price are all in frame 1 (the AoE II lesson).
- **Light.** The corridor key light rakes along the floor to the cabinet, with dust in the beam as a leading line. The emergency lamp pools on the cake. No other bright spot in the first view.
- **Colour.** Saturated: the cabinet only. The cake needs a **readable saturation floor**: pastel, but clearly not grey. A flagged tension with `30-stage` "거의 무색"; see Decisions. The clock face is faint. Nothing else carries colour. No brass fittings on any unregistered prop.
- **Mirror.** On the left wall at entry, lit from the room side, so the player sees themselves within 2 s (Portal ch. 00). It pays off the prologue mirror.
- **Clock.** On the east wall at eye level, outside the first frame, so it is found while *searching for an alternative payer*. Being second is what makes it the twist.
- **Clutter.** Overturned chairs and papers are B/W, low contrast and non-registered. Following Portal ch. 05 and Blow, nothing reads like a red herring.

### 2.5 Misteaching risks and fixes

1. **Self-targeting in the prologue, then the lock in Act 1** (Smith & Worch's warning about showing what the player cannot do). Fix: in the prologue, T-01's brass seal is visibly **broken** (yesterday's self tampered with it); in Act 1 it is intact. If the player aims at their reflection in `edu_01`, T-01 shows "잠김 — 인적자원부 결재 필요". That turns the contradiction into a promise (HL2 cn_125), and the player who tries it is showing transfer of knowledge.
2. **"T-01 teleports me."** In the prologue the body slides back. Fix: the beam and the colour drain must be visible in the mirror while it happens, and the watch hands must spin, so the cost and the destination are always on screen.
3. **"Orange = destroy."** Portal ch. 03 shows players over-generalising colour. In `edu_01` the future target gets worse. Fix: in `edu_03` (door) and the first flower room, the *future* target must visibly improve.
4. **"The clock is a free sink."** Keep clocks rare and small (`10` §1). In `edu_01` the clock may pay 12 h of the 48 h, which teaches splitting (G5) without removing the cost.
5. **The watch has colour but no tag.** Colour means a port exists; a tag means it is registered (`00-world` §3, §8). Label it "인식표 없음" so the colour rule stays absolute.
6. **Tapping F.** First-time players may tap instead of hold. Fix: a hold-progress tick on the gauge, and a release that freezes half-way (`30-stage` §3.5) so tapping is visibly "a little".

---

## 3. 검증 (How to verify comprehension in playtests)

**Protocol (Valve 2006/2009, Faliszek, RITE):**
- External testers who have never seen the game.
- The designer of the room watches.
- No hints, no answers, no rewards.
- Recruit 5–8 testers per round. Fix obvious problems between participants (RITE category 1), then re-verify with the next testers.
- Run half the sessions silent and half think-aloud: think-aloud adds the *why* but distorts play (Ambinder).
- Before the round, agree on a **zero-tolerance list**:
  1. select past and future correctly;
  2. hold F;
  3. state equal-and-opposite;
  4. name what was sacrificed;
  5. find reversal (by the end of `edu_02`).
- Valve: "Often you learn more from what playtesters don't experience." Faliszek: when testers fail, it is our fault.

**Telemetry hooks** (existing `Events`): `focus_changed` (gaze proxy), `coupling_changed`, `beam_fired` (count `vessel == null`), `transfer_started` / `transfer_stopped(moved_ms, reason)`, `stage_reset`, `objective_changed`, `subtitle` (to timestamp PA lines), plus camera yaw/pitch sampled at 10 Hz. Write one JSONL file per session.

**Observable behaviours, with targets for a "good" round:**

| # | Behaviour | Means | Target |
|---|---|---|---|
| B1 | Time from `edu_01` entry to the first left-click on the cabinet | goal and obstacle read | median ≤ 30 s |
| B2 | Both targets set and ghost visible ≥ 1 s before the first F | prediction before commitment | ≥ 70% of testers |
| B3 | Releases F before full and looks at the cake | felt the cost | ≥ 40% |
| B4 | Cake in the central 20° for ≥ 1 s during F-hold | attention to the price | ≥ 80% |
| B5 | Looks for an alternative payer (aims at the clock or other objects) before committing the cake | cost aversion, which is the design working | ≥ 50% |
| B6 | Looks back at the cake within 5 s of the door appearing | emotional registration | ≥ 60% |
| B7 | Checks the "어제의 나" drawer at 09:00 | connected prologue and Act 1 | ≥ 50% |
| B8 | Aims at their own reflection in `edu_01` | transferred the prologue verb | log only, no target |
| B9 | Beam shots with no vessel | affordance confusion if high | median ≤ 2 |
| B10 | Unprompted Q or R use | found reversibility | log only |
| B11 | Teach-back (non-leading, after the session): "이 도구가 하는 일을 처음 보는 친구에게 설명해 주세요." Score 1 point each for: two objects / one back and one forward / same amount / something gets worse | rule comprehension | ≥ 3 of 4 for 80% |
| B12 | Story recall: "프롤로그에서 무슨 일이 있었나요?" (watch, memo, return) | story works (Swift & Wolpaw) | ≥ 2 of 3 |
| B13 | Intrigue: "다음에 가장 궁금한 것은?" Count answers about the watch, memo, calendar or colour | Cheung's intrigue | ≥ 1 per tester |
| B14 | Misconceptions in think-aloud: "충전", "저장", "총알", "파괴" | storage, ammo or destroy models (AoE's villager/swordsman confusion) | 0 after iteration |

---

## 4. 결정할 것 (Decisions for the owner)

See the `decisionsForUser` field in the returned summary. The main ones:
- prologue length (5 min as documented, or 2:15);
- prologue self-targeting through the mirror, or a scripted gun-to-chest move;
- how reactive the PA is;
- subtitle defaults;
- whether H is available in `edu_01`;
- a saturation floor for the cake;
- whether 총무과 is skipped in the showcase build;
- whether the clock in `edu_01` can pay part of the cost.

---

## 5. Checklist for 시간 관리국

1. The player has control by 0:06 or earlier; nothing before the title screen is unskippable.
2. By 1:10 of the prologue the player has used look, E, right-click, left-click and held F at least once each.
3. Glyph hints appear only on the first 3 uses of each verb, and again after 20 s of failing to use the needed verb.
4. The core rule room (`edu_01`) is cleared at a median of 5:00 or earlier for prologue players, and 2:30 or less after entry for walk-up players.
5. In `edu_01`'s first frame from the threshold, the exit sign, cabinet and cake are all visible (screenshot check `edu_01-entry`).
6. Only registered objects have saturation above the grey threshold in `edu_01`, verified by a saturation histogram of the capture (coloured area ≤ 5%).
7. The cake is identified as interactable (crosshair hover) by 8 of 8 testers within 30 s of entry.
8. No unregistered prop in `edu_01` carries a brass port or tag.
9. The mirror in `edu_01` shows the player within 2 s of crossing the threshold, at default FOV.
10. The PA never starts a line while F is held, within 3 s of release, or within 5 s of a target change (automated test on `PaDirector`).
11. Every PA line lasts 4 s or less, names no input, and never repeats in a session.
12. The edu_01 clear line plays only after 1.5 s of silence following the objective, with the cake in view or after 3 s.
13. A refusal response exists: walking back out of `edu_01` triggers "출구는 반대편입니다." once.
14. Shooting a non-port surface gives a UI "접속구 없음" and a sound, never a voice line.
15. The ghost (잔상) appears whenever both targets are set, before F, in every edu room.
16. Releasing F freezes both objects mid-change (cabinet half up, cake half down) in the same frame.
17. Q and R work in `edu_01` (reversal is discoverable before it is taught).
18. No edu room has a timer, death, or score penalty.
19. The prologue T-01 has a broken seal, the Act 1 T-01 an intact one, and aiming at the reflection in Act 1 shows the lock message.
20. The 09:00 drawer contains only the handover note; the watch is unreachable until the end of Act 1.
21. In `edu_03` and the first flower room, the future target visibly improves (no "orange = destroy" generalisation, B14).
22. The ruined cake persists and is visible from `edu_02`'s corridor window.
23. The telemetry logger writes all `Events` listed in §3 plus 10 Hz camera samples to one JSONL file per session.
24. Each round runs 5–8 external testers with the room's designer present; no one gives hints or answers questions.
25. Zero-tolerance concepts (§3) are met by ≥ 80% of the final round before the build is called showcase-ready.
26. Teach-back score ≥ 3/4 for ≥ 80% of testers; story recall ≥ 2/3.
27. A/B the H-memo in `edu_01` (available vs. unavailable) on B1 and on time to clear, before keeping it.

---

## Sources

Primary unless marked. "Opened" means I read the text myself; otherwise the access route is stated.

1. Andersen, E., O'Rourke, E., Liu, Y.-E., Snider, R., Lowdermilk, J., Truong, D., Cooper, S., Popović, Z. "The Impact of Tutorials on Games of Varying Complexity." CHI 2012, pp. 59–68. https://grail.cs.washington.edu/projects/game-abtesting/chi2012/chi2012.pdf (opened)
2. Cheung, G., Zimmermann, T., Nagappan, N. "The First Hour Experience: How the Initial Play can Engage (or Lose) New Players." CHI PLAY 2014, pp. 57–66. https://www.microsoft.com/en-us/research/wp-content/uploads/2016/02/First20Hour20-20CHIPlay20201420-20preprint2.pdf (opened)
3. Frommel, J., Fahlbusch, K., Brich, J., Weber, M. "The Effects of Context-Sensitive Tutorials in Virtual Reality Games." CHI PLAY 2017, pp. 367–375. https://doi.org/10.1145/3116595.3116610 (abstract only, via search listing; the abstract confirms n = 39 and a VR wave shooter)
4. Kao, D., Magana, A. J., Mousas, C. "Evaluating Tutorial-Based Instructions for Controllers in Virtual Reality Games." PACM HCI 5, CHI PLAY 2021, Art. 234. https://people.csail.mit.edu/dkao/pdf/kao2021chiplay2.pdf (opened: abstract and method)
5. Ambinder, M. "Valve's Approach to Playtesting: The Application of Empiricism." GDC 2009 slides. https://cdn.fastly.steamstatic.com/apps/valve/2009/GDC2009_ValvesApproachToPlaytesting.pdf (opened)
6. Speyrer, D., Jacobson, B. "Valve's Design Process for Creating Half-Life 2." GDC 2006 slides. https://cdn.fastly.steamstatic.com/apps/valve/2006/GDC2006_HL2DesignProcess.pdf (opened; the slides themselves carry a 2007 copyright line)
7. Swift, K., Wolpaw, E. "Integrating Narrative and Design: A Portal Post-Mortem." GDC 2008 slides. https://cdn.fastly.steamstatic.com/apps/valve/2008/GDC2008_PortalPostMortem.pdf (opened)
8. Valve. Portal developer commentary (2007), transcription. https://theportalwiki.com/wiki/Portal_developer_commentary (opened; fan transcription of in-game audio)
9. Valve. Half-Life 2 developer commentary, 20th Anniversary Update (2024), transcription. https://combineoverwiki.net/wiki/Developer_commentary/Half-Life_2 (opened, Trainstation section only; fan transcription)
10. Reeves, B. "Thinking With Portals: Making A Test Chamber." Game Informer, 17 Mar 2010. https://gameinformer.com/b/features/archive/2010/03/17/thinking-with-portals-making-a-test-chamber.aspx (opened; [secondary] quoting Valve)
11. Kerr, C. "How GLaDOS solved one of Portal's biggest problems." Game Developer, 10 Oct 2017. https://gamedeveloper.com/design/how-glados-solved-one-of-i-portal-s-i-biggest-problems (opened; [secondary] quoting Robin Walker via PC Gamer)
12. Remo, C. "Valve's Faliszek: Playtesters Aren't Idiots, It's You." Gamasutra, 7 Aug 2008. https://www.gamedeveloper.com/game-platforms/valve-s-faliszek-playtesters-aren-t-idiots-it-s-you (opened; [secondary])
13. Nutt, C. "The Structure of Fun: Learning from Super Mario 3D Land's Director." Gamasutra, 13 Apr 2012. https://www.gamedeveloper.com/design/the-structure-of-fun-learning-from-i-super-mario-3d-land-i-s-director (opened; interview with Koichi Hayashida)
14. Kerr, C. "How Miyamoto built Super Mario Bros.' legendary World 1-1." Game Developer, 8 Sep 2015. https://gamedeveloper.com/design/how-miyamoto-built-i-super-mario-bros-i-legendary-world-1-1 (opened; [secondary] summarising Robinson, M., "Video: Miyamoto on how Nintendo made Mario's most iconic level," Eurogamer, 7 Sep 2015, which I could not open; this article does not contain the Goomba/Koopa detail, for which see 32)
15. Smith, H., Worch, M. "What Happened Here? Environmental Storytelling." GDC 2010, slides and speaker notes. http://www.witchboy.net/wp-content/uploads/2010/03/What_Happened_Here_Web_Notes_Small.pdf (opened)
16. Carson, D. "Environmental Storytelling: Creating Immersive 3D Worlds Using Lessons Learned from the Theme Park Industry." Gamasutra, 1 Mar 2000. https://www.gamedeveloper.com/design/environmental-storytelling-creating-immersive-3d-worlds-using-lessons-learned-from-the-theme-park-industry (opened)
17. Peckham, M. Interview with Jonathan Blow on The Witness. TIME, 9 Jun 2016. https://time.com/4355763/the-witness-jonathan-blow-interview (opened; [secondary] interview)
18. Alexander, L. "The Witness: Modeling epiphany." Gamasutra, 6 Jun 2014. https://gamedeveloper.com/design/-i-the-witness-i-modeling-epiphany (opened; [secondary] interview)
19. Kasavin, G. "In-Depth: Writing Bastion." Supergiant Games blog, 26 Oct 2010. https://www.supergiantgames.com/blog/in-depth-writing-bastion (opened)
20. Cork, J. "The Stanley Parable's Creators Talk About Choice And Stumbling Into Success." Game Informer, 17 Mar 2014. https://www.gameinformer.com/b/news/archive/2014/03/17/the-stanley-parable-39-s-creators-talk-about-choice-and-stumbling-into-success.aspx (opened; [secondary] report of Wreden and Pugh's GDC 2014 talk)
21. Mayer, R. E., Moreno, R. "Aids to computer-based multimedia learning." Learning and Instruction 12 (2002) 107–119. https://www.sfu.ca/~jcnesbit/EDUC220/ThinkPaper/MayerMoreno2002.pdf (opened)
22. Gee, J. P. "Good Video Games and Good Learning." Phi Kappa Phi Forum 85(2), Summer 2005, 33–37. https://ocw.metu.edu.tr/file.php/85/ceit706/week7/PaulGee.pdf (opened)
23. Medlock, M., Wixon, D., Terrano, M., Romero, R., Fulton, B. "Using the RITE method to improve products; a definition and a case study." UPA 2002. https://jpattonassociates.com/wp-content/uploads/2015/04/rite_method.pdf (opened)
24. Hodent, C. Fortnite UX talk slides, Japanese translation (popinsight). https://popinsight.jp/wp-content/uploads/2021/03/64f4fae7c77ac25c587d17cfca77e585.pdf (opened; translated deck, date of original talk not stated; the slide dates the two tutorial versions September 2014 and February 2015)
25. Sheffield, B. "GDC Europe: Limbo's Carlsen On Making Players Your Worst Enemy And Your Best Friend." Gamasutra, 16 Aug 2010. https://www.gamedeveloper.com/pc/gdc-europe-i-limbo-i-s-carlsen-on-making-players-your-worst-enemy-and-your-best-friend (opened; [secondary])
26. Simas, J. "Inside — Teaching through Level Design." Game Developer community blog, 25 Jul 2016. https://www.gamedeveloper.com/design/inside-teaching-through-level-design (opened; [secondary], blog)
27. Gee, J. P. "Learning by Design: Games as Learning Machines." Interactive Educational Multimedia 8 (2004). Fish-tank and sandbox principles. Not opened; known via secondary listings only.
28. Juul, J. The Art of Failure. MIT Press, 2013. Not opened; not relied on.
29. Yan, S., Seif El-Nasr, M. "Visual attention in 3D video games." ETRA 2006. https://doi.org/10.1145/1178823.1178849. Not opened (repository blocked); not relied on.
30. Cook, D. "The Chemistry of Game Design." Gamasutra, 2007. https://www.gamedeveloper.com/pc/feature-the-chemistry-of-game-design- . Only the excerpt opened; the skill-atom method is not relied on.
31. Hodent, C. The Gamer's Brain. CRC Press, 2017. Not opened; the slides (24) were used instead.
32. Nintendo. "Iwata Asks: New Super Mario Bros. Wii," Volume 2, "Applying A Single Idea To Both Land And Sky" (Satoru Iwata with Takashi Tezuka and Toshihiko Nakago; no date on the page). https://iwataasks.nintendo.com/interviews/wii/nsmb/1/5 (opened during verification)

---

## Verification notes

Fact check of this report, 22 December 2026. 27 of the 32 sources were opened or re-opened (full text for 1, 2, 4–7, 15 and 21–24; article or page text for 8–14, 16–20, 25, 26 and 32; abstract only for 3). Numbers and quotes were compared with the source text.

**Confirmed as written:** all Andersen et al. figures (45,000+ players, eight conditions, +75%/+29%, +25%/+12%, −12%/−15%, 31%) and the quoted sentence; Cheung et al.'s data counts (212, 35, 6) and quoted phrase; all four Mayer & Moreno rows (they are median effect sizes); every Medlock et al. figure (16 participants, 15 later sessions, 30 of 31, 97%); the Portal commentary nodes for chambers 00, 01, 02, 03, 05 and 15; HL2 nodes cn_113, 117, 119, 120, 125; the Reeves, Kerr 2017, Kasavin, Gee, Swift & Wolpaw, Speyrer & Jacobson, Ambinder, Smith & Worch, Carson, Alexander, Sheffield, Remo and Hodent claims; Frommel (n = 39) and Kao (433 participants, four games).

**Corrected:**
1. Summary item 1 said tutorials paid off in Foldit "only when" shown in context. Up-front tutorials also helped there (+25% levels, +12% time); in-context ones helped more. Reworded.
2. Andersen caveat said all three games were casual web games. The authors call Refraction and Hello Worlds casual and say Foldit is not. Reworded, and added that the help-button numbers come from the "help only vs. no tutorial" comparison and that the low-effort explanation is the authors' speculation.
3. "Players want direction while learning, discovery afterwards" was presented as a finding. It is the authors' recommendation; the data show demand for both. Reworded.
4. Kao et al. 2021 is a VR study (tooltips on virtual controllers). Added "VR" and flagged the transfer to our viewmodel as an extrapolation.
5. Portal ch. 08 was not "split into three"; two chambers were inserted before it. The node about players seldom looking upward is in Escape part 2 (Jeep Barnett); the "ch. 10" label was removed.
6. HL2 cn_124: the commentary says the constrained scene let the team react appropriately in general, not answer every response. Reworded.
7. "Avoided red herrings" was attributed to The Witness. In the TIME interview Blow says that about *Braid*. Reworded. The extreme-clarity quote is about The Witness and is verbatim.
8. The Goomba/Koopa detail was attributed to coverage of the Eurogamer video; the cited article does not contain it. Re-sourced to Nintendo's Iwata Asks interview (source 32), where Tezuka says it.
9. Hayashida does not say Miyamoto "insisted on planning the twist"; he says Miyamoto always talked about thinking ahead to the third step. Reworded.
10. Inside: the blog says the fridge stands out by placement and contrasting colour and the bird's flight catches the eye. Reworded.
11. Smith & Worch's door example was paraphrased with a detail ("a door the player can never close") that is not in the notes. Reworded.
12. The Stanley Parable: the clause that the narrator's reactions "carry the game" is not in the Game Informer report and was removed; the three reactions are confirmed.
13. RITE was labelled [study]; it is a single case study and is now labelled so. Carson gives a figure of 15 seconds where the report said "within moments".

**Removed:** nothing was fabricated; no source was removed. One unsupported clause (item 12) and one wrong attribution (item 8) were taken out.

**Still unverified or weak:**
- Frommel et al. 2017 beyond the abstract.
- The Eurogamer Miyamoto video itself (known only through Game Developer's summary).
- Gee 2004 fish tanks / sandboxes (secondary listings only), as already stated in §1.6.
- Reeves 2010 is journalism quoting Valve; the rule that GLaDOS speaks only as a puzzle opens and closes is practitioner opinion from playtests, not a measured result.
- All beat-sheet timings, PA rules (4 s, 3 s, 5 s, 1.5 s windows) and playtest targets (B1–B14 percentages) in §2–§3 are this report's proposals. No cited source supplies those numbers.
- "5–8 testers per round" and "half think-aloud, half silent" are proposals. RITE sets no fixed number of participants, and Ambinder only lists the costs and benefits of think-aloud.

The checklist is unchanged: none of its 27 items depended on a corrected claim.
