# 퍼즐 이론과 통찰의 과학 · Puzzle theory and the science of insight

Research brief for **시간 관리국 / Department of Time**. It covers puzzle definitions, MDA and Schell, research on puzzle difficulty, generation and evaluation, the cognitive science of insight, practitioner talks, red herrings, solution uniqueness and dependency charts, and maps all of it onto doc 13 (G1–G20) and `edu_01` (doc 30). [Sn] tags point to the Sources list, where each source is marked by how much of it I read. Evidence grades: **E1** controlled or large-sample experiment; **E2** observational or analytic study; **E3** practitioner talk or postmortem; **E4** secondary summary only.

## 0. 요약 · Key findings

1. **No wrong first picture, no aha.** Insight comes from an impasse that forces the solver to drop a constraint they brought with them, or to split a perceptual chunk [S8, E1]. A room without a misleading first picture can teach, but it will not feel clever.
2. **Order insights by how broad the dropped assumption is.** Problems that needed a broader constraint dropped were solved less often. Once a constraint had been dropped, the difficulty did not come back on later problems of the same type [S8, E1]. One clean insight room per constraint, ordered narrow (which object pays), then middle (what a direction means), then wide (I am an object).
3. **Difficulty is not solution length.** In human Sokoban data, counterintuitive moves and whether the level splits into independent parts predicted solving time well. Solution length predicted it only weakly (Pearson 0.30, Spearman 0.47), and the authors judge it a poor predictor [S33, E2].
4. **Shortcuts are a recurring failure.** The Refraction team reports that even its veteran level designers made puzzles that could be solved without the target concept (one worked example), and that adding distractor pieces often handed players the tools for a simpler solution [S32, E3: the authors' own design experience, reported in a peer-reviewed paper; not a measured rate]. Doc 11's "standard stock" rule puts a shortcut candidate in every room.
5. **Introduce, practise, combine.** Successful puzzle games introduce each skill alone, then raise difficulty until the next skill arrives [S34 via S35, E2: a structural analysis of four games, with no player data]. Traynor trimmed puzzle steps and possibility space to keep Parabox approachable, shipping 364 puzzles and leaving more than 600 drafts unused [S25, E3].
6. **Tutorials and hints often fail in simple games.** In a study of more than 45,000 players, tutorials helped only the most complex game [S37, E1]. With 50,000 students in one educational maths game (Refraction, on BrainPOP), four hint systems all did worse than having no hints [S38, E1]. Both studies come from the same lab and from free web or classroom games, so transfer to a paid 3D puzzle game is untested. The "H = yesterday's memo" hint should be delayed, graded and measured.
7. **Aha moments stick and feel true, even when wrong.** Solutions that came with a self-reported aha were recalled better 14 days later (64.4% against 52.4%; 50 participants, magic-trick problems) [S17, E1], and solvers also have aha feelings about wrong answers [S16, E1]. The world must confirm every aha immediately.
8. **Good puzzles are found, then curated** [S21, S22, S25, S28, E3].
9. **Time carried between rooms needs a dependency chart that includes the vessels.** Without one, P28 (carrying a vessel out of a room settles that room's ledger) can leave rooms unsolvable [S30].
10. **`edu_01` is a sound teaching room, not an insight room, and its spec has two inconsistencies** (§7). The first real insight belongs in `edu_03` (G3).

## 1. 정의 · What a puzzle is

**Suits.** Suits defines playing a game as "the voluntary attempt to overcome unnecessary obstacles". The player accepts rules that forbid more efficient means because those rules make the activity possible. He calls this acceptance the *lusory attitude* [S1, E4]. Doc 11 is effectively a list of such rules, each with an in-world reason: only ports can be shot, two targets are always required, 12 m line of sight. That is right. Suits' point is that players *embrace* arbitrary limits that create the activity. Do not apologise for rules or pile up exceptions, because every exception weakens the contract.

**Kim.** A puzzle is a problem that is fun to solve and has a right answer [S2, E4]. In his TED talk he reportedly adds that everyday problems are not very well-designed puzzles (search-result summary only; unverified against the talk). Doc 13 §6 bans single-answer rooms. The two agree if "right answer" means a *verifiable goal state*, not a unique move sequence: the player must know without doubt that they are done.

**Juul.** Puzzle rooms are *progression* structures, and the bureau's meta-layer (payment, ranking, embezzlement) leans towards *emergence* [S3, E4]. Juul measures failure cost in lost time, notes that Braid's rewind makes it minimal, and argues that feedback suggesting improvement is possible keeps players going [S4, full]. The ledger restore (R) and G2 make failure nearly free. That is good for experimenting, but it invites brute force (§4). The post-death line "방금 뭘 하려고 했더라" already frames failure as temporary, as Juul advises.

**Karhulahti.** He separates puzzle, strategic and kinesthetic challenges, and argues that a puzzle alone cannot make a game [S5, a theoretical paper, not an empirical one; abstract]. Judge the puzzle rooms (G1–G19) and the strategic G20/payment layer separately. G8 (releasing F at a peak) risks becoming a *kinesthetic* test, which doc 13 §6 forbids (checklist 13).

**Schell.** He calls a puzzle a game with a dominant strategy [S7, E4]. His ten puzzle principles [S7, E4]: make the goal easy to understand; make it easy to get started; give a sense of progress; give a sense of solvability; increase difficulty gradually; parallelism lets the player rest; pyramid structure extends interest; hints extend interest; give the answer; perceptual shifts are a double-edged sword. What they mean here:
- **Solvability** is guaranteed by the laws-only test (doc 13 §0.3) and the PA line "방 안에서 찾으십시오". Every room must contain all the time it needs.
- **Parallelism** is missing in the linear vertical slice. Make B2 a diamond of open rooms (§5).
- **Perceptual shifts** (G19 mirror, G15 self) need foreshadowing (§3).

## 2. MDA

Mechanics produce Dynamics, which produce Aesthetics. Designers reason from mechanics outward, players from aesthetics inward. The eight aesthetics are Sensation, Fantasy, Narrative, Challenge, Fellowship, Discovery, Expression and Submission [S6, full]. The list is often criticised as arbitrary (no source cited here; unverified), so treat it as vocabulary. Here the target aesthetics are **Discovery**, **Challenge** and **Narrative**, with a tone MDA has no word for: complicity. Paired transfer and the colour-equals-time rule produce "every fix has a casualty" and "the building greys as I work". A G14 room (someone else's savings) can be easy and still be the strongest room in Act 2, because its aesthetic is guilt. Tag every room spec with one or two target aesthetics and check them in debriefs.

## 3. 통찰의 과학 · The science of insight

### 3.1 Findings

**Representational change** [S8, E1, full]. Problem solving runs through exploration, impasse, insight and execution. Past experience shapes the first picture of the problem. If that picture holds no solution, the solver reaches an impasse. Two processes can break it: *constraint relaxation* (dropping an assumption about what counts as a solution) and *chunk decomposition* (seeing a familiar unit as parts). The authors' own example could open a design document for this game: to get through a locked door in time, "search for an ax rather than a key". Across four matchstick-arithmetic experiments:
- Wider-scope constraints were dropped less often (tautology was hardest, then operator, then value).
- Tight chunks were decomposed less often than loose ones.
- On a second block of matched problems the differences between problem types were no longer significant. The hardest types showed significant transfer.

A follow-up eye-tracking study (24 solvers) reports that only representational change explained both the performance and the gaze data [S9, E1, abstract]. The detail that solvers who restructured looked longer at the elements to be decomposed is not in the abstract (unverified). Ohlsson (1992) makes impasse a precondition for this change, though reviewers note that an impasse does not always lead to insight [S10, E4].

**A competing account.** MacGregor, Ormerod and Chronicle's *progress-monitoring* model says solvers pick moves that look like progress and change strategy when progress stalls [S11, E4, record only]. The two theories disagree on the trigger, but both imply that **players must be able to see the obvious approach failing**.

**Other findings:**
- Insight depends on finding an effective representation. Cue salience and hints can narrow the search, and "noticing invariants" helps [S12, E4]. Σ Δt = 0 is an invariant, and the HUD's two lifelines moving in opposite directions show it. Keep it prominent.
- On insight problems, solvers' sense of how close they are jumps suddenly instead of rising step by step [S13, E1]. A 2016 study that adapted the method to magic tricks (not a direct replication) found no difference in warmth ratings, although it had to drop about 70% of trials from that analysis [S13]. The evidence is mixed.
- The aha feels sudden, easy, pleasant and true, which may come from a sudden jump in how easily the solution is processed [S14, review].
- The aha has several dimensions (pleasure, suddenness, certainty), it occurs with wrong answers too (about 37% of incorrect solutions were rated above the average for correct ones), and strong ahas go mostly, but not only, with correct ones [S16, E1; 70 undergraduates, 35 magic tricks, no feedback on correctness].
- Aha solutions are recalled better [S17, E1], which fits the generation effect: what you produce yourself is remembered better than what you read [S20; an experimental finding, but read here only through secondary summaries, which also report some reversed results].
- Insight is a sudden reinterpretation that produces a non-obvious reading, and it goes with internally focused attention [S15, review]. Restructuring and the aha feeling do not always occur together [S18].
- Taking a break (incubation) helps. Longer preparation before the break helps more, and an undemanding activity during it beats a demanding one [S19, E1].

### 3.2 Design rules for aha moments

1. **Build the wrong picture deliberately, then break it.** G1 (`edu_01`) teaches *fix = PAST, pay = FUTURE*. G3 (a door works only while it receives time) and G11 (rewinding a lift brings it back) must break that picture. Doc 13 should say plainly that **G3 is the first designed insight**, and that its "ax" is realising the thing you want to work is the FUTURE target.
2. **Order by constraint scope.** Proposed list of assumptions players will bring, from narrow to wide:
   - *Who pays*: G1, G4, G5.
   - *What direction means*: G3, G11, aging as the goal (doc 10 §1 double wins), G10.
   - *What a room contains*: G9, and G19 as a chunk-decomposition case.
   - *Who is an object*: G15, G16, G17, comparable to the tautology constraint.

   The act structure (objects, then savings, then people) already follows this order. That is an analogy to the lab data, not a tested result.
3. **One catch room per constraint, then rely on transfer.** A second G11 room *practises* the idea. Repeating the surprise is filler.
4. **Keep impasse quiet.** The stillness of the 사구역 suits internally focused attention [S15] and Blow's aim of cutting mental noise [S23]. While the player idles, no PA chatter and no story beats.
5. **Allow leaving and returning** [S19; S7 parallelism; S31 options].
6. **Confirm within a second**: cabinet rises, colour flows, ledger stays equal. False insights feel just as good [S16].
7. **Narrative ahas follow the same pattern.** For doc 13 §5's seven moments, set up a plausible first reading ("a dull office"), give consistent clues the player can reason from, because self-generated conclusions stick [S17, S20], and add one juxtaposition that triggers the shift (a room drained by payment, then a room that is grey from the start).

## 4. 실무자 · Practitioners; one idea, red herrings, uniqueness

**Blow and ten Bosch** (IndieCade 2011) [S21, E3; the article covers only Blow's points]. Blow fixed The Witness's line rules one at a time, and partition puzzles followed. He says this "came from exploration, not from a top-down decision". He treats surprise as information: a puzzle that only confirms expectations says nothing. He also says a complete answer in Braid meant checking a time rule against everything in the game world (monsters, doors, keys). At GDC Europe he described himself as a curator who cleans up what the system produces [S22]. The Witness aims at "modelling the feeling of epiphany with great care", in a clear, deliberate world [S23]. **Action:** build a completeness matrix of 7 object types × PAST/FUTURE × in its own room/carried/mirrored/self, with defined, law-consistent behaviour in every cell before rooms use it.

**Traynor** (Parabox, GDC 2024) [S25, E3, full]. He wanted to show off a system, not stump players: "The purpose of the puzzles is to showcase this cool system!" He simplified puzzles, removed solution steps and trimmed the possibility space. He found ideas by listing pairs of mechanics and by noticing moments where something almost happens. He ran about 15 full narrated video playtests with fresh non-expert players in batches of one or two, and watched each whole video before changing anything. A showcase vertical slice has the same goal as Parabox.

**Teikari**: a designer who makes every decision alone goes blind to much of the difficulty, and levels he thought simple proved very hard for players [S27, E3]. He relied on a regular group of beta testers, so the rule that only fresh testers count comes from Traynor [S25], not from him.

**Hazelden and Davis** prototyped in PuzzleScript before writing code, to test whether the mechanics could support puzzles. They kept the prototype as their level editor and valued severe restrictions [S28, E3]. Lavelle created PuzzleScript, and researchers have built automated evaluators for it [S29]. I found no primary Lavelle interview, so nothing is attributed to him. **Action:** build a headless *ledger sandbox* for tuning rooms without 3D.

**Grant** (GDC 2021; read only through one secondary note, so the wording and the bracketed glosses below are unverified against the talk itself) [S26, E4] says:
- Eureka moments are the atoms of puzzles.
- Cut "chaff".
- Make what is important stand out, and make what stands out important.
- Make experimenting cheap.
- Make the key move provably unique.

He also splits red herrings into kinds:
- **Dressings** (decoration that looks relevant)
- **Distractors** (unneeded affordances)
- **Fake or ghost puzzles** (avoid)
- **Dead-end approaches** (fine if they fail for an obvious reason)
- **Rabbit trails** (wrong approaches that cannot easily be shown wrong; seal them off)

**Valve.** The Companion Cube level was fixed by keeping the button always visible, then adding environmental hints, then dialogue: "When all else fails great dialogue is an excellent hint". The climactic fire pit worked partly because its puzzle was easy [S39, E3]. Ambinder's playtesting talk: "Nothing beats direct gameplay observation". Thinking aloud gives a real-time view of players' thoughts but interferes with play, and post-session Q&A is limited because players do not know why they act as they do [S40, E3]. **Hermans** (blogger, secondary) recommends the smallest setup, removing red herrings, and introducing, ramping and then combining [S41, E4].

### 4.1 One idea per room

Linehan's pattern [S34/S35], Traynor's trimming, Grant's "chaff" and Blow's curation agree. Insight research adds a caution: a pure "show" room has no impasse and so no aha [S8]. **Proposed unit per grammar rule:**
- **Show** room: the rule alone (`edu_01` is one).
- **Catch** room: the natural move is blocked and one assumption must be dropped. This is the insight.
- **Use** room: combines the rule with an earlier one (doc 13 §4).

### 4.2 Red herrings

- **Distractors create shortcuts.** Adding distractors often hands players the tools for a simpler solution [S32, the authors' design experience]. Stock items (pot, clock, ice, candle) are allowed only if the laws rule each one out of the solution (too small, irreversible, locked) and the solver confirms it.
- **Honest dead ends.** The `edu_01` clock is a model dead-end approach: tempting (it looks like a free bank) and plainly full at a quarter. It teaches G4 by failing, *if the reason for the stop is readable*.
- **No rabbit trails.** Decorative brass taps near puzzle objects would be rabbit trails. The "접속구 없음" response is the right negative signal.
- **Salience is built into the world.** Colour marks registration, so registered objects stand out against black and white, which is Grant's "what stands out is important" for free. Protect it: no colourful set dressing. In a 14-player Portal study, a faint red cue light was missed in two levels, and the authors argue that this kept players from the breakthrough (a qualitative observation, not a measured delay) [S35]. Our equivalent risk is a nearly drained object being read as unregistered, so every port should always show a glint.

### 4.3 Uniqueness: a disagreement

Kim [S2] and Grant [S26] favour a right or unique key move. Doc 13 §6 and Gilbert [S31] favour options. Smith et al. allow several solutions if *all* of them demonstrate the concept, and verify this formally [S32, a formal method, not an empirical result]. **Policy: one key insight, many ways to carry it out.** Write a concept invariant per room (for example "every passing solution ages the cake by ≥ 36 h"). A solver enumerates every solution, and the build fails if any solution breaks the invariant.

## 5. 난이도·평가·의존도 · Difficulty, evaluation, dependency

- **Sokoban** (about 2,000 solved attempts by 294 players, 785 hours of play, 35 four-box levels). Median solving time ranged from about one minute to nearly an hour. Correlation with solving time, Pearson and Spearman:

  | Predictor | Pearson | Spearman |
  | --- | --- | --- |
  | State-space size | −0.11 | −0.07 (not significant) |
  | Solution length | 0.30 | 0.47 |
  | Counterintuitive moves | 0.52 | 0.69 |
  | Box change (each box its own group) | 0.51 | 0.74 |
  | 2-decomposition | 0.63 | 0.82 |
  | Model of human search | 0.76 | 0.66 |

  Humans spent 14.5% of their time in dead states, although 73.8% of states were dead [S33, E2; one domain, 35 levels; the authors note the Pearson values are unstable]. Mapping Sokoban's counterintuitive moves onto our transfers is an analogy, not a tested result. **Action:** each room spec records its *counterintuitive transfers* (moves that temporarily worsen something tied to the goal, or that park time) and its *independent subgoals*.
- **Verifying that there is no shortcut.** Smith et al. search over all possible play [S32]. Our rooms are small, and outcomes change only at event thresholds and capacity limits, so exhaustive enumeration over pairs × amounts at those boundaries is cheap. It belongs in the test suite next to `ledger.total_ms()`.
- **Learning curves and breakdowns** [S35, E2]. The method: chart the optimal action count per level, record think-aloud play, code the strategies players use (Trial & Error, Experiment, Stop & Think, Take the Hint, Repetition), and compare with the optimum. In Portal's level 3, the seven novices averaged 58 actions (SD 36) against an optimum of 4. Misunderstandings carried over into later levels. Progress made without learning satisfies players less (Iacovides et al., as summarised in S35; see also S36). **Action:** log transfers against the optimum. Treat rapid back-and-forth Q swaps and repeated R as breakdown signals.
- **Tutorials and hints** [S37, E1]. Tutorials raised play time by up to 29% only in the most complex game (Foldit). Context-sensitive tutorials helped only there, and restricting player freedom had no benefit. On-demand help improved engagement in Foldit, had no effect in Hello Worlds and hurt in Refraction. All four hint systems did worse than no hints in an educational game [S38, abstract and introduction]; the same paper notes that hints do help in intelligent tutoring systems. Practitioners like hints [S7, S39], so the evidence conflicts. **Action:**
  - Lock H for the first N minutes, or until a breakdown signal fires.
  - Make the first memo point to an *observation*, not a move (cue salience [S12]).
  - A/B test it.
- **Dependency charts.** Gilbert builds them backwards from the goal. They reveal dead ends, bottlenecks and linearity, a good chart forms diamonds, and each act ends at a bottleneck [S30]. His 1989 rules: clear objective, obvious sub-goals, show the need before the means (no backwards puzzles), no arbitrary puzzles, reward the player's intent, give options [S31]. For the vertical slice:

```
Prologue ─▶ 총무과 ─▶ edu_01 G1(+G4 probe) ─▶ edu_02 G2 ─▶ edu_03 G3 [first insight]
 ─▶ edu_04 G6 ─▶ ◇ B2: A (G5 split) │ B (G3+G11 lift) │ C (G9 carry, optional) ─▶ main valve
```

  Under G9 and P28, time can be carried out of a room and leave it unsolvable from its new baseline. That is Gilbert's "I forgot to pick it up" in another form. Draw **vessel edges** on the chart, and make the solver check every reachable settled state.

## 6. G1–G20 지도 · Grammar map

Roles: **T** teach (show), **I** insight (catch), **P** practise, **C** combine, **S** strategic (not a puzzle [S5]).

| G | Role | Where | Assumption dropped / skill | Main risk | Test |
| --- | --- | --- | --- | --- | --- |
| G1 값 | T | edu_01 | Builds "fix = PAST" | none | ≥90% solve without H |
| G2 되돌림 | T | edu_02 | Failure is cheap | Q/R used to brute-force | rate of Q back-and-forth |
| G3 가동형 문 | **I** | edu_03 | "What I want to work *receives* time" | becomes a timing test | think-aloud shows reframing |
| G4 그릇 | probe→P | edu_01→B2 | capacity | stop reason unreadable | player explains the stop |
| G5 나눠 치르기 | C/I | B2-A | one debt, several payers | tedium | ≤2 independent subgoals |
| G6 납부의 셈 | T+S | edu_04 | optimise | score chasing | replay rate |
| G7 색으로 읽기 | skill | all | read time level by colour | pale object misread | aim-dwell; port glint |
| G8 정점 | P | Act 1 late | precision | becomes kinesthetic | event snap |
| G9 운반 | I/C | Act 2 | a room holds only its own time (false) | soft-lock (P28) | solver over settled states |
| G10 완충 | **I** | Act 2 | storage reorders | counterintuitive, so hard | count counterintuitive moves |
| G11 거꾸로 기계 | **I**→P | B2-B | rewind = repair (false) | repeated insight | one catch room only |
| G12 비가역 | T | Act 2 | loss is real | hidden loss | ghost shows `[되돌릴 수 없음]` |
| G13 연쇄 | **I** | Act 2 | sequences | ghost spoils the chain | preview scope decision |
| G14 남의 저축 | aesthetic | Act 2 | (moral weight) | feels like a toll | debrief hesitation |
| G15 나를 되감기 | **I** (widest) | Act 2 end | I am an object | sprung shift | mirror and lock message in edu_01 |
| G16 나에게 넣기 | I/S | Act 2–3 | same as G15 | ending trade-off unclear | debrief |
| G17 사람의 문 | P | Act 3 | G11 applied to people | moral block | time to first use |
| G18 규모 섞기 | C | Act 3 | many small vessels | "slog" | steps vs counterintuitive moves |
| G19 거울 | I (chunk) | Act 2 | the reflection is a target | targeting myself by mistake | mis-target rate |
| G20 납부하지 않기 | S | Act 2+ | strategic choice | reduced to pure optimisation | hide/pay distribution |

The doc 13 §4 combinations (G3+G11, G8+G12, G9+G14, G15+G16, G19+G15) are **C** rooms. Place each after both of its parts have had their own T or I room.

## 7. `edu_01` "값" · Deep dive

**Role.** A show room for G1 with a dead-end probe for G4. Two strengths:
- The blocked exit is visible on entry, so the player sees the need before the means [S31].
- Only three objects are registered, so the room is minimal [S25, S41].

It is not an insight room: the player has nothing to unlearn yet. Its payoff is the line "케이크는 귀하의 것이었습니다", which lands because the player *caused* the damage [S20].

**The small aha is the clock.** A player who tries the clock as a free bank sees it stop early. That is an honest dead end [S26], and it shows the current approach failing [S11]. The stop must *say why*: the clock's lifeline hits its end marker, the FUTURE glass tube stops filling, and a short dry click plays. Without this, the probe becomes a rabbit trail.

**Spec problems to fix first:**
1. **Clock capacity does not add up.** Doc 30 says the clock has a range of "±12시간" and starts at 6 h. It also claims the clock takes 12 h (stopping "at a quarter" of 2 days) and lets a 12 h + 36 h split pass. Under doc 10's definition (future headroom = `life − age`), a life of 12 h and an age of 6 h give 6 h of headroom, which is one eighth of 2 days, not a quarter. The spec is consistent only if "±12시간" means something other than `life = 12 h`, and it does not say so. Pin `life − age` and unit-test it. (Re-checked against doc 30 §2 and §4 and doc 10 §2.)
2. **The goal breaks P32.** §4's goal is `age ≤ 22년 − 2일`. Under P32's half-open event rule (an event applies from `age ≥ at`), rewinding exactly 2 days lands on the fall event: the goal passes while the cabinet still *shows* fallen. That is a false confirmation. P32 itself says goals are written as states, not ages, so doc 30 §4 contradicts it. Write the goal as the state "not fallen", and test the boundary. (Re-checked against DECISIONS P32 and doc 30 §4.)
3. **Overshoot is silent.** At 4 days the cake goes mouldy at no cost. That is fine for now, but log it, because G6 will punish it later.
4. **Shortcut audit:**
   - The player cannot squeeze past the cabinet.
   - The unregistered door cannot be targeted.
   - Aiming at your own reflection shows the safety-lock message. This plants G15/G19 and shows the need before the means.
   - The cake (2 h old) cannot usefully pay for anything.
5. **Concept invariant:** every passing solution ages the cake by at least 48 h minus the clock's real headroom.

**Playtest:**
- 5–8 naive players, thinking aloud, on video.
- Measure time to first designation, whether they tried the clock and can explain why it stopped, and transfers against the optimum of 1.
- After the room, rate pleasure, suddenness and certainty [S16], and ask "what did this room teach?".
- One week later, ask them to state the law [S17].

## 8. 근거의 질 · Evidence quality

The strongest evidence (E1) [S8, S16, S17, S19, S37, S38] comes mostly from lab tasks (matchsticks, magic tricks) or educational games. That it transfers to 3D puzzle rooms is plausible but untested. S16 and S17 rely on self-reported aha, so within the experiments the aha itself is observed, not manipulated. E2 results [S33, S35] each come from one domain with small samples (35 levels; 14 players, 7 of them novices). S32's statements about designers and distractors are the authors' own design experience (E3), although its solver method is formal. S37 and S38 come from one lab and from free web or classroom games. Practitioners (E3) agree with each other on trimming, curating and naive playtesting. They disagree with controlled studies on hints, and with each other on uniqueness (synthesis in §4.3). Representational change and progress monitoring disagree on what triggers insight but lead to the same design rule. Warmth-rating results conflict [S13]. Grant, Kim's essay and Schell's principles are read only through secondary summaries, and the 2015 Rock Paper Shotgun designer roundtable could not be accessed.

---

## Checklist for 시간 관리국

1. Each room spec states its role (T/I/P/C/S), its target aesthetic(s), and, for I rooms, the one assumption to drop.
2. Doc 13 names G3 (`edu_03`) as the first designed insight, overturning "fix = PAST".
3. Insight rooms follow the order who pays → what direction means → what a room contains → who is an object, with exactly one catch room per assumption.
4. Each room spec lists its counterintuitive-transfer count and independent-subgoal count, and main-path rooms never go down in both. (Basis: an analogy from Sokoban data [S33]; check it against our own playtest times.)
5. The completeness matrix (7 types × PAST/FUTURE × own/carried/mirrored/self) is fully defined before rooms use it.
6. The headless ledger sandbox runs a room's transfers from the command line in under 1 s.
7. A solver in CI enumerates the solution classes for every room and fails the build if any passing solution breaks that room's concept invariant.
8. The solver finds zero soft-locks across all reachable P28-settled states in the vertical slice.
9. `edu_01`: the clock's `life − age` equals the headroom the text assumes, and a unit test checks it.
10. `edu_01`: the goal is the state "not fallen", and at exactly −2 days the appearance and the goal agree.
11. `edu_01`: when the clock is full, the end marker, the glass tube and the stop sound all fire within 100 ms, and at least 4 of 5 testers who try the clock can explain why it stopped.
12. Every registered object, even almost drained, shows a port glint at 12 m, and no decorative brass looks like a port.
13. G8 rooms snap transfers to lifeline events, so no room needs timing under 300 ms.
14. G3 doors cannot close on a player standing in the doorway, and holding F keeps the transfer alive until the player crosses the threshold.
15. The ghost preview's scope (direct targets only, or chains too) is decided, written down, and checked in every G13 room.
16. H is locked until N minutes have passed or a breakdown signal fires, the first memo points to an observation rather than a move, and every use is logged. (Basis: one educational game [S38]; treat as a hypothesis and A/B test it.)
17. No PA lines or story beats play after 20 s of player idling in a puzzle room.
18. B2 opens at least two rooms at once, and the player can leave a room and come back without losing progress.
19. Every room's blocked goal is visible from its entrance.
20. A dependency chart with vessel edges exists for the vertical slice and shows a diamond ending in one bottleneck.
21. Each insight room has had at least 5 fresh testers, thinking aloud, on video; each whole video was watched before changes; breakdowns are coded with the five strategy codes.
22. Logs record time, transfers against the optimum, R/Q/H counts and aim-dwell per object, and any room with median transfers more than 5 times the optimum is flagged.
23. After each insight room, most testers who solved it rate it as sudden, and can state the law correctly.
24. One week after a session, at least 70% of testers state Σ Δt = 0 in their own words.
25. Every registered object either takes part in the intended solution or is ruled out by a law, as confirmed by the solver.

---

## Sources

Read status: **full** text, **abstract**, **secondary** (someone else's summary), or **not opened**.

- [S1] Suits, B. *The Grasshopper*, 1978; via https://en.wikipedia.org/wiki/Lusory_attitude (secondary; book not opened).
- [S2] Kim, S. "The Art of Puzzles", TED 2008, https://www.ted.com/talks/scott_kim_the_art_of_puzzles?language=ko (not opened); definition via https://blogs.ams.org/mathgradblog/2016/06/29/scott-kim-power-puzzle-creation/ (secondary; it gives the definition only, not the remark about everyday problems).
- [S3] Juul, J. "The Open and the Closed", CGDC 2002, https://www.jesperjuul.net/text/openandtheclosed.html (secondary or abstract).
- [S4] Juul, J. "In Search of Lost Time: On Game Goals and Failure Costs", FDG 2010, https://jesperjuul.net/text/losttime/ (full).
- [S5] Karhulahti, V.-M. "Puzzle Is Not a Game! Basic Structures of Challenge", DiGRA 2013, https://dl.digra.org/index.php/dl/article/view/670 (abstract).
- [S6] Hunicke, LeBlanc, Zubek. "MDA", AAAI workshop 2004, https://users.cs.northwestern.edu/~hunicke/MDA.pdf (full).
- [S7] Schell, J. *The Art of Game Design*. Puzzle principles via https://library-sigma-mauve.vercel.app/details/game-design/puzzles/Puzzle-Design (secondary; an unsigned personal notes site dated 10 Mar 2025, so low reliability). GDC 2009 slides https://web.cs.wpi.edu/~rich/courses/imgd4000-d09/lectures/schell-GDC09.pdf (not opened).
- [S8] Knoblich, Ohlsson, Haider, Rhenius. "Constraint Relaxation and Chunk Decomposition in Insight Problem Solving", JEP:LMC 25(6) 1534–1555, 1999, https://www.kognition.uni-koeln.de/literature/Knoblich_etal_1999.pdf (full).
- [S9] Knoblich, Ohlsson, Raney. "An Eye Movement Study of Insight Problem Solving", Memory & Cognition 29(7), 2001, pp. 1000–1009, doi:10.3758/BF03195762, https://research.ceu.edu/en/publications/an-eye-movement-study-of-insight-problem-solving/ (abstract; the fact check confirmed it through PubMed, PMID 11820744).
- [S10] Ohlsson, S. 1992, "Information-processing explanations of insight and related phenomena" (not opened; read as cited in S8).
- [S11] MacGregor, Ormerod, Chronicle. "Information processing and insight", JEP:LMC 27(1) 176–201, 2001, https://www.research.lancs.ac.uk/portal/en/publications/informationprocessing-and-insight-a-process-model-of-performance-on-the-ninedot-and-related-problems(87c0e93e-b1b1-4a76-acf8-17c31e5fb851)/export.html (record only).
- [S12] Kaplan, Simon. "In Search of Insight", Cognitive Psychology, 1990, https://data.zhenzhi.com/details/1/1010454035 (abstract or secondary).
- [S13] Metcalfe, Wiebe, Memory & Cognition 15(3), 1987, https://link.springer.com/article/10.3758/BF03197722 (abstract); Hedne, Norman, Metcalfe, "Intuitive Feelings of Warmth and Confidence in Insight and Noninsight Problem Solving of Magic Tricks", Frontiers in Psychology 7:1314, 2016, https://www.frontiersin.org/articles/10.3389/fpsyg.2016.01314 (abstract; an adapted method, not a direct replication).
- [S14] Topolinski, Reber, Current Directions in Psychological Science 19(6), 2010, https://www.psychologicalscience.org/journals/current-directions/0963721410388803/ (abstract).
- [S15] Kounios, Beeman, Annual Review of Psychology 65, 2014, https://annualreviews.org/doi/pdf/10.1146/annurev-psych-010213-115154 (abstract).
- [S16] Danek, Wiley. "What about False Insights?", Frontiers in Psychology 7:2077, 2017, https://www.frontiersin.org/articles/10.3389/fpsyg.2016.02077/pdf (abstract).
- [S17] Danek et al. "Aha! experiences leave a mark", Psychological Research 77(5), 659–669, 2013, https://link.springer.com/doi/10.1007/s00426-012-0454-8 (abstract; confirmed through PubMed, PMID 23007629).
- [S18] Wiley, Danek, Nature Reviews Psychology 3, 2024, https://www.nature.com/articles/s44159-023-00257-x.pdf (abstract).
- [S19] Sio, Ormerod, "Does incubation enhance problem solving? A meta-analytic review", Psychological Bulletin 135(1), 94–120, 2009, https://pubmed.ncbi.nlm.nih.gov/19210055/ (abstract).
- [S20] Slamecka, Graf, JEP:HLM 4(6), 1978, https://andymatuschak.org/prompts/Slamecka1978.pdf (secondary; not opened).
- [S21] Kumar, M. "IndieCade: Inside Jonathan Blow's Puzzle Design Process", Game Developer 2011, https://gamedeveloper.com/design/indiecade-inside-jonathan-blow-s-puzzle-design-process (full).
- [S22] Parkin, S. "GDC Europe: Braid's Blow proposes a new philosophy of game design", Game Developer 2011, https://gamedeveloper.com/design/gdc-europe-i-braid-i-s-blow-proposes-a-new-philosophy-of-game-design (full).
- [S23] Alexander, L. "The Witness: Modeling Epiphany", Game Developer 2014, https://gamedeveloper.com/design/-i-the-witness-i-modeling-epiphany (full).
- [S24] Blow, J. "Truth in Game Design", GDC Europe 2011, https://www.gdcvault.com/play/1014982/ (not opened; gated).
- [S25] Traynor, P. "System-Centric Puzzle Design in Patrick's Parabox", GDC 2024 slides, https://media.gdcvault.com/gdc2024/Slides/GDC+slide+presentations/Traynor_Patrick_SystemCentricPuzzle.pdf (full).
- [S26] Grant, E. "30 Puzzle Design Lessons From The World's Greatest Puzzle Communities" (title as shown on GDC Vault), GDC 2021, https://gdcvault.com/play/1027306/30-Puzzle-Design-Lessons-From ; video https://www.youtube.com/watch?v=oCHciE9CYfA (not opened); read via the S7 note (secondary).
- [S27] Teikari, A., MCV, https://mcvuk.com/development-news/when-we-made-baba-is-you/ (snippet only in the original research; opened and confirmed in the fact check); GDC 2020 talk https://gdcvault.com/play/1026590/Reading-the-Rules-of-Baba (not opened).
- [S28] "Q&A: A Good Snowman Is Hard To Build", Game Developer 2014, https://gamedeveloper.com/design/q-a-a-good-snowman-is-hard-to-build (full); https://alan.draknek.org/talks/ (full).
- [S29] Lim, Harrell, IEEE CIG 2014, https://people.csail.mit.edu/culim/lim2014approach.pdf (abstract).
- [S30] Gilbert, R. "Puzzle Dependency Charts", 2014, https://grumpygamer.com/puzzle_dependency_charts (full).
- [S31] Gilbert, R. "Why Adventure Games Suck", 1989, https://grumpygamer.com/why_adventure_games_suck (full).
- [S32] Smith, Butler, Popović. "Quantifying over Play", FDG 2013, https://grail.cs.washington.edu/wp-content/uploads/2015/08/smith2013qop.pdf (full).
- [S33] Jarušek, Pelánek. "Difficulty Rating of Sokoban Puzzle", STAIRS 2010, https://www.fi.muni.cz/~xpelanek/publications/stairs2010-final.pdf (full).
- [S34] Linehan et al. "Learning curves…", CHI PLAY 2014, https://cora.ucc.ie/handle/10468/3461 (not opened, HTTP 403; findings via S35).
- [S35] Visani Scozzi, Iacovides, Linehan. CHI PLAY 2017, https://eprints.whiterose.ac.uk/130552/1/Learning_in_games_evaluation.pdf (full).
- [S36] Iacovides, Cox, Avakian, Knoll. CHI PLAY 2014, https://oro.open.ac.uk/46982 (abstract).
- [S37] Andersen et al. "The Impact of Tutorials on Games of Varying Complexity", CHI 2012, https://grail.cs.washington.edu/projects/game-abtesting/chi2012/chi2012.pdf (full).
- [S38] O'Rourke, Ballweber, Popović. L@S 2014, https://grail.cs.washington.edu/wp-content/uploads/2015/08/orourke2014hsm.pdf (abstract).
- [S39] Swift, Wolpaw. Portal post-mortem, GDC 2008, https://cdn.fastly.steamstatic.com/apps/valve/2008/GDC2008_PortalPostMortem.pdf (full).
- [S40] Ambinder, M. Valve playtesting, GDC 2009, https://cdn.fastly.steamstatic.com/apps/valve/2009/GDC2009_ValvesApproachToPlaytesting.pdf (full).
- [S41] Hermans, Tom. "How to make a good puzzle - An explorable explanation", Game Developer blog, 29 Aug 2018, https://gamedeveloper.com/design/how-to-make-a-good-puzzle---an-explorable-explanation (full; secondary weight).

---

## Verification notes

Independent fact check, 2026-12-21. 28 of 41 sources were opened (full text for S8, S25, S32, S33, S35, S37, S38, S39, S40). §7 was re-checked against doc 30, doc 10 and DECISIONS.

- **Confirmed:** all seven quotations are verbatim and under 15 words. The numbers from S17, S25, S33, S35, S37 and S38 match. Both `edu_01` spec problems are real.
- **Corrected:**
  - S32 regraded from E2 to E3. Its claims about designers and distractors are one worked example and the authors' experience, not a measured rate, so "the default failure" became "a recurring failure".
  - S13: Hedne et al. 2016 is an adapted study, not a replication.
  - S35: the faint cue light is a qualitative observation from 14 players, not a measured delay.
  - S33: real coefficients given for solution length, the box-change row added, the sample described correctly.
  - S40, S1, S21, S27 and S37: wording brought in line with the sources.
  - Source entries S2, S7, S9, S13, S17, S19, S26, S27 and S41 completed.
- **Removed:** "Only naive testers count" as a statement by Teikari, who used a regular beta group. One of two quoted headings from S31 was unquoted. No fabricated source was found.
- **Marked (unverified):** Kim's remark about everyday problems (S2), the gaze detail from S9, critics calling the MDA list arbitrary (no source), and Grant's wording and glosses (S26, read through one unsigned notes page).
- **Not opened in the fact check:** S3, S6, S10, S12, S14, S15, S20, S24, S29, S36. Bibliographic details of S11, S18 and S34 were confirmed by search only.
- **Caution:** the experimental findings come from matchstick arithmetic, magic tricks and educational web games. Applied to a first-person 3D puzzle game they are hypotheses for the playtests in checklist items 21 to 24.
