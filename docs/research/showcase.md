# 쇼케이스 리서치 · What makes an indie vertical slice, demo and showcase succeed

Report key: `showcase` · For: 시간 관리국 / Department of Time (Godot 4.8, first-person time-transfer puzzle) · Written 2026-12-21

> Scope note. The web-search budget for this run ran out after two queries, so almost everything below comes from pages I opened directly by URL (Steamworks docs, How To Market A Game, Derek Lieu, Raw Fury, Indie Fund, Kepler/Kowloon, Godot docs, papers via author pages and Semantic Scholar). Pages I could not open are marked. Citations are `[S#]` and resolve in the Sources list at the end. "Practitioner" means one developer's or marketer's opinion or self-reported survey, not a controlled study.

---

## 0. 한 줄 요약 (TL;DR)

1. **15 minutes is the right length for this demo.** In Zukowski's 130-demo survey, linear/story demos had a median playtime of 14 minutes. Most developers said they designed for about 30 minutes. Zukowski also writes that in his aggregated numbers no game's median passed 30 minutes, which sits oddly with his own revenue-tier medians of 38 and 65 minutes [S1]. Our planned 15-minute prologue (C14) lands right on that median. Players should reach the hook in the first 30 seconds and the "wow" by minute 11.
2. **Most people decide without playing.** In February 2025 Next Fest data, 68% to 88% of wishlists came from people who never played the demo [S3]. Among people who did play, the median play-to-wishlist rate was about 16% to 19% [S2][S6]. So the **trailer, capsule and screenshots carry most of the conversion**. The build is there for "sickos" (Zukowski's word for players who try nearly every demo), who include streamers and other content creators and who spread word of mouth [S6]. That the build also convinces curators and press is this report's inference; [S6] does not say it.
3. **Publishers ask for a playable build first and words last.** Kepler/Kowloon rank "Demo > Video > Concept Art > Words" [S23]. Indie Fund refuses to fund anything without a playable prototype and wants a 1 to 2 minute *gameplay* video that "doesn't need to be a fancy trailer" [S24]. Raw Fury cannot guarantee playing a build more than once and wants it easy to evaluate: skippable cutscenes, checkpoints, English subtitles, a control sheet [S22].
4. **Trailers.** Viewers may give you less than 10 seconds [S14]. Lieu focuses on the first 6 seconds [S16]. Aim for about 90 seconds [S17]. Valve highly recommends that the first trailer be mainly gameplay from the player's view, and says a visible HUD is often beneficial [S14]. Viewers may be watching with the sound off, so it should make sense muted [S14][S18].
5. **Effects need a ceiling.** In a 3,018-player experiment, both "no juice" and "extreme juice" did worse than medium or high juice on play time, player experience, intrinsic motivation and performance [S33, abstract only]. The Winston-style beam (C22) should be the most spectacular thing in the game, but not maxed out.
6. **We can capture a 1080p60 trailer on the 4500U.** Godot's Movie Maker mode renders at a fixed frame rate with even pacing no matter how slow the hardware is, and it supports supersampling [S36]. It is not meant for live gameplay capture, so we need deterministic input replay.

---

## 1. 데모 길이와 전환 · Demo length and conversion (data)

### 1.1 What the numbers say

- **Median demo playtime** [S1] (Zukowski, Oct 2022; self-reported Steamworks medians, 130 games; June 2022 excluded because bots farming a demo reward dragged medians down): all demos median 14 min (mean 19.75; 30th to 70th percentile 10 to 22). Linear/story 14 min (9 to 20); replayable 18.5 (10 to 28). By later revenue tier: Bronze 7, Silver 18, Gold 38, Diamond 65 min. Most developers said they built about 30 minutes; against the overall median of 14 that is about half (the comparison is this report's arithmetic, not Zukowski's). One developer told Zukowski his median rose from 15 to 42 minutes after balance changes and making "easy" the default (an anecdote). The tier figures come from the 62 released games, with revenue estimated from review counts.
- **Who wishlists:** Feb 2025, 68% (Diamond-tier) to 88% (Bronze-tier) of Next Fest wishlists came from people who never played; typical play-to-wishlist about 17%, best 32% [S3]. Feb 2026 percentiles 12% / 16.33% / 20% [S2]; June 2026 median 19.3% [S6]; June 2024 about 20% in a 40-game survey, with no significant link to popularity (p ≈ 0.23) [S4].
- **What predicts results:** pre-fest wishlists (Spearman r = 0.825; about 170 to 174 games from 182 survey responses). Games starting at 0 to 999 earned a median of 322; games at 100,000+ earned 12,882. Demos launched well before the fest earned about 2.5× more, though the correlation was weak (r = −0.205) [S2].
- **Valve aggregate (2020 to 2021 fests, secondary report):** the median game's daily wishlist additions rose 1,364% during the fest and 26% in the three weeks after, both measured against the two weeks before the event [S7].
- **Valve rules:** no demo-length requirement. Build review is "not a full QA process" and will not look for most bugs. The demo must be live before the fest starts; Valve encourages at least 30 minutes before, and earlier if press should play it during Press Preview. Valve does not recommend running a Steam Playtest during the fest, but does not ban it [S9]. A demo should be one that "measures up to the real experience" without giving away so much that players feel they have seen everything [S10].
- **When demos hurt:** Carless warns that demos of shallow games, or demos that give away too much, can be a net negative; he favours "the short, sharp playable demo/prologue" [S8].

### 1.2 Disagreements and evidence quality

| Claim | Source | Evidence type |
|---|---|---|
| Median linear demo ≈ 14 min | Zukowski [S1] | Self-reported survey, n=130, 2022, correlational |
| Design 30 to 90 min of content, expect a 14 min median | Steam Page Analyzer [S30] | Secondary synthesis; its genre table is an estimate, and the 30 to 90 figure it credits to Mark Brown is a playtime-median target, not a content length |
| 15 to 30 min, end on a cliffhanger ("2 to 3x" conversion) | presskit.gg [S29] | Secondary; the 2 to 3x figure rests on unnamed developers. **Do not rely on it** |
| Booth demo 10 to 15 min | presskit.gg [S28] | Secondary, unsourced |
| No minimum length | Valve [S9][S10] | Primary (platform rule) |

The sources agree on two things. A *linear narrative* demo gets about 15 minutes of real attention, and the demo should stop while players still want more. They disagree on how much content to *build*. For a narrative puzzle game whose full length is about 6.5 hours (03-plot: 5 min + 1:30 + 2:30 + 2:00 + 20 min), 15 minutes is about 4% of the game. That is safely under the "feels finished" risk Valve describes [S10].

### 1.3 Research on the first minutes (peer-reviewed)

- **Tutorials matter for unusual mechanics, and should arrive in context.** Andersen et al. (CHI 2012) ran a multivariate experiment with more than 45,000 players [S31]:
  - In the most complex, least conventional game, tutorials raised play time by up to 29% and progress by up to 75%. In the two simpler games, tutorials had no significant effect.
  - Giving instructions just before they were needed, instead of in an up-front manual, raised play time by 16% and progress by 40% in the complex game.
  - Restricting player freedom did not improve engagement in any of the three games.
  - On-demand help helped one game, did nothing for another, and hurt a third.

  Our two-target transfer is *unconventional*: no common genre convention says "left-click marks the giver, right-click marks the receiver." So we are in the "tutorials pay" regime. They must be context-sensitive: name and lifeline on aim, a ghost preview before pressing F. They must not be an up-front control screen.
- **One skill at a time, then combine.** Linehan et al. (CHI PLAY 2014) analysed playthroughs of Portal, Portal 2 co-op, Braid and Lemmings [S32; abstract only, full text not opened]. They found that each game teaches its main skills one at a time. Each starts with simple puzzles that test only basic use of the skill, lets players practise and combine it with earlier skills, and raises complexity until the next skill appears. This matches our grammar G1 → G2 → G3 → G6 (13-puzzle-grammar). Each showcase room should introduce exactly one new grammar.
- **Peak-end.** In Kahneman, Fredrickson, Schreiber and Redelmeier's cold-water study (*Psychological Science*, 1993), people preferred to repeat a *longer* unpleasant episode when it ended slightly better [S35; design confirmed from a search summary (60 s at 14 °C, against the same plus 30 s warming to 15 °C); full text not opened]. Retrospective judgments weigh the peak and the end heavily. This is a lab study of pain, so applying it to a demo is an analogy, not tested evidence. For a 15-minute showcase it argues for a deliberate peak (the first remittance) and a strong final beat (the mirror), instead of fading out on a corridor.

---

## 2. 퍼블리셔가 수직 단면에서 보려는 것 · What a vertical slice must prove

### 2.1 Primary publisher and funder guidance

- **Raw Fury** [S22]:
  - **Asked for:** a playable build, a pitch deck, an approximate launch window, a development budget estimate, and a trailer, gameplay video, screenshots or GIFs (the "Talk to us" list). The how-to-pitch page treats the PC build, the deck and a development-only budget as the core, and GIFs and videos as optional extras.
  - **The build** can be as small as one excellent sequence of puzzles in near-final art. It should be your best, because Raw Fury cannot guarantee playing a build more than once. Make it easy to evaluate: skippable intros, checkpoints (especially in builds longer than about 10 minutes), English subtitles when the speech is not English, a control document.
  - **The deck** answers six questions: What, Why, Who, Where do you want to go, What do you need, When. A playthrough video is welcome so reviewers can skip ahead to the best part (the page does not mention timestamps).
- **Kepler Interactive / Kowloon Nights** [S23]: projects with something playable come first. Their ranking is "Demo > Video > Concept Art > Words," and they generally cannot assess a project without a build. Keep the deck concise and put deep systems in a separate GDD. Show how you will manage development through release.
- **Indie Fund** [S24]: they will not fund games without a playable prototype (Windows and macOS builds if possible). They want a gameplay video of 1 to 2 minutes, a one- or two-sentence description, 1 to 4 screenshots, and a budget that includes PR and marketing. Most deals are between $10k and $50k.
- **Devolver Digital and Annapurna:** I could not open their submission pages (Devolver returned HTTP 429; Annapurna was not reachable without search). No claims are made about them.
- **Definition.** Wikipedia describes a "vertical slice" as a project-management milestone that shows progress *across all components* [S44, secondary, citing Chandler, *The Game Production Toolbox*, 2019; the page says nothing about the term's origin]. For a game, that means final-quality art, audio, UI, code and level design together, over a short span.

### 2.2 What this means for 시간 관리국

Every funder above reads the build to answer one question: *is the core verb fun and readable, and can this team produce more of it at this quality?* For our game the slice must prove five things, in this order:

1. **The verb reads without explanation.** Aim, mark the past target (blue), mark the future target (orange), hold F, and one thing gets better while the other gets worse. Test: a stranger who sees only the edu_01 transfer, with sound off, can state the rule.
2. **The cost is felt** (C10, design test 2 in 13-puzzle-grammar). The cake has to be a small loss the player *notices*. The PA line "케이크는 귀하의 것이었습니다" lands only if the cake was pretty first: pastel, candle, ribbon.
3. **The world rule is visible:** Σ Δt = 0, and colour equals time balance. Colour must visibly move along the beam (style bible §3), and the remittance must drain the room. This is the game's "I've never seen that" moment, the equivalent of Viewfinder's photo-into-world clip [S39].
4. **The grammar scales.** Three rooms should show three different grammars (G1 cost, G2 reversal, G3 a device that opens only while fed). Raw Fury's "where do you want to go" slide then shows G8 to G20 as the next steps.
5. **The look holds on modest hardware.** A brutalist black-and-white world with selective colour is an art direction a small team can sustain. Show a frame-time graph from the Ryzen 5 4500U, not just pretty stills.

Build ergonomics to add because of [S22]:
- A chapter-select or checkpoint menu: cold open, edu_01, edu_02, edu_03, remittance, mirror.
- Every cutscene skippable after the first viewing. The 반납 조회 and the title sting can be skippable from the start.
- Korean and English subtitles on every PA line.
- A one-page control sheet: WASD, Space, left click, right click, F (hold), Q, E, R (hold), H.

---

## 3. 트레일러 구조 · Trailer structure

### 3.1 Primary platform guidance (Valve) [S14]

- Viewers may have **under 10 seconds** (for example, in the Discovery Queue), so say what the game is early.
- Valve **highly recommends that the first trailer be primarily gameplay**, from the player's perspective. A **visible HUD is "often beneficial"**, not required. Cinematic is one of several trailer categories.
- Viewers **may be watching without audio**, so the trailer should work muted (Valve states a possibility, not a share of viewers).
- The first two trailers appear *before* the screenshots on the store page.

### 3.2 Practitioner guidance (Derek Lieu, trailer editor)

- **The first 6 seconds count.** A cold open runs about 5 to 10 s, starts mid-action or poses a question the viewer needs answered, and avoids slow environment-art shots unless the art tells a story [S16].
- **Length:** about 90 s for game trailers [S17]. Social structure: a 1 to 10 s core-loop bumper ending on title and call to action, a 10 to 15 s intro, about 40 s of escalation, a 20 to 30 s climax; no studio logos up front [S18].
- **Novel mechanics:** basic mechanic first, then layers, with time to process each; include some failures; and "you can't be too coy" with the title [S19].
- **Messaging:** "Show the dream, not the job"; clear title cards; for hard concepts, let the trailer speak to the viewer [S21]. A brief needs a one-sentence core message, two or three pillars, the player fantasy, tone and don'ts [S20].

### 3.3 Mechanic-first virality (case evidence)

- **Viewfinder:** a short clip of taking a photo and placing it into the world drew about 50k retweets and 150k likes, with PC Gamer comparing the reaction to the early buzz around Portal's portals [S39]. The article predates the name: it calls the prototype Matt Stark's "Polaroid Effect", and that it became Viewfinder comes from [S40].
- **Superliminal:** it began as a forced-perspective tech demo, *Museum of Simulation Technology*. It debuted at Tokyo Game Show's Sense of Wonder Night 2013 (Best Technology and Audience Award), went public in January 2014, won in the 2014 IGF Student competition, and its announcement was r/gaming's 4th highest post as of 2015 [S37, secondary].

In both cases one readable, impossible-looking mechanic, shown in a few seconds, did the work. Our equivalent is **one transfer**: a fallen cabinet stands back up while a birthday cake collapses, both at the same rate, joined by a crackling two-colour beam, in a black-and-white room. That is the shot for the first 6 seconds of social cuts and for frame one of any GIF.

---

## 4. 캡처 표준과 스토어 자산 · Capture standards and store assets

### 4.1 Steam specs (primary) [S11][S12][S13][S14][S15]

| Asset | Size | Key rule |
|---|---|---|
| Header capsule | 920×430 | Artwork plus game name or official subtitle only. No quotes, review scores, awards or "Wishlist now" [S12] |
| Small capsule | 462×174 | The logo must nearly fill it so it stays readable. Steam auto-generates 184×69 and 120×45 [S11] |
| Main capsule | 1232×706 | Same text rule [S11][S12] |
| Vertical capsule | 748×896 | Same text rule [S11] |
| Page background | 1438×810 (optional) | Ambient. It must not compete with the page [S11] |
| Screenshots | ≥1920×1080, 16:9, at least 5 | **Gameplay only.** No concept art, no rendered stills, no marketing text. Valve says you should mark at least 4 as suitable for all ages [S11] |
| Library capsule | 600×900 | Title only [S13] |
| Library hero | 3840×1240 | **No text at all.** Keep the key subject inside the centred 860×380 safe area [S13] |
| Library logo | 1280 wide and/or 720 tall, transparent PNG | Logotype only [S13] |
| Trailer | Up to 1920×1080, H.264 + AAC preferred (audio at 44 or 48 kHz), 5,000+ kbps (Valve's example preset: 20 Mbps, AAC 192 kbps), 30 or 60 fps, .mp4/.mov/.wmv, 16:9 preferred | First trailer should be mainly gameplay; a visible HUD is recommended, not required [S14] |
| About-this-game GIFs | Each image under 5 MB; all screenshots and GIFs under 15 MB combined | Prefer textless images, because text must be re-made for every language [S15] |

The capsule text rules took effect on **2022-09-01**. Non-compliant games may have limited visibility and will be ineligible for featuring in official Steam sales and events [S12].

### 4.2 Capturing high-end footage from a low-end machine (engine docs)

- **Movie Maker mode** [S36]: `--write-movie out.avi`, or the reel icon in the editor.
  - Output always has *even frame pacing with no dropped frames*. Slower hardware just takes longer to render.
  - **Supersampling:** set `Rendering > Scaling 3D > Scale` above 1.0.
  - **Capture-only quality:** `OS.has_feature("movie")` lets you turn on heavier settings only while recording.
  - Output can be AVI (MJPEG), OGV, or a PNG sequence plus WAV.
  - **Limitation:** it is not designed for real-time gameplay capture. For live play, the docs point to OBS.
- **What this means for us:**
  - Build a small **input recorder and replayer**. Our ledger is deterministic integer milliseconds (P23, P31), so replays reproduce exactly.
  - Play each trailer shot live on the laptop, then re-render it in Movie Maker at 60 fps with a 1.5× scale.
  - This stays honest gameplay, which Valve requires for screenshots [S11] and highly recommends for the first trailer [S14], while delivering clean 1080p60.
  - Use OBS only for the live "this runs on a 4500U" proof clip in the deck.

### 4.3 Screenshot rule specific to our art

Our style bible keeps colour under about 5% of the frame (style bible §1.2). That is right for play, but a black-and-white capsule disappears among Steam thumbnails. So:

- Take **at least 3 of 6 to 8 screenshots during a transfer or the remittance**, when colour is in motion.
- Take **1 screenshot as the "all gray" contrast frame**, a remitted showroom.
- Take **1 screenshot with the full HUD**: badge panel, target card, two lifelines.

---

## 5. 프레스 킷 · Press kit

- **presskit()** is Rami Ismail's (Vlambeer) free press-page tool, built so developers could spend their "time making games, not press." Its fields included description, history, trailers, images, logos, awards, quotes, credits and platforms, alongside a factsheet [S27, secondary]. dopresskit.com itself does not list them, so the exact section list is (unverified).
- A competing vendor reports the tool is unmaintained (no code update since December 2014 apart from one README commit in November 2024; breaks on PHP 7 and 8) [S27, **secondary, competitor bias**]. The section *structure* is still the de facto standard; the software is not.
- A modern checklist (secondary [S26]): a factsheet scannable in 10 seconds; a 2 to 3 paragraph description; 6 to 8 demo-build gameplay screenshots, plus 1 to 2 standout moments and a HUD shot, at ≥1920×1080 with no watermarks; a 15 to 30 s untitled B-roll clip; a direct MP4 trailer (≥1080p); a transparent PNG logo, plus versions for dark and light backgrounds; key art at 16:9 and 2:3 or 9:16; a contact email; one ZIP that downloads without a login.
- **For us:** one static bilingual page (GitHub Pages is fine) with those sections. Factsheet: first-person puzzle, Godot 4.8, Windows, ≈15-min demo, vertical slice, team, contact. Make the cabinet-and-cake GIF the first asset.

---

## 6. 라이브 데모 · Live demos at showcases and booths

### 6.1 What sources say

- **Booth builds** (secondary, unsourced [S28]): demo length 10 to 15 minutes; an **attract mode** or auto-play loop for when nobody is playing; test on the *exact hardware* you will bring; disable anything that needs the internet or could lock up.
- **Builds strangers can evaluate** [S22]: skippable intros, checkpoints, subtitles, a controls sheet.
- **Valve** [S9]: its review is not QA, so do your own thorough QA before every build change.
- **Organiser pages:** BitSummit PUNCH (22 to 24 May 2026, already held; applications closed 2025-12-31) charged a ¥2,750 application fee per title, covering review, and ¥33,000 for a booth on selection, with entries through its portal [S43]. These are last edition's terms; check the next call. I could not open the Indie Megabooth site (HTTP 500), and found no primary PAX booth guidance. **The booth-craft advice below is common practice, not sourced research.**
- **Watch real players, then change the design.** Lucas Pope's 2016 GDC demo of *Return of the Obra Dinn* had only six fates. After positive feedback he widened the story. At PAX Australia (Nov 2016), 13 more characters confused players because deaths appeared out of order. He fixed this with ten story-event chapters, which led to the logbook timeline [S38, secondary, citing Rock Paper Shotgun 2018 and Eurogamer 2017; I could not open RPS directly]. Public demos are playtests. Pope changed the game's structure because of one.

### 6.2 Stage-demo protocol for our showcase (practice, not research)

- **One machine, one golden path:** the 4500U laptop on mains power, notifications and updates off, offline. Presenter-only hotkeys (compiled out of the public build) jump to any beat or reset a room.
- **Fallback:** a 3-minute golden-path video (from the Movie Maker replays) on the desktop; switch the moment anything stutters. Test venue audio first, because the PA voice carries the tone.
- **Attract loop:** the start screen is already specified as a *real-time* empty lobby at 09:00 with raindrops frozen outside (20-ui-typography §4). Run it as the idle screen.
- **Session length:** booth build = first 8 to 10 minutes (cold open, edu_01, edu_03, remittance). The full 15 minutes goes to curators and press.
- **Observe and log** where each tester stops, misreads the rule, or laughs. A booth is a playtest, as Obra Dinn showed.

---

## 7. 사례 · How strong first-person and puzzle indies showed themselves first

| Game | First public form | Lesson for us |
|---|---|---|
| Superliminal | 2013 tech demo at TGS Sense of Wonder Night → public demo Jan 2014 → IGF Student winner → viral r/gaming post [S37] | Lead with a single impossible-looking mechanic. A tech-demo framing is fine |
| Viewfinder | A short social clip of the core trick (~50k retweets / 150k likes) [S39] → Europlay 2021 and UKIE Game of the Show at Gamescom 2021 → Thunderful acquired the studio [S40, secondary] | A 10-second, sound-off mechanic clip can drive everything else |
| Return of the Obra Dinn | GDC 2016 demo with only **6 fates** → PAX Australia 2016 with more content → structural fix (chapters, logbook) [S38] | Keep the first public slice small. Use the showings to find comprehension problems |
| Tunic | Twitter and Vine screenshots → announced (renamed from *Secret Legend*) at the E3 2017 PC Gaming Show with publisher Finji → E3 2018 Xbox showcase, when many first heard of it [S41] | A strong, consistent visual identity plus mystery carries over years of exposure. Festival or demo details could not be verified |
| The Talos Principle 2 | PlayStation Showcase announcement (May 2023), gameplay trailer (June 2023), Gamescom 2023 [S42] | Big-studio path: trailer-first. **I could not verify whether a public pre-release demo existed** |

---

## 8. 시간 관리국 쇼케이스 계획 · Showcase plan

Constraints: C14 (15-minute prologue: arrival → 3 classrooms → first remittance → mirror twist), C15 (dry bureaucratic horror), C16 (Windows build + 60 to 90 s trailer + deck), C19 (Portal-like readability, high ceilings), C20 to C22 (WASD + working Space jump, forearm T-01 with barcode gauge, Winston-style crackling beams).

### 8.1 Demo beats (target 15:00; acceptable 12 to 18 min)

| Time | Beat | Grammar or purpose | Notes |
|---|---|---|---|
| 0:00 to 1:30 | **Cold open "어제"** (playable). A gray corridor at 17:5x. The player's own forearm T-01. Mark self as PAST and the pocket watch as FUTURE, hold F. The corridor *un-happens*: footsteps rewind, the door closes again, and the watch hands spin. Handwritten memo: "미안. 네 오전을 조금 썼어." Return ceremony: queue, applause, slogan. Hand on the collector. Black. | Hook (§8.2) | Condensed from the 5-minute prologue in 03-plot. Skippable on a second run |
| 1:30 to 3:00 | **Arrival.** Wake in room 037 at 09:00. PA: "처음 오신 것을 환영합니다." Stamp in at General Affairs. T-01 issued and fitted to the forearm, with the barcode gauge lighting up. | Tone, controls (WASD/Space taught by the space itself) | High ceiling, one light path toward the stamp desk (C19). Under 90 seconds |
| 3:00 to 6:30 | **Classroom 1 "값"** (edu_01): fallen cabinet, cake, wall clock. Mirror on entry shows a gray self. | G1 cost, G4 vessel (the clock fills only 12 h of the needed 2 days) | Ghost preview on the cake before F. "케이크는 귀하의 것이었습니다." |
| 6:30 to 8:30 | **Classroom 2 "되돌림"**: a deliberate wrong move, then Q swaps the targets and everything returns. | G2 reversal; mistakes are free | Teaches that experimenting is safe. This is a design inference; Andersen et al. did not test it [S31] |
| 8:30 to 11:00 | **Classroom 3 "문"**: a door that stays open only while it is fed time. Walk through while a potted plant beside it visibly ages. | G3; the "문을 지나가는 값" discovery from 13-puzzle-grammar §5.4 | Players hurry, and the hurry *is* the lesson |
| 11:00 to 13:30 | **First remittance (WOW)** in a tall remittance hall. Hand on the collector. Every registered object rewinds to age 0 and the **room's colour drains as liquid into brass pipes**. The plant becomes a seed. The room becomes a showroom-gray box. The lobby counter `소진까지` ticks up in mint. | G6; P20 colour = balance | The peak of the peak-end curve [S35] |
| 13:30 to 15:00 | **Mirror and cliffhanger** (§8.4), then black, `1,848번째 첫 출근`, and the title sting | End | End on a question, not a corridor |

Level-design note: edu_01's spec still says 3.2 m ceiling height (30-stage-edu-01 §1), but C19 now requires high ceilings. Reconcile this before any capture.

### 8.2 The hook in the first 30 seconds

Lieu's rule is to pose a question in the first seconds [S16]. Valve gives under 10 seconds [S14]. So the build **does not open on a menu, logo or text crawl**:

- **0 to 5 s:** fade straight from black into the gray corridor. The forearm tool is already raised and the pocket watch is already in hand.
- **5 to 20 s:** one context prompt: `좌클릭 · 나 (과거)`, `우클릭 · 시계 (미래)`, `F`. It is context-sensitive, as the evidence favours [S31].
- **20 to 30 s:** the rewind. The player watches the last 20 seconds of their own walk run backwards, while the watch absorbs it.

The question it plants: *why am I stealing my own time, and from whom am I hiding it?*

### 8.3 The "wow" moment and the juice budget

- **Primary wow: the first remittance.** It is unique to this world (colour equals time, so a room's colour is collected as tax) and carries the theme: what looks like cleaning is theft (13-puzzle-grammar §5.2).
- **Secondary wow: the Winston-style beam** (C22), the most spectacular *repeated* effect. Following Kao [S33], keep it "high," not "extreme": 2 to 3 crackling arcs, short shake only at lock-on and lock-off, colour particles only from giver to receiver (10-time-exchange §5). Hicks et al. found embellishments reliably raise visual appeal but help other parts of the experience only conditionally [S34], so the beam must also *say* something: flow direction and rate.
- **iGPU cost:** beam = ribbon mesh + emissive shader + a few GPU particles, no volumetrics. Remittance = an animated dissolve mask on the master shader with a pipe-flow texture, not thousands of particles.

### 8.4 The closing cliffhanger (options; the owner decides)

| Option | What happens at the mirror | Pay-off | Risk |
|---|---|---|---|
| **A. Coloured fingertips** (recommended) | After the remittance, in the "용모 단정" mirror, the gray reflection's fingertips hold a faint warm tint, and a tick comes from inside the uniform lining | Answers the cold open (yesterday's me hid time) and sets up Act 2 (P21: colour measures embezzlement) | Subtle. It needs a lighting cue so players notice |
| B. The reflection lags | The reflection repeats the player's last 1 to 2 seconds: "yesterday's" self | Uncanny, ties to rewinding | Reads as a bug on camera unless it is staged clearly |
| C. The PA goes off-script | The PA says a line that is not in the 40-year script, addressed to 000001 | Strong horror beat; foreshadows the director | Spends the "who edits the PA" mystery (O5) early |

### 8.5 Trailer shot list (target 85 s; 60 s cut for event slots)

All PA lines are burned in as Korean and English subtitles, because viewers may be watching muted [S14][S18]. There are no studio logos at the start [S18]. Every shot is captured through Movie Maker replays [S36].

| TC | Shot | Purpose |
|---|---|---|
| 0:00 to 0:06 | First person: gray corridor. The forearm T-01 is raised to the player's own chest. Two-colour arcs snap to the chest and to the pocket watch, and the corridor visibly rewinds behind the camera | The 6-second hook [S16] |
| 0:06 to 0:09 | Insert: the handwritten memo "미안. 네 오전을 조금 썼어." | Raises the question |
| 0:09 to 0:12 | Title card `시간 관리국 / DEPARTMENT OF TIME` with the stamp sound | Title early; don't be coy [S19] |
| 0:12 to 0:26 | edu_01, unhurried: aim at the cabinet (name and lifeline card), left click (blue ◀); aim at the cake, right click (orange ▶); the ghost preview; hold F, the cabinet stands up as the cake collapses, and the two lifeline markers move in opposite directions | Basic mechanic, with time to process [S19] |
| 0:26 to 0:30 | PA: "케이크는 귀하의 것이었습니다." The player looks at the ruined cake | Tone: dry horror. "Show the dream" [S21] |
| 0:30 to 0:44 | Escalation, about 2 s per shot: the clock tops out at ¼; a Q swap reverses everything; ice re-freezes; walking through the "fed" door as a plant ages; the barcode gauge filling | Layering; one deliberate failure [S19] |
| 0:44 to 0:56 | Bureau culture: 038 says "처음 뵙겠습니다"; a calendar reading "지상 복귀까지 24일"; the lobby board `소진까지 06:14:45`; applause at the 18:00 return | World and mystery; no plot spoilers past the prologue |
| 0:56 to 1:10 | **Climax:** the remittance. The room's colour drains into the pipes in one continuous shot, ending on a pristine gray room | Wow |
| 1:10 to 1:18 | Mirror: the gray self, a faint tint at the fingertips (option A), a tick | Cliffhanger |
| 1:18 to 1:25 | End slate: logo, platform, "Steam 찜하기 / Wishlist" (or a showcase QR) | Calls to action are banned **on capsules** [S12]; that rule does not cover trailer end slates |

60-second cut: drop 0:44 to 0:56 and trim the escalation to 10 seconds.

Music: one restrained Suno cue that swells only at the remittance. Office hum and the PA carry the rest, matching the start screen's "no music, ventilation and PA only" spec (20-ui-typography §4).

### 8.6 Key art concepts (generated images contain no text; the logo is placed afterwards)

Every prompt ends with the style-bible paragraph (style bible §6). Compose each at 3840×2160. Keep the subject inside the centred 860×380 area so the library hero crop works [S13]. Check that the composition still reads at the 462×174 small capsule once the logo fills most of it [S11].

1. **"값 / The Price"** (header, main capsule): low three-quarter view over the forearm T-01; two crackling arcs, blue to an upright green-enamel filing cabinet, orange to a collapsing pastel birthday cake; frozen dust in one corridor light shaft; everything else silver-gelatin gray.
2. **"납부 / Remittance"** (library hero, page background): a symmetrical, very tall brutalist hall (C19); the room's colour lifting off the furniture as liquid ribbons into one brass pipe; a tiny gray clerk at the collector for scale.
3. **"거울 / Mirror"** (vertical capsule 748×896, library capsule 600×900): a full-length inspection mirror; the gray clerk's reflection with only the fingertips and a brass pocket watch in colour; rows of identical gray clerks blurred behind.

### 8.7 Presentation deck (14 slides; covers Raw Fury's six questions [S22])

1. **Title:** key art 1 and the logo. No other text.
2. **One sentence:** "세계의 시계가 멈췄다. 무언가가 1초 앞으로 가려면, 다른 무언가가 1초 뒤로 가야 한다." *(What)*
3. **The verb:** a 5-second looping GIF of the cabinet and the cake, with the two lifelines. Annotate only ◀ 과거 / ▶ 미래.
4. **Why it's a puzzle:** every fix has a payer (C10). The grammar ladder G1 → G20, as names only.
5. **The world rule:** Σ Δt = 0; colour equals time balance. Show the before and after of a remitted room.
6. **Tone:** dry bureaucratic horror. Three posters and three PA lines. *(Why)*
7. **Story spine without spoilers:** the 1,848th first day at work; yesterday's note; the pocket watch.
8. **LIVE DEMO:** switch to the build. Fall back to the video if anything stutters.
9. **Proof of craft:** a frame-time graph on the Ryzen 5 4500U iGPU, the ledger invariant tested every tick, and the B&W-plus-selective-colour master shader.
10. **Pipeline:** concept image → hard-surface T-01 → in-engine. Voice and music sources (C17).
11. **Team:** roles and the tools each person owns. *(Who)*
12. **Roadmap:** slice (15 min) → Act 1 (about 1:30) → full game (about 6.5 h, from 03-plot). Milestones. *(Where / When)*
13. **Comparables and audience:** Portal, Superliminal, Viewfinder, Obra Dinn, Control. Also list what we are *not* (no combat, no timers; 13-puzzle-grammar §6).
14. **Ask and close:** what we need (feedback, playtesters, a publisher or funder, a showcase slot) *(What do you need)*, a QR to the build or page, and key art 3 as the final image.

### 8.8 Quality gates before anyone outside the team sees it

- **G-A: Comprehension.** At least 4 of 5 first-time players state the rule unprompted after edu_01, along the lines of "one goes back, the other goes forward, by the same amount".
- **G-B: Flow.** 5 of 5 first-time players finish without help. Median 12 to 18 min. No room's median above 4 min.
- **G-C: Performance.** On the Ryzen 5 4500U, plugged in, at 1080p output, over the full 15-minute golden path: 1% low ≥ 30 fps, and no frame over 100 ms after the first 10 seconds. Measured with an in-game frame-time logger.
- **G-D: Stability.** 10 consecutive full runs with no crash, no soft-lock, and the ledger invariant holding every tick.
- **G-E: Sound-off read.** Three outsiders watch the trailer muted and can describe the mechanic.
- **G-F: Assets.** Every Steam asset exists at its exact size, passes the text rules, and a 184×69 preview shows a legible logo [S11][S12].

---

## Checklist for 시간 관리국 (testable)

1. [ ] Showcase build median completion time is 12 to 18 min across at least 5 first-time testers (target 15) [S1].
2. [ ] The build opens straight into gameplay. The first player input is possible within 5 seconds of the scene appearing, with no logo or menu before the cold open [S16][S14].
3. [ ] By 0:30 the player has done one transfer in the cold open (self → pocket watch) and seen the corridor rewind.
4. [ ] Every control hint is context-sensitive (appears on aim or near the object). There is no up-front controls screen in the main flow [S31].
5. [ ] Each of the 3 classrooms introduces exactly one new grammar (G1+G4, G2, G3), plus the remittance (G6) [S32].
6. [ ] 4 of 5 testers can state "one goes back, the other forward, the same amount" after edu_01.
7. [ ] Before F is pressed, the ghost preview shows the end state of the future target in 100% of valid target pairs.
8. [ ] The remittance drains visible colour from every registered object into pipes in one continuous shot of at least 4 seconds.
9. [ ] The beam juice is at "high," not "extreme": at most 3 arcs, screen shake only on lock-on and lock-off, and colour flows one way (giver → receiver) [S33][S34].
10. [ ] The demo ends on the mirror beat and a title sting, not on a menu or a corridor [S35].
11. [ ] A chapter or checkpoint menu covers cold open, edu_01, edu_02, edu_03, remittance and mirror [S22].
12. [ ] Every cutscene and ceremony beat can be skipped on repeat [S22].
13. [ ] Every PA line has Korean and English subtitles at ≥22 px (1080p), on a backing at ≥75% opacity (20-ui-typography §1) [S22].
14. [ ] A one-page control sheet exists (WASD, Space, left click, right click, F hold, Q, E, R hold, H) [S22].
15. [ ] Performance gate G-C passes on the Ryzen 5 4500U at 1080p output.
16. [ ] Stability gate G-D passes: 10 full runs, zero crashes or soft-locks, ledger invariant every tick.
17. [ ] An input recorder and replayer reproduces a recorded run frame-exactly, so trailer shots can be re-rendered in Movie Maker at 60 fps and a 3D scale of at least 1.5 [S36].
18. [ ] The trailer's first gameplay frame appears by 0:01, the title by 0:12, and no studio logo opens it [S16][S18][S19].
19. [ ] The trailer runs 75 to 90 s, with a separate 60 s cut. It is exported as H.264 1080p, 30 or 60 fps, at least 5,000 kbps (aim for 20 Mbps), with AAC 48 kHz [S14][S17].
20. [ ] The trailer passes the muted test with 3 outsiders (G-E) [S14][S18].
21. [ ] At least 6 gameplay screenshots at ≥1920×1080, 16:9, with no overlaid text. At least 3 show colour in motion, 1 shows full HUD, and 4 are marked all-ages [S11].
22. [ ] Capsules exist at 920×430, 462×174, 1232×706 and 748×896, with title or logo only. Library assets exist at 600×900, 3840×1240 (no text, subject inside the 860×380 safe area) and a transparent logo [S11][S12][S13].
23. [ ] All generated key art contains zero text. The logo is composited afterwards.
24. [ ] A press page with presskit()-style sections (factsheet, description, features, trailer, images, logo, credits, contact) and a single no-login ZIP, in Korean and English [S25][S26].
25. [ ] Presenter build: debug jump keys compiled out of the public build. A 3-minute fallback video sits on the desktop. Notifications and updates are off. The machine runs offline and on mains power.
26. [ ] An attract loop (the live start-screen lobby) runs when the build sits idle for 60 seconds [S28; common practice, unsourced].
27. [ ] Per-room analytics (enter and exit timestamps, number of transfers, resets) are written locally so drop-off points can be found [S1].
28. [ ] The edu_01 ceiling height is updated from 3.2 m to the C19 high-ceiling standard before any capture.

---

## Sources

Primary platform, engine and publisher documents
- [S9] Valve. "Steam Next Fest." Steamworks Documentation. https://partner.steamgames.com/doc/marketing/upcoming_events/nextfest (opened)
- [S10] Valve. "Demos." Steamworks Documentation. https://partner.steamgames.com/doc/store/application/demos (opened)
- [S11] Valve. "Graphical Assets" (standard store assets). Steamworks Documentation. https://partner.steamgames.com/doc/store/assets/standard (opened)
- [S12] Valve. "Rules and Guidelines for Graphical Assets" (effective 2022-09-01). https://partner.steamgames.com/doc/store/assets/rules (opened)
- [S13] Valve. "Library Assets." https://partner.steamgames.com/doc/store/assets/libraryassets (opened)
- [S14] Valve. "Trailers." https://partner.steamgames.com/doc/store/trailer (opened)
- [S15] Valve. "Store Page Description." https://partner.steamgames.com/doc/store/page/description (opened)
- [S36] Godot Engine documentation. "Creating movies" (Movie Maker mode). https://docs.godotengine.org/en/stable/tutorials/animation/creating_movies.html (opened)
- [S22] Raw Fury. "How to pitch to Raw Fury." https://rawfury.com/how-to-pitch-to-raw-fury/ ; also "Talk to us," https://rawfury.com/talk/ and "Developer resources," https://rawfury.com/developer-resources/ (opened; the pitch-deck template on Dropbox was not opened)
- [S23] Kepler Interactive / Kowloon Nights. Pitch page. https://kepler-interactive.com/kowloon (opened; kowloonnights.com redirects here)
- [S24] Indie Fund. "Apply." https://indie-fund.com/apply (opened)
- [S25] Rami Ismail. presskit(). https://dopresskit.com/ (opened)
- [S43] BitSummit. "Submissions now open: BitSummit PUNCH, May 22–24 2026." https://bitsummit.org/en/submissions-now-open-bitsummit-punch-may-22-24-2026-at-miyako-messe-kyoto/ (opened; page dated 2025-12-03; this edition has passed)

Practitioner data and advice (self-reported or opinion; not controlled studies)
- [S1] Chris Zukowski. "What is a good median play time for a demo? [Benchmark]." How To Market A Game, 2022-10-26. https://howtomarketagame.com/2022/10/26/what-is-a-good-median-play-time-for-a-demo-benchmark/
- [S2] Chris Zukowski. "Benchmarks: How Many Wishlists Can I get From Steam Next Fest" (first posted 2025-03-26; updated 2026-04-08 with Feb 2026 data). https://howtomarketagame.com/?p=4587
- [S3] Chris Zukowski. "ARCHIVE (March 2025) Benchmarks: How Many Wishlists Can I get From Steam Next Fest." https://howtomarketagame.com/?p=5953
- [S4] Chris Zukowski. "Do demos help earn wishlists? Steam Next Fest June 2024." 2024-06-24. https://howtomarketagame.com/2024/06/24/do-demos-help-earn-wishlists-steam-next-fest-june-2024/
- [S5] Chris Zukowski. "How was the October 2024 Steam Next Fest." 2024-11-04. https://howtomarketagame.com/2024/11/04/how-was-the-october-2024-steam-next-fest/ (supporting; median 944 wishlists, ratio of players who did not wishlist to those who did 5.26, separate demo page median 930 vs 967)
- [S6] Chris Zukowski. "Most people will play your demo and not wishlist it and that is ok." 2026-06-30 (the URL slug reads "nobody-plays-demos-and-that-is-ok"). https://howtomarketagame.com/2026/06/30/nobody-plays-demos-and-that-is-ok/
- [S7] Game Developer. "Steam Next Fest continues to boost wishlisting and sales, says Valve." 2021-12-01 (secondary report of a Valve Steamworks post). https://www.gamedeveloper.com/business/steam-next-fest-continues-to-boost-wishlisting-and-sales-says-valve
- [S8] Simon Carless. "When demos can radically expand your game's discoverability." Game Developer, 2021-04-19. https://www.gamedeveloper.com/business/when-demos-can-radically-expand-your-game-s-discoverability-2
- [S16] Derek Lieu. "Editing an Engaging Trailer Opening." 2019-10-02. https://www.derek-lieu.com/blog/2019/10/2/editing-an-engaging-trailer-opening
- [S17] Derek Lieu. "Ideal Game Trailer Length and Labeling." 2018-12-20. https://www.derek-lieu.com/blog/2018/12/20/ideal-game-trailer-length-and-labeling
- [S18] Derek Lieu. "How to Optimize a Game Trailer for Social Media." 2023-02-12. https://www.derek-lieu.com/blog/2023/2/12/how-to-optimize-a-game-trailer-for-social-media
- [S19] Derek Lieu. "Game Trailer Makeover – Sheepherds." URL dated 2026-08-04; the post footer reads 2026-08-08. https://www.derek-lieu.com/blog/2026/8/4/game-trailer-makeover-sheepherds
- [S20] Derek Lieu. "How to Make a Creative Brief For a Game Trailer." 2024-09-02. https://www.derek-lieu.com/blog/2024/9/2/how-to-make-a-creative-brief-for-a-game-trailer
- [S21] Derek Lieu. "How to Make a Trailer" (index). https://www.derek-lieu.com/start-here
- [S26] presskit.gg. "Your Press Kit Checklist for Steam Next Fest." https://presskit.gg/field-guides/press-kit-checklist-next-fest (secondary; vendor)
- [S27] presskit.gg. "presskit() Is Dead." https://presskit.gg/field-guides/presskit-is-dead-alternatives (secondary; competitor bias)
- [S28] presskit.gg. "How to Get Into Indie Game Showcases and Festivals." https://presskit.gg/field-guides/indie-game-showcases-festivals (secondary; mostly unsourced)
- [S29] presskit.gg. "How to Build a Demo That Sells Your Game." https://presskit.gg/field-guides/how-to-build-game-demo (secondary)
- [S30] Steam Page Analyzer. "How long should a Steam demo be." https://www.steampageanalyzer.com/blog/how-long-should-a-steam-demo-be (secondary synthesis)

Peer-reviewed research
- [S31] Andersen, E., O'Rourke, E., Liu, Y.-E., Snider, R., Lowdermilk, J., Truong, D., Cooper, S., Popović, Z. "The Impact of Tutorials on Games of Varying Complexity." CHI 2012. https://grail.cs.washington.edu/projects/game-abtesting/chi2012/ (author page and PDF opened; the ACM DL page returned 403)
- [S32] Linehan, C., Bellord, G., Kirman, B., Morford, Z., Roche, B. "Learning curves: analysing pace and challenge in four successful puzzle games." CHI PLAY 2014. https://doi.org/10.1145/2658537.2658695 (abstract via Semantic Scholar only; full text not opened; open copy listed at https://figshare.com/articles/journal_contribution/Learning_curves_analysing_pace_and_challenge_in_four_successful_puzzle_games/24338638)
- [S33] Kao, D. "The effects of juiciness in an action RPG." *Entertainment Computing*, 2020. https://doi.org/10.1016/j.entcom.2020.100359 (abstract via Semantic Scholar; full text not opened)
- [S34] Hicks, K., Gerling, K., Dickinson, P., Vanden Abeele, V. "Juicy Game Design: Understanding the Impact of Visual Embellishments on Player Experience." CHI PLAY 2019. https://doi.org/10.1145/3311350.3347171 (abstract via Semantic Scholar; full text not opened)
- [S35] Kahneman, D., Fredrickson, B. L., Schreiber, C. A., Redelmeier, D. A. "When More Pain Is Preferred to Less: Adding a Better End." *Psychological Science* 4(6), 1993. https://doi.org/10.1111/j.1467-9280.1993.tb00589.x (metadata and study design confirmed through a search summary; full text not opened)

Case studies (mostly secondary)
- [S37] Wikipedia. "Superliminal." https://en.wikipedia.org/wiki/Superliminal (secondary; cites Gamasutra 2014 "Road to the Student IGF", CMU 2014, PC Gamer 2014, Polygon 2015. The Gamasutra archive and Polygon could not be opened)
- [S38] Wikipedia. "Return of the Obra Dinn." https://en.wikipedia.org/wiki/Return_of_the_Obra_Dinn (secondary; cites Rock Paper Shotgun 2018-11-07, "How a book binds the Return of the Obra Dinn," which could not be opened, and Eurogamer 2017-11-02)
- [S39] Jonathan Bolding. "Take a picture, then walk into it, in this must-see game tech experiment." PC Gamer, 2020-01-04. https://www.pcgamer.com/take-a-picture-then-walk-into-it-in-this-must-see-game-tech-experiment/ (opened; the article does not use the name Viewfinder)
- [S40] Wikipedia. "Viewfinder (video game)." https://en.wikipedia.org/wiki/Viewfinder_(video_game) (secondary)
- [S41] Wikipedia. "Tunic (video game)," https://en.wikipedia.org/wiki/Tunic_(video_game) ; and Game Informer, "Tracing Threads: The Making Of Tunic," 2022-05-30, https://www.gameinformer.com/2022/05/30/tracing-threads-the-making-of-tunic (both opened)
- [S42] Wikipedia. "The Talos Principle 2." https://en.wikipedia.org/wiki/The_Talos_Principle_2 (secondary; demo status unverified)
- [S44] Wikipedia. "Vertical slice." https://en.wikipedia.org/wiki/Vertical_slice (secondary; cites Chandler, H. M., *The Game Production Toolbox*, 2019)

Not opened or unavailable: Devolver Digital contact page (HTTP 429); Indie Megabooth site (HTTP 500); Annapurna Interactive submissions (not reached); GDC Vault talks on demos and pitching (not reachable after the search budget ran out); Rock Paper Shotgun, Polygon and the archived Gamasutra article (fetch blocked); the BitSummit submission FAQ; Raw Fury's Dropbox pitch-deck template; the full GamesRadar article on giving away demos (truncated).

---

## Verification notes

Fact check run 2026-12-21 to 2026-12-22. 43 of the 44 listed sources were opened again (all but the Game Informer article in [S41], which carries no claim). Every cited source exists; none was invented. Nothing was deleted outright. The items below were wrong against their source and were corrected in place:

- **Quotes that were not verbatim:** Raw Fury's "a polished puzzle sequence" (not on the page; now a paraphrase); Indie Fund's "not a fancy trailer"; Valve's "is not a QA process" and "measure up to the real experience".
- **Next Fest rules [S9]:** there is no "shadow-drop" rule and no ban on Steam Playtest. The demo must be live before the fest starts; a Playtest during the fest is only discouraged.
- **Trailers [S14]:** gameplay-first is a strong recommendation, not a requirement; a visible HUD is "often beneficial"; viewers "may" watch muted; audio is 44 or 48 kHz.
- **Zukowski 2022 [S1]:** bots lowered the June 2022 medians. "About half" is this report's arithmetic. The 15 to 42 minute case also had balance changes. The "no game over 30 minutes" line conflicts with the post's own tier medians.
- **[S6]:** wrong title; the post names "sickos" and content creators, not curators or press.
- **Raw Fury [S22]:** the "required" list mixed two pages; "cannot guarantee more than once"; no mention of timestamps.
- **Viewfinder [S39]:** the PC Gamer piece never names Viewfinder. **Superliminal [S37]:** "4th highest post as of 2015".
- **BitSummit [S43]:** the May 2026 edition has already been held.
- **[S12]:** ineligibility for featuring is definite; the rules do not cover trailer end slates.
- **Andersen [S31]:** the measure is engagement, not learning; "experimenting is safe" is now flagged as inference.
- **[S44]:** Wikipedia does not give the term's origin.

**Marked (unverified):** the exact section list of presskit() [S25].

**Confirmed as written:** the benchmark figures in [S1] to [S7]; every Steam asset size; the Godot Movie Maker facts; Kepler's ranking; Indie Fund's terms; Lieu's 6 seconds, 90 seconds and social structure; Andersen's 45,000 players and percentages; Linehan's four findings; Kao's 3,018 players; Hicks's two studies; the Kahneman design; the Obra Dinn, Tunic and Talos Principle 2 history.

**Evidence quality:** length and conversion figures are self-reported developer surveys. The peak-end argument rests on a lab study of pain and is an analogy. The booth advice in §6 has no primary source. All 28 checklist items stay.
