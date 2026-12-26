# Game feel, juice, first-person interaction and UI motion for 시간 관리국

Report key: `game-feel`. Scope: what the research and practitioner literature says about game feel, juice, input latency, first-person camera and viewmodel motion, diegetic UI, UI motion timing, feedback for held actions, haptics/audio sync and accessibility, turned into concrete numbers for the T-01, the HUD and `edu_01`.

Evidence labels used below: **[controlled]** = experiment with measured outcomes; **[survey]** = literature review; **[practitioner]** = talk, postmortem, guideline or shipped code; **[standard]** = standards body; **[derived]** = my own calculation from a cited source; **[proposal]** = my recommendation, to be tuned in playtests. Sources are numbered [S#] and listed at the end.

---

## 0. Short version

1. The F hold is the game's one continuous real-time control. Treat it as an ADSR envelope (attack 0.4 s, sustain, release) [S1, S4], with an answer on the **first rendered frame**: the first ~50 ms must already sound and look like a valve opening.
2. More juice is not better. In a pre-registered study (N = 1,699), amplified feedback *reduced* competence, curiosity and effectance, while success-dependent feedback raised them [S13]. The authors suspect their amplified condition unintentionally impeded players' sense of agency, so read this as a caution about one implementation, not a general law. A study with N = 3,018 found an inverted U [S12]. Keep juice proportional, honest and saved for real state changes.
3. Colour is information here (P20), so juice gets **no colour of its own**: only the source object's hue, or grey.
4. People detect motor-to-visual delay at about 51–90 ms (median band), the most sensitive at 26–40 ms [S17]. Target ≤ 50 ms click-to-photon. Never smooth mouse look.
5. Godot's `Camera3D.fov` is **vertical** (75° = 107.5° horizontal at 16:9) [S20]; the repo's asset research assumes 75° horizontal. Set 62° vertical (≈ 94° horizontal) plus a slider.
6. Bob the **tool, not the camera** (Half-Life 2 code [S21]; XAG 117 [S23]). Off-the-shelf console games made 42–56% of participants motion-sick within 50 minutes [S22]; that study did not isolate bob or FOV, so it shows the size of the risk, not its cause.
7. No display type wins everywhere; the authors found numbers best where precision matters and suggest that pairing an on-object display with a redundant HUD element may be worth it. They also say their results do not support the advice to prefer diegetic displays wherever one can [S28]. Keep both the twin lifelines and the T-01 glass tubes.
8. Past `#67BAFF` and future `#FFA659` keep their hue difference under every simulated colour-vision deficiency, but have **almost the same lightness** (L* 73 vs 76) [derived, S38]. Keep ◀/▶ everywhere; consider moving them apart in lightness.
9. A 3–8 s F hold is a prolonged hold [S23, S24]. Ship a toggle mode.

---

## 1. 게임 감각이란 · What game feel means here

**Swink [S1–S3, practitioner]** defines game feel as "real-time control of virtual objects in a simulated space, with interactions emphasized by polish" (as quoted in [S1]; book not opened). His 2007 article adds metaphor and rules as layers [S2]; his 2006 principles include predictable results and immediate, informative feedback [S3]. Pichlmair & Johansen cite his three time thresholds for real-time control: impression of motion, perceived instantaneous response, continuity of response [S4].

**Pichlmair & Johansen [S4, survey of 200+ sources]** group the levers as physicality (tuning), amplification (juicing) and support (streamlining). They describe juice as feedback that is superfluous from a strictly mechanical point of view, report Kao's conclusion that the amount has to fit the situation, and model eased time effects (their example is bullet time) with ADSR curves.

**What this means for 시간 관리국:**

- **Real-time control:** mouse look, walking, and above all the F hold. Puzzle G8 (정점 맞추기) depends on when the player *releases*, so feel work goes first to the transfer's attack and release.
- **Simulated space:** a frozen room where only the player, the T-01 and the coupled pair move. In a frozen room, motion reads as meaning. Give nothing else idle animation; keep the badge fade and the auto-hiding meter (20-ui §3).
- **Metaphor:** the object being controlled sets expectations [S2]. Everyone calls the T-01 a gun, but it is a valve and a meter (12-tool §1). So: resistance as it opens, a brass "thunk" when it closes, needle ballistics, liquid in the tubes. No recoil, muzzle flash or gunshot sound.
- **Polish:** colour flowing along the beam, reversed and fast-forwarded object sounds, twin lifelines (10-time-exchange §5). Already designed; this report times them.

---

## 2. 쥬스의 증거 · What the juice research actually shows

| Study | Design | Result | Quality |
|---|---|---|---|
| Juul & Begy 2016 [S11] | Same game, minimal vs. heavy redundant feedback | Juicy version rated higher on average, but players performed worse in it; the hypotheses were only partly supported. [S10] summarises the same study as finding no effect on measured experience constructs such as ease of use | [controlled], preliminary poster; abstract only, significance not checked |
| Hicks et al. 2019, CHI PLAY [S8] | Visual embellishments, Quake 3 Arena and two research games (a Frogger clone and an FPS) | Raised visual appeal; affected competence only in specific circumstances. [S10] also describes a 2019 Hicks study across action, arcade and FPS games in which juice raised meaning and curiosity but not performance or behaviour; by its genre list that is this paper, although [S10]'s citation numbers for the two 2019 papers appear to be swapped | [controlled]; abstract only |
| Hicks et al. 2019, CoG (via [S10]) | Juice compared and combined with gamification elements | Juicy audio-visual feedback gave a better experience than a plain version and an equal one to a gamified version; combining both gave a slight further gain | [controlled]; via [S10] only |
| Kao 2020 [S12] | N = 3,018, action RPG, None / Medium / High / Extreme | Medium and High beat None and Extreme, including on performance | [controlled], large; N from the abstract listing, results via [S4, S10] |
| Kao et al. 2024, CHI [S13] | Pre-registered, N = 1,699; amplification × success-dependence | Success-dependence raised effectance, competence and curiosity; amplification *reduced* them, possibly by impeding agency | [controlled], strongest |
| Singhal & Schneider 2021 [S14] | Juicy vibrotactile feedback, six versions of Breakout, N = 38, within-participants | Vibration at either juiciness level improved enjoyability and player-experience ratings over no vibration; low vs. high made little difference. Gains in appeal and immersion: (unverified, project page only). Synchronising haptics with visuals is their design principle, not a tested result | [controlled] |
| Hicks et al. 2024 [S10] | 12 game audio designers interviewed | Juicy audio = emphasis, cohesion, synesthesia; warn about excess | [qualitative] |
| Jonasson & Purho 2012 [S5]; Nijman 2013 [S6] | Talks: small tweaks to a Breakout clone and a shooter | Juice as "maximum output for minimum input" [S5] | [practitioner] |

**Where the sources disagree.** The talks present juice as a clear win. The controlled studies say it improves look and feel, rarely helps performance, and can hurt when extreme or detached from outcomes [S11–S13]. Kao 2020 found performance effects; the two Hicks 2019 studies did not, as [S10] summarises them. All of them used action games, so applying them to a puzzle game is an inference.

**Rules for this game [proposal]:**
1. **Scale the payoff with consequence, not with input.** F gets a modest, constant acknowledgement. The big moments go to state changes: `clear_door`, lifeline events (cream collapses, mould), remittance (납부) [S13].
2. **Keep cause and effect readable.** The beam runs from loser to gainer; both start and stop on the same tick (Σ Δt = 0); nothing animates at a third place.
3. **Juice gets no colour.** Grey, or the source object's hue (style bible §3). Blue and orange live only in the HUD and on the emitters.
4. **Sound is the main amplifier.** The iGPU budget is already about 14–15 ms of 16.7 (repo `spike.md`); sound costs almost no GPU [S10].

---

## 3. 응답 시간 · Latency and response budgets

| Source | Finding | Quality |
|---|---|---|
| Claypool & Claypool 2006 [S15] | Latency tolerance: first-person about 100 ms, third-person about 500 ms, RTS about 1,000 ms; Unreal Tournament accuracy fell about 35% at 100 ms | [controlled], several studies |
| MacKenzie & Ware 1993 [S16] | Pointing with 8.3 / 25 / 75 / 225 ms lag: movement time 911 / 934 / 1,059 / 1,493 ms; errors 3.6 / 3.6 / 4.9 / 11.3% | [controlled] |
| Raaen, Eg & Griwodz 2014 [S17] | Detecting button-to-visual delay: below-median participants notice about 51–90 ms, the most sensitive 26–40 ms, some only 97–182 ms | [controlled] |
| Spjut et al. 2021 [S18] | 12 vs. 20 ms: median aim time 1.348 vs. 1.530 s; N = 8 | [controlled], tiny |
| Nielsen 1993 [S19] | 0.1 s instantaneous; 1 s keeps flow; 10 s attention limit | [practitioner] |
| Godot docs [S20] | `swapchain_image_count = 2` or no V-Sync lowers lag but is less stable; physics interpolation adds lag; exclusive fullscreen helps; audio `output_latency` defaults to 15 ms | [docs] |

**Disagreement.** Claypool's 100 ms is a *performance* threshold for competitive network play; Raaen's is a *detection* threshold; Spjut suggests experts gain below 20 ms. This is not a twitch game, so the goal is that nothing *feels* late.

**Targets for 시간 관리국 [proposal]:**

| Input | First feedback | Budget |
|---|---|---|
| Mouse look | Camera rotation applied on input, before render. No smoothing, no acceleration (repo `architecture.md` 9.2 already does this) | 0 frames added by the game |
| Left/right click mark | Same frame: click sound, ◀ or ▶ stamped onto the lifeline, the emitter on that side lights | ≤ 1 frame in the game; ≤ 50 ms click-to-photon measured |
| F press | Next frame: valve attack sound (≤ 10 ms attack), valve wheel starts turning, beam lit at its minimum width. Sim ramp starts the same physics tick | ≤ 1 frame |
| F release | Sim stops on the same tick (ADR 0009). Valve "thunk" the same frame | ≤ 1 frame |
| Invalid action (F with one target, aiming at a wall) | Next frame: dull clunk plus "접속구 없음" (11-allowances); reticle jitters ±2 px for 120 ms | ≤ 1 frame |
| E use | Next frame | ≤ 1 frame |

Measure click-to-photon with a 240 fps phone camera filming the mouse and the screen. Report the median of 20 clicks per build. On the 4500U at 60 Hz, try `swapchain_image_count = 2` only if the room holds 60 fps with margin (the spike shows 14.3–15.2 ms per frame). Otherwise keep triple buffering and use exclusive fullscreen [S20].

---

## 4. 이체의 감각 · The transfer as an envelope: the 0.4 s ramp

The sim is already fixed: the rate rises linearly to the room rate R over 0.4 s, the moved amount is ⌊R·t²/0.8⌋, release stops both objects on the same tick, and the 0.2 s slow-down is presentation only (ADR 0009/0010). That makes the attack slow in *amount*: after one frame (16.7 ms) only 0.035% of a full-rate second has moved; after 0.1 s, 1.25%; after 0.4 s, 20% [derived]. If the visuals followed the amount, the first 100 ms would look like nothing happened. That is the risk.

**Fix: drive each channel from the *rate*, through its own curve, and never from the amount** [proposal, using Swink's ADSR via S4].

Let I(t) = r(t)/R = min(t/0.4, 1). This is the true normalised flow rate.

| Channel | Curve | Value at 50 / 100 / 200 / 400 ms | Why |
|---|---|---|---|
| Numbers, lifeline markers, object age and appearance | The ledger itself, updated every tick, no tween | (honest) | P32: what you see and what gets judged read the same state |
| Beam width and brightness, hum volume | V = 1 − (1 − I)² (ease-out of the rate) | 0.23 / 0.44 / 0.75 / 1.0 | The attack reads at once, but the beam never claims more flow than exists |
| Hum pitch | −7 semitones × (1 − I) | −6.1 / −5.3 / −3.5 / 0 st | "Spin-up": pitch stands for flow rate |
| Particle emission | ∝ I | 12.5 / 25 / 50 / 100% | Density = rate |
| T-01 needle | Second-order meter: ζ = 0.81, ωn = 13.5 rad/s, driven by I | Step response: 99% at 0.30 s, peak at about 0.40 s, overshoot about 1.3%. Driven by the 0.4 s ramp it trails I by about 0.12 s and peaks at about 0.72 s with about 0.6% overshoot [derived; recomputed in verification] | The ASA VU-meter standard: 99% within 0.3 ± 0.03 s, overshoot 1–1.5% [S39]. The 0.40 s figure is the *step* peak time; on the ramp the needle lags the true rate. If that lag reads as late in playtests, drive the needle from V instead of I, or raise ωn |
| Valve wheel on the T-01 | Rotation ∝ V, 0 → 90° | | A physical metaphor for "opening" |
| Gamepad haptics | strong motor 0.08 + 0.22·I; weak motor 0.05·I | | Continuous, quiet; sync rules in §8 |

**Anticipation (0–50 ms).** On the press frame: a dry brass click (the valve unseats), a 40 ms puff on the emitters, and the tool rolls 1.5° over the ramp. This is the "anticipation" the Disney-derived literature describes [S31], and it covers the window in which the sim has moved almost nothing.

**Sustain.** Keep the moving layers steady. While F is held, reduce the tool's walk-bob and sway to 30% ("steady hands"). The glass tubes and needle then stay readable, and the motion on screen comes mainly from the pair.

**Release (presentation 0.2 s).** The sim stops on the tick. Numbers and object appearance freeze on that frame. Emission stops at once. Particles still in flight speed up so that all of them land within 0.2 s; particles that arrive later would suggest time is still flowing and break cause and effect [S13]. Beam brightness and hum decay exponentially (τ = 60 ms, about 96% gone by 0.2 s). The needle falls back with the same meter ballistics.

**Automatic stop** (giver reaches 0, or receiver reaches its `life`). Everything in the release row, plus a distinct end-stop sound ("empty" or "full"), a flash on the lifeline end-cap, and a 150 ms push-back on the tool. The player is still holding F, so the stop has to be unmistakable.

**Particle travel.** Speed = max(8 m/s, distance / 0.25 s), so even at the 12 m maximum range a particle crosses in at most 0.25 s, and the beam never lags the sim by more than one Nielsen "instant" band (0.1–0.25 s) [S19].

**Fine control by tapping.** Because the ramp is quadratic in amount, a short tap moves very little. In `edu_01` (12 h/s): a 1-frame tap moves about 15 s of age; a 0.2 s tap about 36 min. The full 2-day job takes 4.0 s at full rate plus 0.2 s of ramp deficit, so about **4.2 s of holding** [derived]. That is built-in "feathering", and it covers puzzle G8 without any speed control (12-tool §6 forbids one). Teach it in 제2교육실.

**Release-timing windows [proposal].** At 60 ticks, one tick at the 일급 rate (2 days/s) is 48 min of age; at 25 yr/s it is about 0.42 yr. Make every "stop at the right moment" window at least **0.5 s of full-rate flow** wide. Add a soft audio-visual detent (a tick sound plus a 60 ms haptic pulse) as the marker crosses a lifeline event, so the player hears the peak coming. This is consistent with 13-puzzle-grammar §6 (no precise dexterity).

---

## 5. 1인칭 카메라와 손 · First-person camera, viewmodel, FOV, shake

**Evidence.**
- Valve's Source SDK applies walk bob to the **viewmodel** (`AddViewmodelBob`), not the camera. Constants: a 0.45 s bob cycle at full speed, scaled by speed; vertical bob = speed × 0.005, clamped to −7…4 units; applied as forward/up offset × 0.1, roll +0.5×, pitch −0.4×, lateral offset 0.8×, yaw 0.3× [S21, primary code]. At a walking speed close to this game's 3.6 m/s, that works out to about 0.4–0.5° of angular bob and about 1–2 cm of lateral bob [derived]. The viewmodel lag (`CalcViewModelLag`) follows the view direction with catch-up speed 5/s (time constant about 0.2 s) and a maximum lag of 1.5 [S21].
- XAG 117 asks developers to avoid camera shake, bobbing, motion blur and repetitive sway, or to let players turn them off, and to provide an adjustable FOV. Examples: Elder Scrolls Online's head-bob slider and Halo Infinite's 0–100% shake slider [S23]. The Game Accessibility Guidelines ask games to avoid camera movement that differs from controller movement (they name weapon and walk bobbing and mouse smoothing) and to offer an adjustable FOV with an appropriate default [S24].
- According to PubMed, Stoffregen et al. 2008 had 40 students play off-the-shelf console games for up to 50 minutes. Motion sickness incidence was 42–56% across conditions, and head and torso motion differed between those who later got sick and those who did not before symptoms began [S22]. Controlled, but it does not isolate bob or FOV.
- The Eiserloh camera-shake model (GDC 2016) [S7, practitioner; talk not watched]: a 0–1 "trauma" value that decays linearly; shake = trauma²; smooth noise rather than random values per frame. The Bevy engine example built from the talk uses exponent 2, decay 0.5/s and a 10° maximum roll for a 2D action camera.
- Practitioner talks frame first-person animation as communicating the tool's state and readiness: Duffin, GDC 2013; Boehm on Overwatch, GDC 2017 [S42; summaries only].

**Numbers for the T-01 and the camera [proposal]:**

| Item | Value |
|---|---|
| Camera FOV default | **62° vertical** (≈ 93.8° horizontal at 16:9, 77° at 4:3) [derived from S20]. Slider 55–80° vertical (≈ 86–112° horizontal), *labelled in horizontal degrees*. Do not leave Godot's default of 75° vertical (= 107.5° horizontal) |
| Tool FOV (`fov_override`) | Fixed 50–55° vertical, independent of the camera slider (repo `architecture.md` §9.4) |
| Camera bob | **0 by default**; "Camera motion" slider 0–100%. At 100%: vertical ±6 mm, no roll |
| Tool walk bob (at walk speed) | Vertical ±4 mm, lateral ±12 mm, roll ±0.6°, pitch ±0.4°. One vertical cycle per footstep, one lateral cycle per two steps. Scales with speed/walk_speed, fades in and out over 150 ms. 30% while F is held |
| Tool look-sway | Spring with ωn = 12 rad/s, ζ = 1 (about 0.25 s to settle); clamp 2.5° rotation and 1.5 cm offset. The reticle stays fixed at screen centre and never rides on the tool |
| Mark kick (click) | Tool pitches up 1.2° and moves back 4 mm over 40 ms, then springs back in about 200 ms. The left emitter flashes for past, the right for future |
| Transfer start / stop | Roll 1.5° over 0.4 s (valve turning), back over 0.2 s. No camera motion |
| Screen shake | Payoff events only. Rotation only, never translation (no clipping into the frozen room). Trauma² model, at trauma 1: pitch and yaw 1.0°, roll 1.5°, 15 Hz noise, decay 1.0/s. Cabinet stands up: trauma 0.5 (→ 0.25° / 0.37°). Remittance: 0.7. Honours the camera-motion slider |
| FOV kick, chromatic aberration, motion blur, vignette pulses | **None.** They cost GPU on the iGPU and are named in XAG 117 |

---

## 6. 화면 속 UI · Diegetic vs. non-diegetic UI

**Evidence.**
- **Fagerholt & Lorentzon 2009 [S25]** (Chalmers MSc thesis with EA DICE; not opened, read through citing papers). They sorted FPS interface elements by two questions: is it in the game world (spatial), and is it part of the fiction (diegetic)? That gives diegetic, non-diegetic, spatial and meta. Iacovides et al. reportedly point out that the thesis did not measure immersion (unverified: only the abstract of [S26] could be read).
- **Iacovides et al. 2015 [S26, controlled]**, Battlefield 3 with and without the HUD: removing it raised immersion for *expert* players, through greater cognitive involvement and sense of control.
- **Peacocke et al. 2015/2018 [S27, S28, controlled]**:
  - Ammo: a number on the gun did best (0.68 shots fired after running out, about 35% fewer than with HUD icons).
  - Health: a HUD number did best (players escaped in 76% of trials, against 46% with a bar at the top of the HUD); blood splatter was rated poorly and the authors advise against it.
  - Weapon choice: no significant differences.
  - Navigation: a guide line did best (21.6 s per waypoint); a compass did worst (56.4 s, 42% of trials not finished).
  - Their conclusion: no display type is best everywhere. Numbers work best where precision matters; central, on-object placement helped for ammo but mattered less for health; pairing an in-world display with a redundant HUD element may be worth it. They add that their results do not support the advice to use diegetic displays wherever one can. Limits: each display was tested alone, with 20–24 self-identified expert players per experiment.
- **Dead Space** put health, inventory and locator on the RIG suit, to remove a "wall of safety" between player and game (Ignacio, GDC 2013) [S29, summary only]. **Metro**: 4A's executive producer names realism as a pillar of the series and gives "physicalized HUD information" as one example of it, alongside the gas mask, watch and charger [S30].

**For 시간 관리국 [proposal]:** the docs already have a strong *meta-diegetic* framing: every UI element is the T-01's meter or the employee badge (20-ui, 11-allowances). The research supports keeping both layers:
- **Precise layer (HUD):** the twin lifelines with numbers in IBM Plex Mono. This is the "numbers for precision" case [S28]. Raise the meter so its centre sits at about 78% of screen height, not at the very bottom, to cut eye travel from the crosshair.
- **Glanceable layer (diegetic):** the T-01 glass tubes (left drains, right fills) and the needle. Peacocke's ammo result is the closest analogue: information on the held object, near where the eyes already are.
- **Target card** stays close to the crosshair (co-located, [S28]).
- **"Minimal HUD" option** for experienced players: hides the bottom lifelines once marked targets are known and keeps the tubes and target card. This follows Iacovides' expert finding; offer it after 제4교육실, never as the default.
- **Never hide state the player needs only to make it diegetic.** Irreversibility (`[되돌릴 수 없음]`) and auto-stop reasons need text.

---

## 7. UI 움직임 · UI motion principles and timing

**Evidence.**
- **Chang & Ungar 1993 [S31]** carried Disney's principles (from Thomas & Johnston) into interfaces, grouped as *solidity*, *exaggeration* and *reinforcement*. Solidity means objects move continuously and keep their identity instead of popping between states. Arrivals and departures should grow and shrink, not appear and vanish.
- **Material Design.**
  - M1: desktop transitions about 150–200 ms; mobile entry about 225 ms and exit about 195 ms; "Transitions that exceed 400ms may feel too slow" [S32].
  - M3 tokens: short 50–200 ms, medium 250–400 ms, long 450–600 ms. Easing: emphasized-decelerate cubic-bezier(0.05, 0.7, 0.1, 1) for entering, emphasized-accelerate (0.3, 0, 0.8, 0.15) for leaving, standard (0.2, 0, 0, 1) for movement within the screen [S32].
- **NN/g [S33]:** UI animation should generally fall between 100 and 500 ms, and in most cases between 100 and 400 ms; simple feedback about 100 ms; entering slightly longer than exiting; the more often an animation is seen, the shorter and subtler it should be.
- **Harrison et al. 2010 [S34, controlled, small N]:** progress bars with backwards-moving, decelerating ribbing felt about 11% faster: a ribbed bar had to run 5.61 s to feel as long as a plain 5 s bar, and 16.75 s to match a plain 15 s bar (20 participants).

**Where sources disagree and what this game chooses.** Material and NN/g favour eased motion. The repo docs say the UI moves like paper and instruments: it slides, stamps and quivers, and does not bounce or flash (20-ui §6). The two fit: use decelerate easing for entries, no overshoot on paper elements, and the only overshoot on the needle (≤ 1.5%, as a VU meter). Harrison's backward-ribbing trick conflicts with the semantic flow direction (beam particles must move from past to future), so **do not use it on the beam**. It can be used on the R-hold ring, which has no direction meaning.

**HUD durations [proposal, within 20-ui's 150–250 ms band where possible]:**

| Element | In | Out | Easing |
|---|---|---|---|
| Reticle → port glyph morph | 80 ms | 80 ms | standard |
| Target card (name, lifeline, balance) | 120 ms fade plus 4 px rise | 90 ms fade, after a 150 ms grace period once the reticle leaves (stops flicker at edges) | in: emphasized-decelerate; out: emphasized-accelerate |
| Mark stamp (◀/▶ drops onto lifeline) | 70 ms press, no bounce, 180 ms ink spread | — | linear press, decelerate spread |
| Bottom meter (계량창) | 200 ms, 24 px slide plus fade | 150 ms | emphasized-decelerate / -accelerate |
| Q swap (markers trade rows) | 180 ms along an arc | — | standard |
| Live numbers during transfer | every frame, no tween | — | — |
| Badge fades to 40% after 5 s idle | 400 ms | back to 100% in 120 ms on change | linear |
| Tab (badge flips to the paperwork clip) | 220 ms | 180 ms | emphasized |
| R ring (원장 복구, 1.0 s hold) | appears after 150 ms (taps never flash it); fills linearly to 1.0 s; stamp on completion | resets in 120 ms if released | linear fill, backwards ribbing allowed |
| R reset in the world | Ages glide back to the entry ledger over 600 ms with a reversed sweep sound. Presentation only; the ledger resets on the tick | — | standard |
| Key hints (first 3 times) | 150 ms | 300 ms | — |
| Remittance (the one full-screen moment) | 1.6 s: needles drop, colour drains into the pipes, mint numbers roll up, one stamp | — | scripted |

---

## 8. 소리와 진동의 동기화 · Audio and haptic sync

**Evidence.**
- **ITU-R BT.1359-1 [S35, standard]:** sound and picture are detectably out of sync when sound leads by more than about 45 ms or lags by more than about 125 ms; acceptability limits are about +90/−185 ms (PDF not opened; figures via search snippet).
- **Vroomen & Keetels 2010** (abstract via PubMed) [S37, review]: the brain tolerates intersensory lags within a wide window of temporal integration and adapts to predictable lags.
- **Kaaresoja 2016** [S36, controlled; touchscreen buttons, so only an analogy here]: feedback felt simultaneous with the press at 30–85 ms for visual, 20–70 ms for audio and 5–50 ms for tactile. For audio-plus-tactile pairs, about 25 ms tactile and 100 ms audio.
- **XAG 110 [S23]:** haptics must have an on/off and an intensity control, and must never be the only carrier of information.
- **Godot:** audio output latency defaults to 15 ms; about 23 ms was reportedly measured in one issue (unverified: issue not opened) [S20].

**Numbers [proposal]:**
- **Rule:** audio onset no earlier than the visual onset minus 30 ms and no later than plus 50 ms. Measure both in a test scene with a 240 fps camera and a microphone. Godot's audio path (about 15–25 ms) is usually *faster* than its render path (2–3 frames at 60 Hz with V-Sync), so audio slightly leading is expected. That is fine within +45 ms [S35].
- **Haptic onset** on the same frame as the visual event (tactile tolerates the least delay [S36]).
- **Haptic vocabulary (gamepad):**

| Event | Pattern |
|---|---|
| Mark past | one 40 ms pulse, weak motor 0.3 |
| Mark future | two 25 ms pulses 40 ms apart, weak motor 0.3 |
| Transfer | continuous, the §4 curve |
| Lifeline event crossed | 60 ms, strong motor 0.35 |
| Auto-stop | two 80 ms pulses, strong motor 0.5 |
| Door freed or remittance | 120 ms, strong motor 0.6 |

  Use `Input.start_joy_vibration(device, weak, strong, duration)`. Every haptic has a matching sound and visual.

- **Sound design per channel:** the past side plays that object's sound reversed; the future side plays it fast-forwarded (10-time-exchange §5). Spatialise both at the objects. Both start on the same audio mix block. The tool hum is non-spatial and follows §4. Muffle room ambience in dead zones (low-pass), but leave transfer sounds unmuffled, so the only "live" sound in a dead room is the time moving.

---

## 9. 접근성 · Accessibility and colour signalling

**CVD check [derived from S38, Machado et al. 2009 matrices, severity 1.0, CIE L\*a\*b\* ΔE76].**

| Pair | Normal | Protan | Deutan | Tritan | Comment |
|---|---|---|---|---|---|
| Past `#67BAFF` vs. future `#FFA659` | ΔE 99, L* 73.0 / 75.6 | ΔE 87 | ΔE 100 | ΔE 85 | Hue survives every simulation; **lightness is almost identical** (luminance ratio 1.06–1.25) |
| Brass `#C79755` vs. future | ΔE 21.5 | **11.9** | 16.5 | 14.4 | Brass can read as "future" for protan players |
| Mint `#52F2DC` vs. past | ΔE 59 | 44 | 42 | **19.6** | Remittance mint can read as "past" for tritan players |
| Past / future on 재 `#A2B3B9` | contrast ratio 1.04 / 1.12 | | | | Never put past/future text on ash grey |
| Past / future on 먹 `#08171D` | 8.7 / 9.4 : 1 | | | | Fine |

Simulation does not replace testing with colour-blind players (XAG 103 says so explicitly [S23]).

**Actions [proposal]:**
- Keep the ◀/▶ glyphs plus inward/outward arrow patterns on *every* past/future cue, including the emitter flashes and beam ends (GAG Basic: no essential information by a fixed colour alone [S24]; XAG 103 [S23]). Add direction of motion: past particles leave the object, future particles enter it.
- **Decision:** separate the pair in lightness, e.g. past `#3F8FE8` / future `#FFB870`. That gives ΔL* 21.5 in normal vision and ≥ 14 in every simulation, and still about 5.5:1 on 먹 (5.48:1 for the darker blue, 10.7:1 for the orange) [derived; recomputed in verification].
- In the HUD, don't use brass next to a future cue; pair remittance mint with the stamp glyph.
- **Holds** (GAG Intermediate "Avoid / provide alternatives to requiring buttons to be held down"; XAG 107: avoid long holds, offer toggles; The Long Dark's press-instead-of-hold option [S23, S24]):
  - "Transfer: Hold / Toggle" option. In toggle mode, F starts and F stops, and the §4 ramp is unchanged.
  - "Reset: Hold / Double-press" option for R.
- **Motion:** sliders for camera motion (bob plus shake) and tool sway; FOV slider; no mouse smoothing (GAG; XAG 117 [S23, S24]).
- **Haptics:** on/off plus intensity (XAG 110).
- **Subtitles** for the PA announcements, at least 22 px (20-ui §1). Add a visual caption for the reversed / fast-forward sounds, because the direction of time is otherwise only audible on the object.
- **Target acquisition:** a "port lock" like an area cursor. Of the ports within 3° of the crosshair, highlight the nearest. Hysteresis: switch only when another port is 30% closer. Area-cursor and magnetism aim assists did well in FPS tests [S40], and the bubble cursor beat plain point cursors [S41]. There is no competition here, so the assist can be generous.

---

## 10. 쥬스 목록 · Juice ranked by impact / cost

Cost assumes the 4500U budget: glow is already paid for (+1.4 ms, repo `rendering.md`). Each new effect must fit in about 0.5 ms GPU.

| # | Juice | Impact | Cost | Notes |
|---|---|---|---|---|
| 1 | Same-frame acknowledgement for every input (sound, stamp, emitter light) | very high | trivial | §3 |
| 2 | Transfer envelope: valve click, hum spin-up, beam curve V(t), release thunk | very high | low | §4 |
| 3 | Reversed / fast-forwarded object sounds, spatialised and starting together | very high | low GPU, medium content | the signature sound of the law |
| 4 | Colour flowing over the object surface from port to beam (chroma front, already in `rendering.md`) | very high | medium (planned) | the signature image |
| 5 | Ghost preview (잔상) before pressing: dithered at 35% opacity, object's own colours | high | medium | predictability [S3]; puzzle test 1 in 13-puzzle |
| 6 | T-01 needle with VU ballistics, liquid in the glass tubes, valve wheel | high | medium (one model) | metaphor; the twin of the HUD [S28] |
| 7 | Success-dependent payoff on `clear_door`: 100 ms hold on the needle, stamp sound, door latch clack, trauma 0.5 | high | low | [S13] |
| 8 | Lifeline event detent (tick, 60 ms pulse, marker notch flash) | high | low | puzzle G8 |
| 9 | Tool kicks (mark, start, stop, auto-stop) | medium | low | viewmodel only |
| 10 | Dust in the beam's path parts and re-freezes after the beam passes | medium | low–medium (GPUParticles; reuse the frozen dust) | shows the room is still dead |
| 11 | Remittance sequence (1.6 s) | high, but only from 제4교육실 | medium–high | the only full-screen juice (20-ui §6) |
| 12 | Gamepad haptics vocabulary | medium (gamepad users only) | low | §8 |
| 13 | Micro shake on payoffs | low–medium | trivial | slider |
| 14 | FOV narrowing while held | low | trivial | **skip**: discomfort risk; Nesky warns, for third-person cameras, that changing FOV independently of distance and pitch makes objects appear to pulse (#16) [S43] |
| 15 | Chromatic aberration, motion blur, coloured sparks, flash frames | negative | GPU and accessibility cost | **do not add** (breaks P20, XAG 117) |

---

## Checklist for 시간 관리국

1. Click-to-photon for a left/right mark is ≤ 50 ms median over 20 trials (240 fps camera), measured in `edu_01` on the 4500U.
2. Pressing F produces sound and visible tool motion on the first rendered frame after the press, verified frame by frame in a capture.
3. Releasing F freezes the numbers, lifeline markers and object appearance on the same tick as the ledger. Automated test: the displayed value equals `ledger` on every frame.
4. All beam particles land no later than 200 ms after release, at every distance up to 12 m.
5. Beam brightness follows V = 1 − (1 − I)², hum pitch rises 7 semitones over 0.4 s, and both are driven by rate, never by amount moved (a unit test reads the curves).
6. The T-01 needle meets the VU spec: 99% within 0.30 ± 0.03 s, overshoot between 1% and 1.5% (scripted step test).
7. The full `edu_01` transfer (2 days at 12 h/s) takes 4.2 ± 0.05 s of holding.
8. A 1-frame tap of F in `edu_01` moves less than 1 min of age; a 0.2 s tap moves less than 40 min.
9. Every lifeline event crossed during a transfer gives a sound tick plus a visual notch flash (plus a pulse on gamepad).
10. Auto-stop (empty or full) plays a sound different from manual release, flashes the lifeline end-cap, and shows a text reason.
11. Camera bob defaults to 0. The tool's walk bob stays within ±4 mm vertical, ±12 mm lateral, ±0.6° roll, ±0.4° pitch at walk speed, and drops to 30% while F is held.
12. The reticle stays at screen centre and never moves with tool sway, bob or kicks.
13. `Camera3D.fov` is set explicitly (default 62° vertical ≈ 94° horizontal). The settings slider shows horizontal degrees and covers 86–112°.
14. Screen shake is rotation-only, below 1.5° at trauma 1, fired only by `clear_door`-type payoffs and remittance, and scaled by the camera-motion slider (0% = none).
15. No motion blur, chromatic aberration or FOV pulses ship in the vertical slice.
16. No juice element adds blue, orange or any other hue outside registered objects and the HUD. A screenshot audit of `edu_01-transfer` finds colour only on the cabinet, the cake, the beam (object hues) and the HUD.
17. Every past/future cue carries ◀/▶ or an arrow pattern, and the HUD is still fully readable when a greyscale filter is applied to the whole frame.
18. Past/future HUD text is never placed on 재 `#A2B3B9` or on paper `#F5F4E9`; only on 먹 panels (≥ 5.4:1; the current pair measures 8.7:1 and 9.4:1).
19. Settings include: Transfer Hold/Toggle, Reset Hold/Double-press, camera motion 0–100%, tool sway 0–100%, FOV, haptics on/off and intensity, subtitle size up to 1.5×.
20. Target card: in 120 ms, out 90 ms after a 150 ms grace period. The bottom meter: in 200 ms, out 150 ms. No UI animation except the needle overshoots.
21. The R ring never appears for presses under 150 ms and completes at exactly 1.0 s.
22. Port lock: a port within 3° of the crosshair gets selected; with two ports 1° apart the highlight does not flicker while the crosshair sweeps slowly between them (hysteresis test).
23. Measured audio onset falls between −30 ms and +50 ms of visual onset for the mark, F press and release events.
24. Gamepad: every haptic event also has a sound and a visual. Turning haptics off loses no information.
25. Total GPU cost of all transfer juice (beam, particles, needle, tubes) is ≤ 0.5 ms at 1280×720 on the 4500U (GPU profiler capture during a transfer vs. idle).
26. Playtest: at least 4 of 5 first-time players can say which object lost time and which gained it after their first transfer in `edu_01`, without being prompted.

---

## Sources

Primary unless marked. "Not opened" means I relied on an abstract, a summary or a citing paper.

- [S1] Steve Swink, *Game Feel: A Game Designer's Guide to Virtual Sensation*, Morgan Kaufmann, 2008 (©2009). **Book not opened**; definition as quoted in Wikipedia, "Game feel" (secondary): https://en.wikipedia.org/wiki/Game_feel
- [S2] Steve Swink, "Game Feel: The Secret Ingredient," Gamasutra / Game Developer, 23 Nov 2007. https://www.gamedeveloper.com/design/game-feel-the-secret-ingredient
- [S3] Steve Swink, "Principles of Virtual Sensation," Gamasutra / Game Developer, 14 Nov 2006. https://www.gamedeveloper.com/design/principles-of-virtual-sensation
- [S4] Martin Pichlmair & Mads Johansen, "Designing Game Feel: A Survey," *IEEE Transactions on Games* 14(2), 2022 (DOI 10.1109/TG.2021.3072241); preprint arXiv:2011.09201 (read). https://arxiv.org/abs/2011.09201
- [S5] Martin Jonasson & Petri Purho, "Juice It or Lose It," GDC Europe 2012. https://gdcvault.com/play/1016487/Juice-It-or-Lose ; summary: Game Developer, 23 Aug 2013 (secondary). https://gamedeveloper.com/design/video-is-your-game-juicy-enough- (**video not watched**)
- [S6] Jan Willem Nijman, "The Art of Screenshake," 2013. Game Developer (Alex Wawro, 2 Jan 2014) places it at the Control Conference, Amsterdam, Nov 2013; other sources label it INDIGO Classes. https://gamedeveloper.com/design/vlambeer-co-founder-shares-advice-on-building-better-action-games (**video not watched**)
- [S7] Squirrel Eiserloh, "Math for Game Programmers: Juicing Your Cameras With Math," GDC 2016. https://gdcvault.com/play/1023146/Math-for-Game-Programmers-Juicing (**talk not watched**); parameters via the Bevy engine example that credits the talk (secondary): https://docs.rs/bevy/0.17.3/src/2d_screen_shake/2d_screen_shake.rs.html
- [S8] Kieran Hicks, Kathrin Gerling, Patrick Dickinson, Vero Vanden Abeele, "Juicy Game Design: Understanding the Impact of Visual Embellishments on Player Experience," CHI PLAY 2019, 185–197. https://doi.org/10.1145/3311350.3347171 (**full text returned 403; abstract only**)
- [S9] Kieran Hicks, Patrick Dickinson, Jussi Holopainen, Kathrin Gerling, "Good Game Feel: An Empirically Grounded Framework for Juicy Design," DiGRA 2018 (**not opened**; cited via S10).
- [S10] Kieran Hicks, Katja Rogers, Kathrin Gerling, Lennart E. Nacke, "Juicy Audio: Audio Designers' Conceptualization of the Term in Video Games," *Proc. ACM HCI* 8 (CHI PLAY), Art. 319, 2024. https://doi.org/10.1145/3677084 (read; its related work summarises Juul & Begy, Kao 2020 and Hicks CoG 2019)
- [S11] Jesper Juul & Jason Scott Begy, "Good Feedback for Bad Players? A Preliminary Study of 'Juicy' Interface Feedback," FDG/DiGRA 2016. https://adk.elsevierpure.com/en/publications/good-feedback-for-bad-players-a-preliminary-study-of-juicy-interf (abstract only; a peer-reviewed poster. The page returned 403 during verification, so the abstract was re-read through a search listing)
- [S12] Dominic Kao, "The effects of juiciness in an action RPG," *Entertainment Computing* 34:100359, 2020. https://doi.org/10.1016/j.entcom.2020.100359 (**not opened**; N = 3,018 and the four conditions confirmed from the abstract listing, findings via S4 and S10)
- [S13] Dominic Kao, Nick Ballou, Kathrin Gerling, Heiko Breitsohl, Sebastian Deterding, "How does juicy game feedback motivate? Testing curiosity, competence, and effectance," CHI 2024. https://spiral.imperial.ac.uk/entities/publication/253c32f5-d124-4a23-88b5-9aaaf114608d (abstract read)
- [S14] Tanay Singhal & Oliver Schneider, "Juicy Haptic Design: Vibrotactile Embellishments Can Improve Player Experience in Games," CHI 2021. https://uwaterloo.ca/haptic-experience-lab/projects/juicy-haptic-design-vibrotactile-embellishments-can-improve (abstract and project page only)
- [S15] Mark Claypool & Kajal Claypool, "On Latency and Player Actions in Online Games," WPI-CS-TR-06-13, 2006 (also *CACM* 49(11), 2006). https://ftp.cs.wpi.edu/pub/techreports/pdf/06-13.pdf (read)
- [S16] I. Scott MacKenzie & Colin Ware, "Lag as a Determinant of Human Performance in Interactive Systems," INTERCHI 1993, 488–493. https://www.yorku.ca/mack/CHI93b.html (read)
- [S17] Kjetil Raaen, Ragnhild Eg, Carsten Griwodz, "Can gamers detect cloud delay?," IEEE NetGames 2014. https://cms.simula.no/sites/default/files/publications/files/paper_5.pdf (read)
- [S18] Josef Spjut, Ben Boudaoud, Joohwan Kim, "A Case Study of First Person Aiming at Low Latency for Esports," CHI 2021 Workshop. https://arxiv.org/abs/2105.10498 (read)
- [S19] Jakob Nielsen, "Response Times: The 3 Important Limits," NN/g, 1993. https://www.nngroup.com/articles/response-times-3-important-limits/
- [S20] Godot Engine docs: "Fixing jitter, stutter and input lag," https://docs.godotengine.org/en/stable/tutorials/rendering/jitter_stutter.html ; Camera3D class reference, https://docs.godotengine.org/en/stable/classes/class_camera3d.html ; ProjectSettings `audio/driver/output_latency` (via search of the 4.0/4.3 reference) and issue #38215, https://github.com/godotengine/godot/issues/38215 (issue not opened)
- [S21] Valve, Source SDK 2013 source: `src/game/shared/baseviewmodel_shared.cpp` (`CalcViewModelLag`) and `src/game/shared/hl2/basehlcombatweapon_shared.cpp` (`CalcViewmodelBob`, `AddViewmodelBob`). https://github.com/ValveSoftware/source-sdk-2013 (read)
- [S22] Thomas A. Stoffregen, Elise Faugloire, Ken Yoshida, Moira B. Flanagan, Omar Merhi, "Motion sickness and postural sway in console video games," *Human Factors* 50(2):322–331, 2008, abstract via PubMed. https://doi.org/10.1518/001872008X250755
- [S23] Microsoft, Xbox Accessibility Guidelines: XAG 103 (additional channels), XAG 107 (input), XAG 110 (haptics), XAG 117 (visual distractions and motion). https://learn.microsoft.com/en-us/gaming/accessibility/xbox-accessibility-guidelines/117 (and /103, /107, /110) (read; as of December 2026 these Microsoft Learn pages are marked as an archive and point to docs.xbox.com for the current copy)
- [S24] Game Accessibility Guidelines, full list. https://gameaccessibilityguidelines.com/full-list/ (read)
- [S25] Erik Fagerholt & Magnus Lorentzon, "Beyond the HUD: User Interfaces for Increased Player Immersion in FPS Games," MSc thesis, Chalmers, 2009. https://publications.lib.chalmers.se/records/fulltext/111921.pdf (**not opened**; via citing papers)
- [S26] Ioanna Iacovides, Anna L. Cox, Richard Kennedy, Paul Cairns, Charlene Jennett, "Removing the HUD: The Impact of Non-Diegetic Game Elements and Expertise on Player Involvement," CHI PLAY 2015, 13–22. https://doi.org/10.1145/2793107.2793120 (**PDF returned 403; abstract only**)
- [S27] Margaree Peacocke, Robert J. Teather, Jacques Carette, I. Scott MacKenzie, "Evaluating the Effectiveness of HUDs and Diegetic Ammo Displays in First-Person Shooter Games," IEEE GEM 2015. https://doi.org/10.1109/GEM.2015.7377211 (abstract via search)
- [S28] Margaree Peacocke, Robert J. Teather, Jacques Carette, I. Scott MacKenzie, Victoria McArthur, "An Empirical Comparison of First-Person Shooter Information Displays: HUDs, Diegetic Displays, and Spatial Representations," *Entertainment Computing* 26:41–58, 2018. https://www.yorku.ca/mack/ec2018.html (read)
- [S29] Dino Ignacio, "Crafting Destruction: The Evolution of the Dead Space User Interface," GDC 2013; summary: https://gamedeveloper.com/design/video-designing-i-dead-space-i-s-immersive-user-interface (**talk not watched**)
- [S30] Chris Wallace, MCV/DEVELOP, 13 Aug 2020, interview with Jon Bloch (4A Games) on ten years of Metro 2033. https://www.mcvuk.com/business-news/its-a-story-set-in-eastern-europe-told-by-eastern-europeans-that-doesnt-speak-to-international-politics-but-to-who-we-are-as-a-species-celebrating-10-years-of/ (read)
- [S31] Bay-Wei Chang & David Ungar, "Animation: From Cartoons to the User Interface," UIST 1993, 45–55. https://bibliography.selflanguage.org/_static/animation.pdf (read)
- [S32] Google Material Design: M1 "Duration & easing," https://m1.material.io/motion/duration-easing.html ; M3 tokens in material-components-android `docs/theming/Motion.md`, https://github.com/material-components/material-components-android/blob/master/docs/theming/Motion.md (read)
- [S33] Page Laubheimer, "Executing UX Animations: Duration and Motion Characteristics," NN/g, 9 Feb 2020. https://www.nngroup.com/articles/animation-duration/ (read)
- [S34] Chris Harrison, Zhiquan Yeo, Scott E. Hudson, "Faster Progress Bars: Manipulating Perceived Duration with Visual Augmentations," CHI 2010, 1545–1548. https://chrisharrison.net/projects/progressbars2/ProgressBarsHarrison.pdf (read)
- [S35] ITU-R Recommendation BT.1359-1, "Relative timing of sound and vision for broadcasting," 1998. https://www.itu.int/dms_pubrec/itu-r/rec/bt/R-REC-BT.1359-1-199811-I!!PDF-E.pdf (**PDF not opened**; figures via search snippet and citing papers; the same figures were matched against the recommendation text during verification)
- [S36] Topi Kaaresoja, *Latency guidelines for touchscreen virtual button feedback*, PhD thesis, University of Glasgow, 2016. https://theses.gla.ac.uk/7075 (abstract read); related: Kaaresoja, Brewster & Lantz, *ACM TAP* 11(2), 2014 (**not opened**)
- [S37] Jean Vroomen & Mirjam Keetels, "Perception of intersensory synchrony: a tutorial review," *Attention, Perception & Psychophysics* 72(4):871–884, 2010, abstract via PubMed. https://doi.org/10.3758/APP.72.4.871
- [S38] Gustavo M. Machado, Manuel M. Oliveira, Leandro A. F. Fernandes, "A Physiologically-based Model for Simulation of Color Vision Deficiency," *IEEE TVCG* 15(6):1291–1298, 2009. https://www.inf.ufrgs.br/~oliveira/pubs_files/CVD_Simulation/CVD_Simulation.html (matrices read; simulation run by me)
- [S39] Bryce E. Lobdell & Jont B. Allen, "A model of the VU (volume-unit) meter, with speech applications," *JASA* 121(1), 2007 (quotes the ASA 1954 standard). https://jontalle.web.engr.illinois.edu/Public/Allen-pdf/LobdellAllen07.pdf (read)
- [S40] Rodrigo Vicencio-Moreira, Regan L. Mandryk, Carl Gutwin, Scott Bateman, "The Effectiveness (or Lack Thereof) of Aim-Assist Techniques in First-Person Shooter Games," CHI 2014, 937–946. https://doi.org/10.1145/2556288.2557308 (abstract only)
- [S41] Tovi Grossman & Ravin Balakrishnan, "The Bubble Cursor: Enhancing Target Acquisition by Dynamic Resizing of the Cursor's Activation Area," CHI 2005, 281–290. https://doi.org/10.1145/1054972.1055012 (abstract only)
- [S42] Ryan Duffin, "Animation Bootcamp: Giving Purpose to First-Person Animation," GDC 2013, https://gdcvault.com/play/1017633 ; Matthew Boehm, "Animation Bootcamp: The First Person Animation of 'Overwatch'," GDC 2017, https://www.gdcvault.com/play/1024319/ (**talks not watched**; session pages and a Game Developer summary only)
- [S43] John Nesky, "50 Game Camera Mistakes," GDC 2014, https://gdcvault.com/play/1020460/50-Camera ; Russian translation of part 1 (secondary): https://habr.com/en/post/272401

---

## Verification notes

Fact check of this report, 22 December 2026. 36 of the 43 numbered sources were opened or re-opened: full text for S4, S10, S15, S17, S18, S31, S34 and S39; page or source-file text for S2, S3, S5 (summary), S6 (summary), S7 (Bevy example), S14, S16, S20, S21 (the bob file only), S23, S24, S28, S29 (summary), S30, S32, S33, S42 (session pages only) and S43 (translation); abstracts or listings for S8, S11, S12, S13, S22, S26, S35, S36, S37 and S40. Every [derived] figure was recomputed independently.

**Confirmed as written:** Kao et al. 2024 (pre-registered, N = 1,699, success dependence raised and amplification lowered all three motives, with the agency explanation offered by the authors as a possibility); Kao 2020 (N = 3,018, four conditions); the Hicks et al. 2019 CHI PLAY abstract and Hicks et al. 2024 (twelve designers); Claypool (100 / 500 / 1,000 ms, about 35% at 100 ms); MacKenzie & Ware (all eight figures); Raaen et al. (51–90, 26–40, 97–182 ms); Spjut et al. (1.348 vs. 1.530 s, 8 users); the Source SDK bob constants and multipliers; Stoffregen (40 students, 50 min, 42–56%); XAG 103, 107, 110 and 117 including the named example games; the Game Accessibility Guidelines items; Godot's FOV and input-lag documentation; Material M1 and M3 values and the quoted sentence; Chang & Ungar; ITU-R BT.1359-1; Kaaresoja; the VU-meter standard; the Bevy shake constants; the Dead Space and Nijman summaries; the Jonasson quote.

**Derived numbers recomputed and confirmed:** 75° vertical = 107.5° horizontal and 62° = 93.8° at 16:9 (77.4° at 4:3); slider range 85.6–112.3°; ramp amounts (0.035%, 1.25%, 20%); beam and pitch curve values; 15 s and 36 min taps and the 4.2 s full hold in `edu_01`; 48 min and 0.42 yr per tick; HL2 bob at walk speed (about 0.4–0.5°, about 1.4 cm); every ΔE, L* and contrast ratio in the colour table, using the Machado et al. severity-1.0 matrices.

**Corrected:**
1. T-01 needle. "Peaks at about 0.40 s, overshoot ≤ 1.5%" is the step response of the proposed meter. Driven by the 0.4 s ramp, the same meter trails the rate by about 0.12 s and peaks near 0.72 s with about 0.6% overshoot. The claim that the peak "lines up with the ramp" was removed and the row rewritten. Checklist item 6 (a step test) is unaffected.
2. Pichlmair & Johansen. The sentence that they "warn that juice can hide what matters mechanically" could not be found in the preprint and was replaced with what the survey does say.
3. Peacocke et al. 2018. "76% of players escaped" is 76% of trials; "42% not finished" is 42% of trials. "Recommend redundant displays" was too strong: they say the combination may be worthwhile, and they explicitly do not endorse using diegetic displays wherever possible. That caveat was added to the short version and to §6, because the report leans on this paper to support the on-tool tubes.
4. Harrison et al. 2010. "5 s felt like 5.61 s" had the direction ambiguous; a 5.61 s ribbed bar matched a plain 5 s bar. Reworded.
5. Singhal & Schneider 2021. Enjoyability and player-experience gains are confirmed; "appeal, immersion" could not be confirmed from the page read, and "sync haptics with visuals" is a design principle, not a result. Reworded.
6. Juul & Begy 2016. The result is confirmed from the abstract, but it is a preliminary poster, and [S10] summarises it differently. Both points are now in the table.
7. Metro. Realism is the stated pillar; physicalised HUD information is an example of it. Reworded.
8. NN/g. The article's outer range is 100–500 ms, narrowing to 100–400 ms in most cases. Reworded.
9. Stoffregen. The abstract reports head and torso motion differing between sick and well participants before symptoms. Reworded, and the short version now says the study does not isolate bob or FOV.
10. Nesky #16 concerns third-person cameras (FOV, distance and pitch changing independently). Context added.
11. The proposed darker blue `#3F8FE8` measures 5.48:1 on 먹, not "≥ 5.5:1". The text and checklist item 18 were adjusted.
12. Hicks et al. 2019. The table row for the CoG paper mixed two studies. The gamification comparison is the CoG paper; the action / arcade / FPS result with meaning and curiosity belongs, by its content, to the CHI PLAY paper [S8]. Both rows were rewritten, and the note about [S10]'s swapped citation numbers was added.

**Removed:** no source was fabricated and none was removed. One unsupported claim (item 2) and one unsupported derivation (the needle peak lining up with the ramp, item 1) were taken out.

**Still unverified or weak:**
- Swink's book [S1] (quoted through Wikipedia; the same definition is quoted in [S4]), Hicks et al. DiGRA 2018 [S9], Nielsen [S19], Fagerholt & Lorentzon [S25], Peacocke et al. 2015 [S27] and Grossman & Balakrishnan [S41] were not opened in this check. For the two animation talks [S42] only the session pages were opened (titles, speakers and years are right); what the talks say is unverified.
- The viewmodel-lag constants (catch-up speed 5, maximum lag 1.5) are in a second Source SDK file that this check did not open.
- What Iacovides et al. say about Fagerholt & Lorentzon (marked in §6).
- The 23 ms audio latency figure from a Godot issue (marked in §8).
- Juice studies used action, arcade and shooter games. Every application to a slow first-person puzzle game is an inference, as §2 already says.
- Claypool's thresholds are from networked competitive play; Kaaresoja's from touchscreen buttons; ITU-R BT.1359 from broadcast television. They bound the targets in §3 and §8 but were not measured for mouse-and-keyboard games.
- All timing tables in §3–§8 and §10, the haptic vocabulary, the port-lock numbers and the colour change are marked [proposal] and remain proposals. No cited source supplies those exact values.

The checklist keeps its 26 items; only item 18 changed (contrast figure).
