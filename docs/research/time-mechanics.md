# 시간 관리국 · 시간 조작과 교환 메커닉 연구 (key: `time-mechanics`)

Prepared 2026-12-21 for the vertical slice (edu_01 to the first B2 zone). Repo docs read (read-only): `story/00-04`, `design/10, 11, 12, 13, 20, 30`, `art/style-bible.md`, `DECISIONS.md`. Source tags like [4] point to the numbered list at the end. Evidence labels: **P** = primary developer statement, talk or postmortem; **R** = peer-reviewed or academic; **C** = critic review or analysis (secondary); **T** = tertiary (Wikipedia, wikis). Perception findings are controlled lab studies, but they reach games only by analogy.

---

## 0. 요약 · Ten findings that matter most

1. **Colour alone will not carry direction** (an inference by analogy from lab search and change-detection tasks). Hue and motion direction are each preattentive, but feature *conjunctions* need slow serial search [35], and gradual changes can go unnoticed [40]. Show direction with **moving things**: particle flow, a colour "drain front" crossing the surface, lifeline markers moving apart. Blue and orange only label the roles.
2. **Reversed sound is a cheap, strong signal** (a design inference). Listeners are highly sensitive to temporal asymmetry: short ramped envelopes and their time-reversed (damped) versions sound clearly different [36], and rising loudness is overestimated [37]. Those studies used brief synthetic envelopes and tones, not reversed recordings of objects, so the step to our sounds is an analogy. Braid picked music that sounds interesting backwards [3]. Quantum Break ran a second audio set for frozen time and drove its visuals from the audio [6].
3. **Left = past, right = future** is supported for left-to-right readers (Spanish and English speakers; Hebrew readers showed the reverse) [33][34], which backs P14 and the HUD lifelines. Korean readers are not covered by these two studies, so playtest it.
4. **Exceptions to a visual code are expensive.** Braid's green glow made immune objects readable, and Blow admits a late key that broke the rule was very hard to work out [1]. Our rule (colour = registered) gets **zero exceptions**.
5. **Show the price before payment.** Into the Breach's telegraphs [49], The Entropy Centre's rewind preview [26] and Timelie's scrubbing [13] all show the outcome before commit. Our 잔상 (ghost) must appear on **both** targets.
6. **Rewind beats restart** (developer and reviewer opinion; no controlled study was found). Sands of Time was built around rewind to avoid constant restarts [4]. Viewfinder replaced a restart-only build with rewind [23], and one Kotaku reviewer says Forza 3's rewind was instrumental in learning to drive properly [50]. Keep Q and R free, instant and animated.
7. **Waiting kills time puzzles**, according to critics (Talos recorders [11][12]; Sexy Brutale wardrobes and Twelve Minutes' repetition [17][18], review snippets only). Keep the 3–8 s transfer cap in 04 §4.
8. **Determinism is readability.** Chronotron players complained when replays drifted [14] (one game; a review and its comment thread). The integer ledger and "look = f(age)" (P32) are design features, not just engineering.
9. **Our niche has neighbours** that age, renew or rewind single objects (Singularity [24], The Entropy Centre [26]). Among the titles surveyed here, none couples two objects under conservation (a survey cannot prove a negative; unverified). Pitch: *every repair is paid for by something you can see.*
10. **Cost must persist.** Reviewers were divided on Life is Strange's ending, and several said the finale made earlier choices feel irrelevant [10]. Payment and grey rooms must never be quietly refunded.

---

## 1. Where 시간 관리국 sits in the design space

**Taxonomy.** knexator's catalogue of time-travel genres (practitioner, **C**) lists 13 models, among them Glorified Undo, Record Clones, Past and Future, Tenet and Slow Down Time [32]. Our game is none of these exactly. The closest fit is *object-local time*: every registered object has its own lifeline, and there is no global timeline to travel along. That is why players can never meet a paradox. Keep it that way.

**Temporal frames.** Zagal & Mateas define a *temporal frame* as a set of events plus the temporality induced by the relations between them, and use frames to analyse "temporal anomalies" and time manipulation as gameplay (**R**, abstract only) [29]. Our game already has five frames, and each needs exactly **one UI home**:

| Frame | What flows | Its one UI home |
| --- | --- | --- |
| Real time | player's wall clock | none |
| Personal ration (사원증) | 1 s per s, always | badge, top right `반납 17:52` |
| Object lifelines | only during transfer | T-01 meter (bottom), target tag |
| Room ledger | constant (Σ = 0) | ceiling relay (중계기) counter |
| Facility reservoir | drains daily | lobby board `소진까지 06:14:45` |

Achron, billed as a meta-time strategy game, makes players reason about two time axes at once. Reviewers reportedly call the learning curve steep, though its timeline UI helped [15] (review snippets only; the fact check could not confirm them, unverified). **Rule for us:** until Act 3 (G15/G16), no decision combines two frames.

**Kinds of temporal agency.** Kuduva Gopinath & Holopainen (DiGRA 2025, **R**, analytical) sort time games into Adaptive, Strategic, Ethical and Reflective *Timeplay* [25]. Our Act 1 is *Strategic* (time as a resource: they place The Entropy Centre and Superhot here). Act 2 adds *Ethical* (other people's savings, as in Twelve Minutes). The ending is *Reflective*. The paper's table describes Sands of Time as making failure "reversible and non-punitive". That is what our Q and R should feel like.

---

## 2. Case notes (what each teaches, what confused players, what it means for us)

**Braid (Number None, 2008).** Rewind is unlimited and works even after death [3]. World 3's green-glow objects ignore rewind, so a switch stays flipped even when time is rewound to before it was flipped [3]. Blow says a complete answer meant checking a rule against everything in the game world: "I care about completeness a lot" [1]. In World 4 he made keys exempt from rewinding, marked them green like other immune objects, then placed a late non-exempt key that he admits is very hard for players to work out [1]. He chose music that sounds different and interesting played in reverse [3]. Blow's GDC 2010 rewind talk exists, but I could not watch it [2].
→ *For us:* (a) Build a **completeness matrix**: 7 object classes (10 §4) × 20 grammars (13). Every cell is either used or deliberately ruled out. (b) The colour rule gets no silent exceptions. If a rule ever changes, show the cause on screen (for example, a brass port being installed in front of the player). (c) Record each object's sound so it still reads when reversed: transients plus a tail, not stationary hums.

**Prince of Persia: The Sands of Time (Ubisoft, 2003).** "The rewind came first, very early" (Mechner) [4]. The rewind was an answer to frequent die-and-restart, and the article reports level designer Jean-Christophe Guyot saying that acrobatics in 3D could be difficult and that the rewind eased the frustration [4]. Each rewind costs a sand tank [5] (review snippet only).
→ *For us:* Do not add a rewind currency. The world already has one (age). A second "undo meter" would compete with it and blur the economy. Q and R stay free.

**Quantum Break (Remedy, 2016).** Audio lead Lapington wanted the time state recognisable by sound alone. Normal and "stutter" audio sets ran side by side, a granular plug-in was built, and the audio's RMS drove the environment distortion: "Driving visual effects from audio forms the cornerstone of the game's Stutters" [6]. Some objects freeze and others loop, and the world's colour and tone change to make the space feel hostile [7].
→ *For us:* **One envelope** (the current rate, 0–1) drives audio, beam pulse and colour-drain shader, so they cannot drift apart. Dead zones get their own low-passed audio set (00 §7).

**Life is Strange (Dontnod, 2015).** Rewind is shown as photographic double exposure, and going too far back burns the film [8]. Items survive a rewind [9]. Rewind is limited to the current scene, so long-term consequences stay fixed (PC Gamer review) [10]. Reviewers were divided on the ending, and several (Kotaku, Destructoid and GameSpot, per search summaries) said the finale made earlier choices feel irrelevant [10]. The claim that critics split on whether rewind cheapens choice could not be confirmed (unverified).
→ *For us:* Show the **limit** in our own materials: the glass tube runs dry or overflows, and a paper stamp gives the reason. No sci-fi error tone. Long-term costs (payment, grey rooms, 038's pot) are never refunded.

**The Talos Principle (Croteam, 2014), time recorder.** Critic Joel Goodwin calls the recorder puzzles the most disliked: experiments cost real waiting, and "the frustration quickly accumulates" [11]. Clone puzzles also force padded timing, collapse when an early mistake breaks everything built on it, and leave no time to think; he cites Induction's fast-forward as the fix for the waiting, though not for cascading mistakes [12]. He still finds solving them very satisfying [11].
→ *For us:* No record-a-clone mechanic in the slice. If self-rewind (G15) ever looks like it, include a fast-forward.

**Timelie (Urnique, 2020).** Players scrub a timeline back and forth like a video. Moving forward shows where the current course leads, and moving back undoes it [13].
→ *For us:* This supports **ghost scrubbing**: the mouse wheel moves the 잔상 along the lifeline before F is pressed (decision D2).

**Chronotron (Scarybug, 2008).** Players complained when past selves did not repeat exactly, for example missing a jump they had made before. The developer, replying in the review's comments, attributed it to the framerate dropping too low [14].
→ *For us:* State must depend only on `age`, never on frame timing or physics. Keep ADR 0010's exact totals, and test that Q after a transfer gives bit-identical ages.

**The Sexy Brutale (2017) and Twelve Minutes (2021).** Griffiths describes Sexy Brutale's day as "This total choreography of every single moment" [16]. Reviews praise its timeline map and criticise waiting in wardrobes [17]. Twelve Minutes reviews criticise repetition, obtuse solutions and a slow skip [18] (snippets).
→ *For us:* Frozen dead zones mean no waiting at all; say so in the showcase. R must always be faster than redoing steps by hand.

**Outer Wilds (Mobius, 2019).** The 22-minute loop makes knowledge "the only real thing of value in this world" (Beachum) [19]. A music cue ("End Times") warns that the loop is about to end, and the sun visibly changes [20] (review snippet).
→ *For us:* From Act 2, warn about the approaching 반납 time with sound (a distant announcement and a filtered bell), not a countdown on screen. Progress lives in knowledge and memos (11, 어제의 메모), which fits.

**Return of the Obra Dinn (Pope, 2018).** The pocket watch plays the sounds of the last seconds before a death, then lets the player explore that moment frozen in place [21]. Fates are confirmed three at a time "to deter guesswork" (the last few in pairs) [21]. Pope first wanted a die-and-rewind mechanic and switched to frozen moments for technical reasons [21].
→ *For us:* A dead zone **is** a frozen tableau. Stage each one so the frozen scene tells the player where the time is: half-poured coffee, a toppled cabinet. In Act 2 memory recovery, confirm deductions in batches.

**Superliminal (Pillow Castle, 2019) and Viewfinder (Sad Owl, 2023).** In Superliminal playtests, players found solutions that looked valid but that the game could not handle [22] (T, citing Gamasutra). Viewfinder's rewind replaced a restart-only button: "there was just a button to restart the level" [23]. Its programmer says rewind encourages players to try silly ideas [23].
→ *For us:* Judge by **resulting state** (13 §6 already says this). Accept every distribution of time that opens the door, including clock plus cake splits (30 §4).

**Singularity (Raven, 2010) and The Entropy Centre (Stubby, 2022), our nearest relatives.** Singularity's device aged and de-aged boxes to open gates (T). Its postmortem says a "time teleport" retry system was cut because every possibility could not be tested [24]. In The Entropy Centre a key previews where a cube goes when rewound, with about 38 s of rewind per object [26] (guide snippets).
→ *For us:* Differentiate on coupling and conservation, and keep scope narrow. The ledger invariant test is our defence against Singularity's testing problem.

**Equivalent exchange (Fullmetal Alchemist; Minecraft "Equivalent Exchange" mods).** Forum players argue the mod cannot be balanced without becoming "unequivalent", and its changelogs are full of exploit fixes [27] (anecdotal). A universal conversion rate turns everything into one currency and destroys scarcity.
→ *For us:* "No exchange rate; vessels set the scale" (04 §1, §4) is the protection. Keep free sinks (clocks) rare and small (10 §1).

**Tenet, Superhot, Into the Breach.** Secondary sources say Tenet codes forward time red and inverted time blue [28], which matches our blue = un-lived. Superhot moves time only when the player moves [25]. Into the Breach telegraphs every enemy action [49].
→ *For us:* The dead zone is Superhot's stillness at its limit; the ghost is our telegraph.

---

## 3. Cross-cutting findings

### 3.1 Making direction instantly readable: a layered code

| Layer | Evidence | Past (losing) | Future (gaining) |
| --- | --- | --- | --- |
| Hue (role label) | preattentive [35]; blue against orange is the pairing recommended for colour-blind viewers [48], but our two hex values are not Okabe–Ito palette colours and are untested (unverified; see checklist 4) | `#67BAFF` rings, sheath | `#FFA659` rings, sheath |
| Motion (direction) | motion direction is preattentive [35]; gradual change risks change blindness [40] | colour drains **inward** to the port as a visible front; particles leave the object | colour blooms **outward** from the port; particles enter |
| Space | mental timeline: past left, future right [33][34] | LMB; marker moves left; ◀ | RMB; marker moves right; ▶ |
| Sound | ramped/damped asymmetry is highly salient [36]; rising level is overestimated [37]; Shepard illusion [38] used by Nolan [39] | object's sound **reversed**, low-passed; descending glissando | object's sound **time-compressed**, brighter; ascending glissando |
| Number | 04 §2 | `−2일 04시간` | `+2일 04시간` (same magnitude) |
| Shape (CVD backup) | 20 §2 | ◀ + inward chevrons, dashed sheath | ▶ + outward chevrons, solid sheath |

Juicy feedback can raise ratings and lower performance at the same time (Juul & Begy, DiGRA/FDG 2016, a preliminary peer-reviewed poster, **R**, abstract only) [44]. Hicks et al. define visual embellishments as elements that support information already conveyed by other means, and report that they improved visual appeal but affected felt competence only in some conditions (CHI PLAY 2019, abstract only) [43]. Pichlmair & Johansen's survey frames juice as giving "clarity of feedback" about how important an event is [45]. **Implication:** keep the continuous flow calm and readable, and spend the "juice" on discrete events: designation, event crossings, limit stops and payment.

### 3.2 Communicating conservation and cost

Games show cost on a spectrum. Abstract currency: Sands of Time's sand tanks [5]. Narrative cost or limits: Life is Strange's scene limit [10]. No cost: Braid [3]. **In-world object cost: ours.** The last is the most legible, but only if the player sees three things before committing:

1. **What the payer becomes.** Ghost on the future target, at the amount that will flow.
2. **That nothing is created.** The T-01 glass tubes should be built as a **U-tube (communicating vessels)**, so one side drops exactly as much as the other rises. Every viewer already understands this physical image of conservation.
3. **That the room's total does not change.** A mechanical counter on the ceiling relay shows the room ledger total. It stays frozen during every transfer. It changes only when time is lost to ash (law 5, P30), and the loss shows as a separate red `재` line. This one prop makes Σ Δt = 0 visible.

### 3.3 Signalling reversible, irreversible and immune

Braid uses colour for the **exception** (immune objects glow) [1][3]. We use colour for the **rule** (registered objects have colour), which is cleaner. But irreversible and erased objects need cues that do not depend on colour:

| Class | Our signal | Feedback when designated |
| --- | --- | --- |
| Sealed (B/W, no port) | grey, no brass | pilot line ricochets with a spark and a dull "tok"; `접속구 없음` |
| Registered, reversible | colour + brass port + tag | normal |
| Irreversible (비가역형) | port carries a one-way valve glyph (▶ only); tag `[되돌릴 수 없음]` in stamp red | as past: refused with the reason; as future: the ghost shows the time going to `재` |
| Erased (말소, P30) | colour drains to grey, port **capped** | unselectable; R restores it |
| Locked (people, Act 1–2) | colour present, padlock tag | `잠김 — 인적자원부 결재 필요` |

### 3.4 Failure and reset without frustration

This is where practitioners agree most. Rewind beats restart [4][23][50], and restart points should be small and instant (Celeste, **C**) [51]. Juul argues failure is central to games [47], but none of the sources surveyed here defends failure that costs replay time. PuzzleScript ships undo (Z) and restart (R) on by default; designers must opt out [54].

Our plan (Q, R held 1 s, fictional death recovery in 11) is right. Two additions: **animate R** so the room flows back through the relay in about 700 ms (it teaches conservation), and keep **R working after 말소** (P30).

### 3.5 What confused players

Braid's rule-breaking key [1], Achron's two axes [15], Talos' waiting [11][12], Chronotron's drifting replays [14], Superliminal's rejected solutions [22], Twelve Minutes' repetition [18] and Life is Strange's erased choices [10]. Each is guarded above.

**Where sources disagree.** Juice: the preliminary FDG study found worse performance [44], while practitioner surveys present juice as aiding clarity [45]. Talos recorders: hated *and* rewarding, according to the same critic [11]. Life is Strange rewind: critics are split [10]. Shepard tones: an endlessly rising or falling bed may become grating in a 4 s loop. That is a design concern, not a sourced finding (an earlier draft attributed the worry to Nolan [39]; it could not be confirmed and was removed), so it is a decision for the owner (D4). Most of the game evidence above is practitioner opinion. The perception studies are controlled but abstract.

---

## 4. T-01 transfer readability spec

Assumes the repo's room rates (04 §4), a 0.4 s ramp up and 0.2 s stop, and the colour formula `saturation = (age/life)^0.6`. Times are from the triggering input. "Frame" means 16.7 ms at 60 fps.

### 4.1 Beam

- **Two ribbons**, not one, because T-01 is a valve between them. The *intake* ribbon runs from the past object's port to the left emitter; the *outflow* ribbon runs from the right emitter to the future object's port. Both meet in the U-tube on the gun. This makes the gun visibly the throat everything passes through.
- **Core colour = the object's real colour.** Style bible §3 forbids painting UI blue or orange onto objects, and 04 §5 says particles carry the losing object's colour. Rust-orange and enamel-green leave the cabinet and arrive in the cake.
- **Sheath = role colour.** A thin scrolling chevron band, blue ◀ (dashed) on the intake ribbon and orange ▶ (solid) on the outflow ribbon. Chevrons always point in the direction of flow.
- **Particle speed is constant** (6 m/s). Only particle **density** scales with the rate, so faster rooms look denser, not faster, and direction stays readable.
- Implementation on the iGPU: each ribbon is one mesh with a UV-scrolling shader. GPUParticles3D at most 384 per side, with no lights or shadows on particles. One shadowless OmniLight3D on the gun, colour driven by the envelope. Godot's particle trails are designed for RibbonTrailMesh or TubeTrailMesh (or a custom skinned mesh) and have no effect unless `use_particle_trails` is enabled on the material [53]. Prefer the scrolling mesh.

### 4.2 Colour flow on the objects

- The past object loses colour as a **front** that moves from the far edge toward its port (a world-space distance threshold in the master B/W shader, one uniform). The future object gains colour as a front that spreads outward from its port. A uniform fade is not enough, because gradual changes risk change blindness [40].
- The state change (crack, mould, rust) is a pure function of age (P32) and is evaluated on the same frame as the colour front.

### 4.3 Sound

- **Per object type, three assets:** a forward loop, a **pre-rendered reversed** loop and an accelerated loop (time-compressed, +3 semitones, brighter). Plan on offline reversal. I found nothing in Godot's AudioStreamPlayer3D docs saying runtime reverse playback is supported [53b]. Treat it as unavailable.
- **Pre-roll:** a 150 ms reversed swell (ramped envelope) that peaks exactly when flow starts. Ramped envelopes keep the tonal quality of a sound far better than damped ones [36], and a rising level is heard as a larger change than a falling one [37]. That a 150 ms swell reads as something approaching is a design assumption to test, not a finding of either paper.
- **Bed:** a quiet descending Shepard–Risset glissando placed at the past object and an ascending one at the future object (D4). This gives direction for holds of any length.
- **Room:** the dead-zone low-pass (about 800 Hz) opens to about 8 kHz while flow is active and closes over 300 ms after release. For a few seconds the frozen room "breathes".
- **Sync:** every sound cue lands within +45 ms (audio early) to −125 ms (audio late) of its visual event, the detectability window commonly reported from ITU-R BT.1359 [42] (values taken from secondary sources, not checked against the text of the standard). Aim for ±20 ms.

### 4.4 HUD meter (20 §3)

- Two lifelines: past target on top, future below. Markers move in opposite directions at the same screen speed. Event ticks are drawn on the lines.
- Numbers in IBM Plex Mono with the sign always shown; magnitudes are always equal (assert it). The lower unit rolls like an odometer, so the larger unit stays readable while values change.
- A small fixed `Σ 0` glyph between the rows. It never changes, and that is the point.
- Ghost endpoints are drawn as **hollow markers** on both lifelines before F is pressed.
- Limit reasons appear in 재 grey: `그릇이 찼습니다` (vessel full) / `과거 잔고 없음` (no past balance left).

### 4.5 Timing table

| Phase | Trigger | Time | Visual | Audio | HUD |
| --- | --- | --- | --- | --- | --- |
| Hover | port under reticle, ≤12 m | ≤1 frame; tag in 150 ms | reticle morphs to port glyph; brass rim glint | soft relay tick | target tag slides in |
| Designate past | LMB | 0; pilot line 120 ms ease-out | blue ◀ ring on port; inward shimmer | brass latch + short down-chirp | top row in 150 ms |
| Designate future | RMB | same | orange ▶ ring; outward shimmer | latch + up-chirp | bottom row in 150 ms |
| Ghost | both valid | starts ≤150 ms; fades in over 250 ms to 40% alpha-hash (dithered) | end-state ghost on **both** objects; event names that will be crossed float on the payer | none | hollow endpoint markers |
| Commit anticipation | F down | 0–150 ms | gun recoils 3 mm; U-tube shivers; ribbons ignite from the ports | reversed swell peaks at 150 ms | markers unlock |
| Ramp | — | 150–550 ms (0.4 s ease-in, doc) | particle density follows rate | object loops cross-fade in: reversed at past, accelerated at future; room LPF opens | numbers start rolling |
| Flow | hold | 3–8 s per full transfer | drain and bloom fronts; U-tube levels move in opposite directions | glissandi; valve hum | Σ 0 constant |
| Event crossing | marker passes tick | same frame as state change; flash 200 ms | tick flash; state animation starts | paper-stamp "thock" (pitch differs per side); gamepad pulse | event label for 1 s |
| Release | F up | 200 ms deceleration; both stop on the same tick | ribbons retract into the gun; particles already in flight finish (250 ms follow-through) [46] | valve clunk + tail | numbers settle |
| Limit stop | vessel full or empty | 200 ms deceleration | limiting port flashes; tube runs dry or overflows | empty = sputter, full = gurgle | reason line 1.5 s |
| Invalid | sealed or irreversible as past | ≤100 ms [41] | pilot line ricochets, spark | dull tok | specific reason |
| Swap (Q) | key | 250 ms | rings and sheaths cross over | ratchet | rows swap |
| Ledger restore (R) | hold 1,000 ms (radial fill) | restore animation 700 ms | colour flows back through the ceiling relay into each object | stamp + reversed room tone | `원장 복구` stamp |

### 4.6 Budget (Ryzen 5 4500U iGPU)

The transfer VFX together should cost at most 1.5 ms GPU at the slice's target resolution: 2 ribbon meshes, ≤768 particles, one shadowless light, and two shader uniforms per object (drain front position, saturation). No new shadow-casting lights, no screen-space distortion pass, and the ghost uses alpha-hash, not sorted transparency. Measure with Godot's profiler in `--verify --shots` captures.

---

## 5. Mechanic variations to unlock across stages

Kept to laws and grammars already in the repo (13). Research-derived additions are marked ★.

| Where | Variation | Grammar | Precedent / why | Teaching beat |
| --- | --- | --- | --- | --- |
| edu_01 | Pair: fix one, age one | G1, G4 | equivalent exchange | "the cake paid for the door" |
| edu_02 | Free reversal (Q) | G2 | Braid, Viewfinder [3][23] | a mistake costs nothing |
| edu_03 | Device runs only while fed | G3 | Superhot stillness [25] | walk through while the flower ages |
| edu_04 | Payment drains the room | G6 | — | the room goes grey |
| B2-1 | Split the bill across two or three payers | G5 | — | less damage each |
| B2-2 ★ | **Frozen tableau**: read the scene to find the time | G7 | Obra Dinn, Quantum Break [21][7] | the toppled bucket says "3 days" |
| B2-3 | Peak matching, helped by ghost scrub or event detents | G8 | Timelie [13] | stop at full bloom |
| B3 | Irreversible sink: buy light with a candle; the ash counter grows | G12 | law 5 | some time never comes back |
| B3 | Reversed machines (elevator) | G11 | — | rewind the lift to bring it up |
| End of Act 1 | Carry and buffer (clock, flowerpot) | G9, G10 | — | time moves between rooms only in your hands |
| Act 2 | Chains | G13 | — | order matters |
| Act 2 | Other people's savings (038's pot) | G14 | Ethical Timeplay [25] | the richest object belongs to someone |
| Act 2 ★ | Shown rule change: a sealed object gets a port installed in front of you | — | Braid's exception lesson [1] | rules change only on screen |
| Act 2 | Mirror targeting | G19 | — | foreshadowed by the edu_01 mirror |
| Act 3 | Self-rewind and self-feed | G15, G16 | Life is Strange (Max keeps her knowledge [9]); ours loses it | the player remembers, the character does not |
| Act 3 | People | G17 | — | "처음 뵙겠습니다" |
| Act 2–3 | Hiding in the pocket watch | G20 | — | performance traded for memory |

**Do not add:** record-a-clone puzzles [11][12], forced loops [18], several global timelines [15], timers on rooms (13 §6), random or physics-dependent outcomes [14].

---

## 6. Decisions for the owner (summary; options also in the return schema)

D1 beam colour (object core + role sheath, recommended / pure blue-orange / object only). D2 ghost scrubbing with the mouse wheel (yes / end state only). D3 event detents, 30% speed for 300 ms at ticks (yes / no). D4 Shepard bed (on / off / Act 2+ only). D5 R counted in "clean solve" stats, as racing games do when they flag assisted laps (yes / no; the Forza 3 precedent is unverified, since neither source in [50] mentions it). D6 rate speeds up after 4 s of holding (yes / keep the room-rate cap).

---

## 7. Checklist for 시간 관리국

1. The reticle morphs to the port glyph within 1 frame of hovering a valid port, and the target tag finishes sliding in within 150 ms.
2. Every designation, commit, event, release and limit sound plays within +45/−125 ms of its visual (measured from capture), aiming for ±20 ms.
3. `#67BAFF` and `#FFA659` appear in no UI theme or material other than the past and future roles (automated colour lint).
4. Every past or future cue has a non-colour twin (◀/▶, inward/outward chevrons, dashed/solid sheath), and edu_01 stays solvable in protanopia, deuteranopia and tritanopia simulated screenshots.
5. 5-second test: at least 7 of 8 first-time viewers of a 5 s transfer clip, with sound, correctly name which object is being rewound.
6. The ghost appears on both targets within 400 ms of the second designation, and nothing changes in the world before F is pressed.
7. During any transfer, the ceiling relay's room total is unchanged in every captured frame. It moves only on the `재` line, and only when an object is erased.
8. On release, both ages stop on the same tick after a 200 ms deceleration (unit test on the ledger).
9. When a marker crosses an event tick, the object's visual state and the tick flash change on the same frame (P32 consistency test).
10. Each limit stop shows its specific reason (`그릇이 찼습니다` / `과거 잔고 없음`) and plays a distinct sound.
11. Designating an irreversible object as past is refused with a reason within 100 ms. As future, its ghost shows the time going to `재`.
12. Firing at a sealed (B/W) surface gives a ricochet and `접속구 없음`, never a silent failure.
13. Q right after a transfer restores bit-identical ages for both objects.
14. Holding R for 1,000 ms restores the whole room through a visible ≤700 ms flow animation, including erased objects, with no penalty.
15. No full transfer at room rate takes more than 8 s of wall clock, and no puzzle requires waiting with input idle.
16. Every registered object type ships forward, reversed and accelerated audio (or uses a documented generic fallback).
17. The dead-zone low-pass opens during flow and closes within 300 ms after release.
18. A screenshot at 50% of a transfer shows a visible colour **front** on both objects, not a uniform tint.
19. The HUD numbers always show equal magnitudes with opposite signs (assert), set in IBM Plex Mono.
20. Every coloured object in a slice scene is registered (scene lint: colour ⇒ port component).
21. The past lifeline marker moves left and the future marker moves right in every transfer.
22. The reversed pre-roll swell peaks within ±20 ms of the start of flow.
23. The ghost uses alpha-hash or dither, with no transparency-sorting artifacts in mirror captures (`edu_01-mirror`).
24. Transfer VFX cost ≤1.5 ms GPU on the Ryzen 5 4500U target in the profiler, and adds no shadow-casting lights.
25. edu_01 playtest: at least 70% of players say unprompted that the cake (or the clock and the cake) "paid" for the door.
26. Completeness matrix (7 object classes × 20 grammars) exists, and every cell is marked used or excluded before B2 is built.

---

## 8. Sources

Status: **opened** = I read the page; **snippet** = search-result text only; **not opened** = could not access (paywall, 403 or video).

1. Kumar, M. "IndieCade: Inside Jonathan Blow's Puzzle Design Process." Game Developer, 8 Oct 2011. https://gamedeveloper.com/design/indiecade-inside-jonathan-blow-s-puzzle-design-process (P via report; opened)
2. Blow, J. "The Implementation of Rewind in Braid." GDC 2010. https://gdcvault.com/play/1012210/ (P; listing only, video not opened)
3. "Braid (video game)." Wikipedia. https://en.wikipedia.org/wiki/Braid_(video_game) (T; opened)
4. Ubisoft News. "Prince of Persia: Creating the Sands of Time Trilogy." 10 Oct 2024. https://news.ubisoft.com/en-us/article/3oAqiLg5k7GazIw5OWYTO2/prince-of-persia-creating-the-sands-of-time-trilogy (P; opened)
5. GameSpot. "Prince of Persia: The Sands of Time Review." https://gamespot.com/reviews/prince-of-persia-the-sands-of-time-review/1900-6081685/ (C; snippet)
6. Broomhall, J. "Heard About: Quantum Break" (interview with R. Lapington). MCV/Develop, 1 Apr 2016. https://mcvuk.com/?p=63899 (P; opened)
7. Hilliard, K. "New Details And Screenshots On Quantum Break's Frozen Reality." Game Informer, 6 Nov 2015. https://gameinformer.com/b/features/archive/2015/11/06/new-details-and-screenshots-on-quantum-breaks-frozen-reality.aspx (P via interview; opened)
8. Futter, M. "Life Is Strange Has Strict Time Travel Rules And A Unique Photography Aesthetic." Game Informer, 23 Jan 2015. https://www.gameinformer.com/games/life_is_strange/b/ps3/archive/2015/01/23/dontnod-details-the-rules-of-time-manipulation-in-life-is-strange.aspx (C/P; opened)
9. "Life Is Strange (video game)." Wikipedia. https://en.wikipedia.org/wiki/Life_Is_Strange_(video_game) (T; opened, first half)
10. Life is Strange reviews: PC Gamer https://www.pcgamer.com/life-is-strange-review/ ; EGM https://egmnow.com/life-is-strange-review/ ; Trusted Reviews https://www.trustedreviews.com/life-is-strange-review (C; snippets; the PC Gamer review, by Phil Savage, 22 Oct 2015, was opened in the fact check and supports the scene limit). Ending criticism: Kotaku "Life Is Strange's Ending Is A Hot Mess" https://kotaku.com/life-is-stranges-ending-is-a-hot-mess-1738291856 ; Destructoid review of Episode 5 https://www.destructoid.com/review-life-is-strange-polarized/ (C; search summaries only)
11. Goodwin, J. "Talos, 1: The Words Made The World." Electron Dance, 27 Oct 2015. https://www.electrondance.com/?p=10493 (C; opened)
12. Goodwin, J. "I Hate Playing With Myself." Electron Dance, 15 Feb 2018. https://www.electrondance.com/i-hate-playing-with-myself/ (C; opened)
13. Bolding, J. "In Timelie, you control time like a video player." PC Gamer, 17 May 2020. https://www.pcgamer.com/in-timelie-you-control-time-like-a-video-player (C; opened)
14. "Chronotron." Wikipedia https://en.wikipedia.org/wiki/Chronotron ; Jay Is Games review, 8 May 2008, https://games.jayisgames.com/review/chronotron.php (T/C; the review and its comments were opened in the fact check)
15. Achron reviews: bit-tech https://www.bit-tech.net/reviews/gaming/pc/achron-review/2/ ; Shacknews https://shacknews.com/article/70050/achron-review (C; snippets; not confirmed in the fact check)
16. MCV/Develop. "When We Made... The Sexy Brutale." 26 Mar 2018. https://www.mcvuk.com/development-news/when-we-made-the-sexy-brutale/ (P; opened)
17. The Sexy Brutale reviews: PC Gamer https://www.pcgamer.com/the-sexy-brutale-review ; Destructoid https://www.destructoid.com/try-to-wrap-your-head-around-the-sexy-brutales-temporal-metroidvania-approach/ (C; snippets)
18. Twelve Minutes reviews: PC Gamer https://pcgamer.com/12-minutes-review ; AV Club https://www.avclub.com/twelve-minutes-repetition ; TheGamer https://www.thegamer.com/12-minutes-review/ ; Destructoid https://www.destructoid.com/reviews/review-twelve-minutes/ (C; snippets; not opened in the fact check)
19. Graft, K. "Live, die, repeat: How Outer Wilds piques curiosity in an ambivalent solar system." Game Developer, 18 Jun 2019. https://www.gamedeveloper.com/design/live-die-repeat-how-i-outer-wilds-i-piques-curiosity-in-an-ambivalent-solar-system (P via report; opened)
20. Tom's Guide. "Outer Wilds review." https://www.tomsguide.com/reviews/outer-wilds (C; snippet)
21. "Return of the Obra Dinn." Wikipedia. https://en.wikipedia.org/wiki/Return_of_the_Obra_Dinn (T; opened)
22. "Superliminal." Wikipedia (citing a Gamasutra interview). https://en.wikipedia.org/wiki/Superliminal (T; snippet)
23. Lambie, R. "Viewfinder preview: 'This should be impossible'." Film Stories, 4 Apr 2023. https://filmstories.co.uk/features/viewfinder-preview-this-should-be-impossible (P via interview; opened)
24. Game Developer staff / Raven Software. "Postmortem Highlights: Behind The Scenes Of Singularity." 10 Sep 2010. https://gamedeveloper.com/game-platforms/postmortem-highlights-behind-the-scenes-of-i-singularity-i- (P; opened); "Singularity (video game)" Wikipedia https://en.wikipedia.org/wiki/Singularity_(video_game) (T; snippet)
25. Kuduva Gopinath, K., & Holopainen, J. "Temporal Agency and Timeplay in Video Games." Proceedings of DiGRA 2025. https://dl.digra.org/index.php/dl/article/download/2425/2418/2454 (R; opened, full text)
26. The Entropy Centre: PC Invasion/Prima tips guide https://primagames.com/?p=318239 ; PC Invasion guide https://pcinvasion.com/?p=337429 ; review https://pcinvasion.com/?p=337026 (C; snippets)
27. Equivalent Exchange: FTB forum thread https://forum.feed-the-beast.com/goto/post?id=224662 ; Modrinth EE2 changelogs https://modrinth.com/mod/ee2 (forum/C; snippets, anecdotal)
28. Tenet colour coding: CinemaBlend "How Tenet's Time Inversion Works" https://cinemablend.com/news/2553987/how-tenets-time-inversion-works ; Looper https://looper.com/316229/small-details-you-missed-in-tenet (C; snippets)
29. Zagal, J. P., & Mateas, M. "Time in Video Games: A Survey and Analysis." Simulation & Gaming 41(6), 844–868, 2010. https://ideas.repec.org/a/sae/simgam/v41y2010i6p844-868.html (R; not opened, 403 on PDF, abstract only)
30. Hanson, C. *Game Time: Understanding Temporality in Video Games.* Indiana University Press, 2018. https://muse.jhu.edu/book/58726 (R; table of contents only)
31. Stamenković, D., & Jaćević, M. "Time, Space, and Motion in Braid: A Cognitive Semantic Approach to a Video Game." Games and Culture 10(2), 178–203, 2015. https://pure.itu.dk/en/publications/time-space-and-motion-in-braid-a-cognitive-semantic-approach-to-a/ (R; abstract only)
32. knexator. "Time travel genres." https://knexator.github.io/time-genres/ (C, practitioner; opened)
33. Santiago, J., Lupiáñez, J., Pérez, E., & Funes, M. J. "Time (also) flies from left to right." Psychonomic Bulletin & Review 14(3), 512–516, 2007. doi:10.3758/BF03194099 (R; abstract confirmed through PubMed, PMID 17874598)
34. Fuhrman, O., & Boroditsky, L. "Cross-Cultural Differences in Mental Representations of Time." Cognitive Science 34(8), 1430–1451, 2010. doi:10.1111/j.1551-6709.2010.01105.x, https://escholarship.org/content/qt68k986hb/qt68k986hb.pdf (R; abstract confirmed through PubMed, PMID 21564254; English and Hebrew speakers)
35. Healey, C. G. "Perception in Visualization." NC State University. https://www.csc2.ncsu.edu/faculty/healey/PP/ (R review; opened)
36. Irino, T., & Patterson, R. D. "Temporal asymmetry in the auditory system." JASA 99(4), 2316–2331, 1996, doi:10.1121/1.415419; Patterson & Irino, "Modeling temporal asymmetry in the auditory system", JASA 104(5), 2967–2979, 1998, doi:10.1121/1.423879 (R; abstracts confirmed through PubMed, PMIDs 8730078 and 9821341; they concern the sound quality of ramped and damped envelopes, not apparent approach)
37. Neuhoff, J. G. "Perceptual bias for rising tones." Nature 395, 123–124, 1998. doi:10.1038/25862 (R; a letter with no abstract; bibliographic record confirmed through PubMed, PMID 9744266)
38. Shepard, R. N. "Circularity in Judgments of Relative Pitch." JASA 36(12), 2346–2353, 1964. doi:10.1121/1.1919362 (R; abstract)
39. Business Insider. "Christopher Nolan explains the 'audio illusion' that created the unique music in 'Dunkirk'." 2017. https://www.businessinsider.in/christopher-nolan-explains-the-audio-illusion-that-created-the-unique-music-in-dunkirk/amp_articleshow/59742153.cms (P via interview; snippet; the host could not be reached in the fact check, and search summaries of the interview confirm only that Nolan describes the Shepard tone and its use in The Prestige and Dunkirk)
40. Simons, D. J., Franconeri, S. L., & Reimer, R. L. "Change blindness in the absence of a visual disruption." Perception 29, 1143–1154, 2000. doi:10.1068/p3104, https://visualcognition.psych.northwestern.edu/publications/Simons_etal_gradual.pdf (R; abstract confirmed through PubMed, PMID 11220207)
41. Nielsen, J. "Response Times: The 3 Important Limits." NN/g, 1993 (citing Miller 1968; Card et al. 1991). https://www.nngroup.com/articles/response-times-3-important-limits/ (R/practitioner; opened)
42. ITU-R BT.1359-1, "Relative timing of sound and vision for broadcasting," 1998. https://www.itu.int/dms_pubrec/itu-r/rec/bt/R-REC-BT.1359-1-199811-I!!PDF-E.pdf (standard; values via secondary sources)
43. Hicks, K., Gerling, K., Dickinson, P., & Vanden Abeele, V. "Juicy Game Design: Understanding the Impact of Visual Embellishments on Player Experience." CHI PLAY 2019, 185–197. doi:10.1145/3311350.3347171 (R; abstract only)
44. "Good feedback for bad players? A preliminary study of 'juicy' interface feedback." Juul, J., & Begy, J. First Joint DiGRA/FDG Conference, Dundee, 2016 (a peer-reviewed poster; authors confirmed by search). https://adk.elsevierpure.com/en/publications/good-feedback-for-bad-players-a-preliminary-study-of-juicy-interf (R; snippet, 403)
45. Pichlmair, M., & Johansen, M. "Designing Game Feel: A Survey." IEEE Transactions on Games, 2021; arXiv:2011.09201. https://arxiv.org/abs/2011.09201 (R; abstract opened)
46. Lasseter, J. "Principles of Traditional Animation Applied to 3D Computer Animation." SIGGRAPH 1987, Computer Graphics 21(4), 35–44. https://www.evl.uic.edu/aej/527/papers/lasseter.pdf (R; via secondary)
47. Juul, J. *The Art of Failure.* MIT Press, 2013. https://mitpressbookstore.mit.edu/book/9780262529952 (R; publisher summary only)
48. Okabe, M., & Ito, K. "Color Universal Design." https://jfly.uni-koeln.de/color/ (practitioner/R; via secondary)
49. Kotaku. "Into the Breach: The Kotaku Review." https://kotaku.com/into-the-breach-the-kotaku-review-1823365331 ; Davis, M. "'Into the Breach' Design Postmortem," GDC 2019 https://www.gdcvault.com/play/1026333/ (C snippet; talk not watched)
50. "Forza Motorsport 3." Wikipedia https://en.wikipedia.org/wiki/Forza_Motorsport_3 ; Kotaku review https://kotaku.com/forza-motorsport-3-review-definitively-maybe-5390122 (T/C; both opened in the fact check; neither mentions certified or flagged lap times)
51. Kotaku. "Celeste, a platformer covered in spikes." https://kotaku.com/celeste-a-platformer-covered-in-spikes-1792877995 (C; snippet)
52. Kotaku. "What Made Dishonored 2's Time Travel Level So Good." https://kotaku.com/what-made-dishonored-2s-time-travel-level-so-good-1819596566 (C; snippet, background only)
53. Godot Engine docs: GPUParticles3D https://docs.godotengine.org/en/stable/classes/class_gpuparticles3d.html (opened); [53b] AudioStreamPlayer3D https://docs.godotengine.org/en/stable/classes/class_audiostreamplayer3d.html (opened; pitch_scale documented with no mention of reverse playback)
54. PuzzleScript documentation, "Prelude." https://www.puzzlescript.net/Documentation/prelude.html (opened)

---

## 9. Verification notes

Independent fact check, 2026-12-21. 40 of 54 sources were opened or re-derived (full text of [25]; PubMed records for [33], [34], [36], [37], [40]; searches for [10], [20], [26], [39], [43], [44]). Repo references were spot-checked and match.

- **Confirmed:** all eleven quoted phrases are verbatim and under 15 words. The case facts for Braid, Sands of Time, Quantum Break, Life is Strange, Talos, Timelie, Sexy Brutale, Outer Wilds, Obra Dinn, Superliminal, Viewfinder, Singularity and The Entropy Centre match their sources, as do [25], [29], [35], [41], [53] and [54].
- **Corrected:**
  - [36] does not say ramped sounds read as approaching. §4.3 was rewritten, and that reading is now a design assumption.
  - [10]: the three listed reviews do not support "widely criticised for erasing choices". Reviewers were divided, and the criticism comes from Episode 5 reviews.
  - [50]: the "learning tool" claim rests on one Kotaku reviewer.
  - [14]: the framerate explanation is the developer's.
  - [1], [4], [7], [12], [29], [32], [44], [53]: wording brought in line with the sources.
  - Findings 1, 2, 6, 7, 8 and 9 now say where they are inference, opinion or single-case evidence.
- **Removed:** the statement that Nolan worried the Dunkirk score could become grating [39]. It could not be found. No fabricated source was found.
- **Marked (unverified):** Achron's learning curve [15], critics splitting on whether rewind cheapens choice [10], the Forza "certified times" precedent in D5 [50], colour-blind safety of the two exact hex values [48], the ITU thresholds, which nobody read in the standard itself [42], and the claim that no other game couples two objects under conservation.
- **Not opened in the fact check:** [5], [15], [17], [18], [27], [28], [30], [31], [38], [42], [46], [47], [48], [52].
- **Caution:** the case notes are developer statements, reviews and Wikipedia summaries, not measured player outcomes. The targets in §4 and the checklist are proposals to measure in playtests.
- **For the owner:** D1 (role-coloured rings and sheaths in world space) needs a check against style bible §3 and tech/CONTRACTS.md, which reserve blue and orange for UI.
