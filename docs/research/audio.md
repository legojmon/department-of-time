# 시간 관리국 · Sound and music for atmosphere and puzzle feedback

Report key `audio`, 2026-12-21, for the showcase prologue (출근 → 교육실 3개 → 첫 납부 → 거울 앞 반전). Read-only; nothing in the repo was changed.

**Tags.** [P] primary source opened (developer talk page, developer interview, official docs, licence text). [S] secondary source opened (press, Wikipedia). [R] research, abstract read. [U] not opened (403, paywall, or the session's web-search budget ran out part-way); treat as a lead. **Proposal** marks my design choices.

**Scope.** Voice and music vendors (Suno Speech beta, Typecast, Supertone, CLOVA, Gemini TTS, prices) are in the sibling report `voice-music-options.md`. This report covers sound design, the dead-zone rule, the PA chain, adaptive music, SFX licences, and the AI licence clauses that decide what may ship. The two agree on OpenAI's shutdown date and on CapCut.

---

## 0. 요약

1. **Sound follows time, as colour does.** In a dead zone only the player (own ration, P2) and registered objects with time flowing through them make full sound. The transfer becomes the loudest, widest sound in the room, the audio twin of C22's beam.
2. **Frozen time is a held instant, not digital silence:** static room tone, no reverb tail, the outside world low-passed.
3. **No score in puzzle rooms** (The Witness). Music only at the title, the first 납부 and the mirror.
4. **Reward through the world's sound** (Portal 2): restored pipes sing; a restored room starts to ring again.
5. **The game listens to its sound** (INSIDE): PA lines wait for the reseat thud; music changes land on bar lines.
6. **Transfer = beam + object layer (past reversed, future time-lapsed, per `10-time-exchange` §5) + a mirrored pitch pair whose offsets sum to zero**, all driven by one progress value.
7. **The PA is a 40-year-old tape in a horn in concrete:** recorded dry, aged offline, placed through 2–3 real speaker emitters, ducking the rest.
8. **Korean announcement register** (subway 성우 style, 하십시오체, even and calm) carries the dry bureaucratic horror (C15).
9. **Licences decide sources:** CC0, Sonniss, Pixabay and own recordings are safe; CapCut's library and free-tier Suno or ElevenLabs output are not. BBC Sound Effects is treated as not usable until its terms have been read (the page could not be opened).
10. **OpenAI's three Speech models shut down on 2027-01-06** and require AI disclosure; scratch use only.

---

## 1. What the reference games teach

### 1.1 Playdead · Limbo and INSIDE (Martin Stig Andersen)

- GDC 2016 talk: game-to-audio communication is usually one-way; the game should "listen and adapt to the sound playing"; INSIDE is the talk's example for audio-driven gameplay and for death and respawn folded into the overall sound structure [P GDC Vault overview; P Game Developer write-up 2016-07-22, which repeats that overview; the talk video itself was not watched]. In INSIDE's shockwave sequence the music triggers the blast, and the interviewer reports parts of the score were re-recorded through a human skull's resonance [P/S Laced Records, 2020-10-29].
- Limbo: the director (Arnt Jensen, as relayed by Andersen) wanted to "emphasize silence and subtlety" in the ambiences; the sound moves along a continuum between representational and abstract; a naturalistic soundscape is turned into abstraction so that effects work as music; sounds were aged through tape recorders, wire recorders, spectral tools and convolution. Sounds are not normalised but kept at their expected in-game maximum, with analogue processing so that louder sounds also distort more; active mixing gives prominence to approaching obstacles and can silence what has been passed; the boy's footsteps vary about 15 dB in total with movement and ground material, before distance attenuation and active mixing [P Designing Sound, 2011-08-01]. The interview does not say that sound sources were kept ambiguous or hard to identify; an earlier draft of this report said so, and the claim was removed.

**For us.** Keep the PA, pipes and held tone hard to localise (this rests on the small Ekman & Kajastila study in section 2, not on the Limbo interview). Age ambience, PA and music through one "1980s tape" stage so the Bureau sounds like its own archive. When a pair is designated, duck ambience about 3 dB and lift the two targets' idle sounds (cabinet creak, cake tick). Make the first steps into a dead zone louder and closer than corridor steps. Start the success PA line only after the cabinet's reseat sound has ended.

### 1.2 Valve · Portal 2 (Mike Morasky)

- Music generated in real time from the player's actions, following the success of the incidental music in the Left 4 Dead series, and designed to build out as the player completes more of a puzzle; launching from an Aerial Faith Plate is the named example of a trigger [S Wikipedia, citing Wilde, GamesRadar 2011-04-13, which did not load]. The same Wikipedia article says Morasky meant the dynamic music as a reward for completing puzzles, citing Keighley's *The Final Hours of Portal 2*, which was not opened [S].
- Morasky imagined cheap chips as the "voice boxes for the puzzle mechanisms", aiming at corrupted, aged devices and avoiding obvious 8-bit music [P Plogue interview, ~2012].

**For us.** Every brass port gives one quiet tick under the reticle, with a timbre per object type (organic for consumables, metallic for mechanisms). Progress builds music only where the fiction allows: edu_01's pipes are cut, so nothing; in edu_04 each reconnected pipe adds a sustained tone until the room sits on a chord, which payment then drains. The T-01 is the one clean, modern timbre in an aged building (C21).

### 1.3 Remedy · Control

- Alanko recorded physical sources (a piano frame with its strings struck by a screwdriver and an Allen key, pieces of wood dragged across a garage floor, recordings made through tissue-paper rolls and buckets). He describes two separate voice-like recipes. For a background ambience in one piece he took a temp voice-over, removed the sibilants, pitched it down about two octaves and ran it through formant, pitch-mapping and random-delay processing. For the Board's sound he made a version with a plugin that emulates a Commodore 64's audio playback, which he calls a way to represent something "just barely human". The article does not link the two, and it does not describe the shipped Board voice chain. Music by Alanko and a second composer went through Wwise, split into pieces under rules, and responds to gameplay events and battle pace [P Game Developer Q&A by Chris Kerr, 2019-10-05]. Andersen says of Control that he sometimes cannot tell music from ambience [P Laced Records 2020].
- Pages on Control's room acoustics list topics only [S A Sound Effect 2019; S alanwake.info 2025; neither was re-opened in the fact-check (unverified)]; I found no primary account of its reverb systems.

**For us.** Record the Bureau (stamp on paper, steel drawers, fluorescent starter, brass fittings, typewriter carriage) and build drones and stingers from it; layer these into any Suno track so the music seems to come from the building. Keep both of Alanko's recipes (the pitched-down, de-essed voice bed and the C64-style playback emulation) as starting points for later "edited" PA lines and the 국장 (O5).

### 1.4 Thekla · The Witness

- Blow left out music (the post says there is almost none) because a score not coming from the world would be "a layer of insulation that you have to hear through" [P the-witness.net, 2015-11-19; wording confirmed on the primary page and in S Kill Screen].
- Lackey: about 95% of what players hear is footsteps and ambience; nearly all ambiences self-recorded for uniformity; one shoe, one mic technique; foley-stage footsteps had too much room tone and reverberation; the mix shifts slightly with every step; a temple bed used monk chant stretched with Paul Stretch [P Game Developer, 2016-01-26].

**For us.** No score in edu_01–03: the cake's crackle *is* the feedback. Record footsteps on terrazzo, concrete, grating and linoleum the same way, dry. Build the dead-zone floor from a stretched or spectrally frozen corridor recording: 16:47, held.

### 1.5 Rewind audio

- Blow chose Braid's tracks partly because they sounded "different and interesting" reversed [S Wikipedia citing Tong, GameSpot 2008-09-28; GameSpot 403, so the wording is Wikipedia's]. His GDC 2010 rewind talk exists; its GDC Vault overview covers storing and replaying game state and does not mention audio [P overview only].
- An MSc project surveying Blinx, Timeshift, Grid 2, Sands of Time, Rewind and Stretchmo found a shared shape in most of them (start impact, loop, return sound) and, in some (Blinx is the named case), action sounds that are not reversed or not in sync. Fix: timestamp each reversible sound, compute reversed trigger times, start interrupted sounds from the mirrored offset, match speed to reversal rate [P T. Inácio, Leeds Beckett; a student proof of concept in Unreal Engine 4 Blueprints, not a shipped game and not peer-reviewed].

**For us.** Our transfer runs at one locked rate (12 h/s in edu_01), so author the intended solution's sounds to its exact length (cabinet −2 days and cake +2 days = 4 s of F-hold) and drive both from the same progress value. Use the three-part shape (couple, run, clamp) and resume partial holds from their offset.

---

## 2. Research: immersion, fear, feedback

- **Sound and experience.** Nacke, Grimshaw & Lindley (2010) switched sound and music on and off in an FPS mod: sound had a significant main effect on all GEQ dimensions; sound and music interacted on tension and flow; whole-session EMG and EDA showed no significant effect, so they recommend event-related measures [R, abstract confirmed]. The 2008 preliminary paper's abstract describes the setup and a hypothesis and gives no specific findings [R]. *Weight:* one study; its self-report effects were significant, and measurable arousal over a session was not shown. Judge our mix by questionnaires and event-level reactions, not "is it scarier overall".
- **Fear and localisation.** Ekman & Kajastila (2009, AES): with 8 participants, a sound was rated scarier when its source was hard to localise [R, AES abstract via search; full text not opened]. Asutay & Västfjäll (2015, *Emotion*) report that sounds behind the listener were localised faster and induced stronger negative emotions than sounds in front [R, abstract on the Chalmers page]; the sample size of 36 and the "small effect" given in an earlier draft are not in that abstract (unverified). Both are small lab studies, and neither tested a game. Treat this as a plausible lead, not as established. **For us:** horror sounds come from behind or from nowhere; the cabinet's 40-year creak in edu_01 plays once from behind while the player faces the mirror.
- **Interface sound.** Gaver (1986) proposed auditory icons (everyday sounds for interface events); Blattner, Sumikawa & Greenberg (1989) proposed earcons (abstract motifs) [citations confirmed, full texts not opened; the one-line definitions are the standard ones (unverified against the full text)]. These are design frameworks, not evidence that one kind works better. **For us:** auditory icons for anything physical (stamp, brass tap, ratchet); earcons only for system states (invalid target, container full, range break), so the abstract sounds read as "the Bureau's system speaking".
- **Equal and opposite.** Shepard (1964, *JASA* 36(12)) described tones that seem to rise or fall endlessly [citation confirmed, full text not opened (unverified against the full text)]. Nothing in the literature read here tests whether listeners hear a mirrored pair as "balanced"; that is a design bet to playtest. **Proposal:** the T-01's ledger pair is a two-voice Shepard–Risset glide, past falling and future rising at one rate around one centre, offsets summing to zero: Σ Δt = 0 you can hear, and never out of range.
- Not opened, so no findings reported: Collins, *Game Sound* (MIT Press 2008); Jørgensen, "Left in the dark" (2008); Klimmt et al. (2019, *Media Psychology*); Tan, Baxa & Spackman (2010, *IJGCMS*) [U].

---

## 3. Room tone and reverb zones

**Engine facts [P Godot docs].** `Area3D` can override the bus and send to a reverb bus (`reverb_bus_enabled`, `reverb_bus_name`, `reverb_bus_amount`, `reverb_bus_uniformity`); `AudioStreamPlayer3D.area_mask` selects which areas apply. `AudioStreamPlayer3D` has a distance low-pass (`attenuation_filter_cutoff_hz`, default 5000), `max_distance` (culls mixing), `max_polyphony`. `AudioEffectReverb` exposes room size, damping, spread, high-pass, dry, wet and predelay (20–500 ms). Silent buses switch off automatically; when a bus is renamed, players that referenced it lose the reference and output to Master (the docs do not mention a warning). Wwise's rooms-and-portals model is a common reference point [U, Audiokinetic listing, not opened (unverified)]; I found no portal-based sound propagation in the Godot audio docs read here, so doors are faked.

**For us (Proposal).** High ceilings (C19) justify long tails in the lobby, medium in corridors, short in offices, none in dead rooms. Every live zone has a bed of HVAC, fluorescent buzz and pipe hum; Korean mains is 60 Hz, so magnetic-ballast buzz sits at 120 Hz and harmonics (general electrical knowledge, not sourced in this report). At each live-to-dead door, one 3D player at the gap plays the corridor bed through a low-pass (closed about 600 Hz, open about 4 kHz) tweened on door state: the only leak into a dead room.

---

## 4. 사구역의 소리 · What frozen time sounds like

The world doc says sound turns 먹먹 at the threshold; the style bible freezes film grain; C7 forbids drawing a bubble, so no membrane "whoosh" either.

**Logic (Proposal).** Dead air has no time, so it neither carries nor rings. The player has a ration, so their body and tool sound normally, close and dry. Registered objects sound only while time flows through them.

1. **Never digital silence.** The floor is the corridor bed at 16:47, stretched or spectrally frozen; level just audible on laptop speakers.
2. **No movement in the floor:** no modulation, no loop seam.
3. **No reverb on world sounds** (send wet ≤ 0.05, high damping). The corridor rang; this room does not.
4. **Outside low-passed:** World and Ambience to about 2–2.5 kHz, HVAC and buzz out, over 300–500 ms. Foley and Tool untouched.
5. **The player is close and dry:** no reverb send, a little more low end.
6. **Sound returns where time goes:** during a transfer both targets get full-bandwidth, wide, reverberant sound, then fall silent on release.
7. **Leaks only from live zones:** the door leak and the PA through it.
8. **Restoring a room un-freezes it** (edu_04): the held tone drifts down and away over about 1.5 s, dust settles softly, reverb fades in over about 1 s, HVAC returns.
9. **No heartbeat by default** (cliché, wrong for C15); breath only, after the player has stood still a while (Decision 4).

---

## 5. 안내 방송 · The PA voice

**Korean norms.** 성우 are traditionally recruited through broadcaster open calls (공채); game actors usually record alone from their own lines [S ko.wikipedia "성우"]. 강희선 (TBC 10기, counted as KBS 15기) is listed as the voice of Seoul subway announcements 1996–2025, Busan 1999–2025 and Korail trains and platforms 2010–2019 [S ko.wikipedia "강희선"; the same page records that she died on 2026-07-04]: the shared Korean reference for "announcement". She is cited only as a reference for the register, not as a voice to copy. Script in 하십시오체, standard accent, gently falling sentence ends, clear pauses, no emotion. **Proposal:** 1.2–1.5 s pause inside joke lines: "잘하셨습니다." [pause] "케이크는 귀하의 것이었습니다."

**Chain (Proposal).**
- **A. Record** dry, close, 48 kHz; keep the clean master for the trailer and re-processing.
- **B. Tape (offline):** the voice is the first 총무과장's 40-year-old recording, so high-pass ~150–200 Hz, low-pass ~6–7 kHz, saturation, slow wow and flutter, light hiss, faint 60 Hz hum, mono. Bake into shipped files.
- **C. Horn:** band ~400 Hz–4 kHz, presence near 2 kHz, light overdrive. Godot's `AudioEffectDistortion` (CLIP, ATAN, LOFI, OVERDRIVE, WAVESHAPE) is documented as simulating a "saturated device or speaker" if live variants are needed [P].
- **D. Room:** 2–3 ceiling `AudioStreamPlayer3D`s play the same file, each delayed by distance ÷ 343 m/s, into the zone reverb: worldizing in the engine, Walter Murch's technique of re-recording through a speaker so sound seems to exist "in real space" [S filmsound.org].
- **E. Mix:** compressors with `sidechain` = PA on Music and Ambience duck 4–6 dB; a queue prevents overlapping lines and holds lines during a transfer.

Later "unscripted" lines (O5) get a different hiss, a different room and the Board-style processing; audible only to someone listening for it.

**Who speaks.** Vendor detail is in the sibling report. From the sound-design side, a clean human read (a 성우, the owner or a friend) through this chain will sound more like the Bureau than a perfect TTS read, and avoids disclosure and shutdown issues. OpenAI's guide requires telling players "the TTS voice they are hearing is AI-generated" and lists gpt-4o-mini-tts, tts-1 and tts-1-hd as shut down on 2027-01-06 [P]. GLaDOS shows the hybrid route: a human imitating a processed synthetic voice, then processed further [S Wikipedia].

---

## 6. Interface sounds and adaptive music

**UI.** `20-ui-typography` §4: title screen has fan and distant PA only, and the stamp is the only UI effect. Keep that for every menu; Godot 4.8 themes can carry sounds [P repo `architecture.md`, which cites the 4.8 release page and notes the feature was not tested], routed with **Audio > Buses > GUI Theme Bus** [P Godot audio-buses doc]. **Proposal:** the barcode meter (C21) ticks quietly once per bar, stepping up in pitch on the future side and down on the past side. Earcons: invalid target ("접속구 없음") = ricochet + dry falling two-note buzz; container full = dull thunk + short strain; range break = cable snap; each under 300 ms.

**Music engine [P Godot docs].** `AudioStreamInteractive` holds clips and a transition table: start immediately, next beat, next bar or clip end; enter at same position, start or previous position; fade in, out, cross or automatic; filler clips; auto-advance and return-to-hold. `AudioStreamSynchronized` plays up to 32 sub-streams in sync with per-stream volume (layering with it is my inference).

**Plan (Proposal).**

| Cue | Where | What |
| --- | --- | --- |
| M1 Title | after the prologue's 반납 blackout | Sparse bed (Suno) layered with Bureau recordings |
| M2 First 납부 | edu_04 | Diegetic pipe chord swells, score enters on the next bar, ends as the room turns grey |
| M3 Mirror | final beat | One sustained tone that cuts out when the reflection is seen |

**Sync [P Godot docs].** True playback time = `get_playback_position() + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()`; it can jitter, and the docs say the default mix settings should not need changing. Use it for M2 (grey on the downbeat) and the PA-after-reseat timing. Transfer input feedback never waits for music.

---

## 7. The transfer · 과거 쪽과 미래 쪽

| Layer | Past side (blue) | Future side (orange) | Driven by |
| --- | --- | --- | --- |
| Designate | Latch + short falling motif (LMB) | Latch + short rising motif (RMB) | input |
| Preview ghost (잔상) | none | Faint filtered pre-echo of the end-state sound while aimed | aim |
| Couple | Gear-mesh impact: two clocks engaging (law 3's "톱니") | same | F down |
| Beam | Crackle loop, irregular zaps, wide; energy toward the gun | Same crackle; energy away from the gun | progress |
| Object | Event reversed. Cabinet: papers sliding back, groan reversed, ending on the reversed impact (the fall un-happens) | Process time-lapsed. Cake: cream slumping, drying crackle, fine cracks | progress |
| Ledger pair | Shepard–Risset glide falling | Mirror glide rising | rate |
| Meter | Ticks stepping down | Ticks stepping up | ms moved |
| Clamp | Dry ratchet lock | same | F up |

**Rules (Proposal).**
- **Equal level:** past and future stems within about 1 LU; neither side "wins".
- **One clock:** every progress layer reads transferred ms; edu_01's intended solution is authored as exactly 4 s per side; other amounts seek by progress.
- **Partial holds resume** from their offset after a 10–20 ms release fade [method from Inácio, P]; Q plays layers the other way from that offset.
- **Bake reversed files.** `AudioStreamWAV` can loop backwards (`LOOP_BACKWARD`, `LOOP_PINGPONG`) [P], fine for beds, but one-shots ending on a precise reversed impact are cleaner baked.
- **Container full:** the wall clock at 12 h stops the future layer with the "full" earcon, a 0.3 s strain, then the clamp: "그릇이 다 찼다" without text.
- **Reset (R):** a room-wide tape-rewind whirr, every object layer reversed fast from its offset, then a 반려 stamp: the same law, undone.
- **납부 (edu_04):** all idle sounds and the pipe chord pull into one rising intake toward the payment port, then cut; what remains is clean HVAC with no creak, flicker or rattle. The 견본 주택 is heard as the absence of wear.

---

## 8. Audio bible for the showcase

### 8.1 Bus layout (`default_bus_layout.tres`)

| Bus | Into | Effects | Notes |
| --- | --- | --- | --- |
| Master | out | Hard limiter | nothing else |
| Music | Master | Compressor, sidechain PA | M1–M3 only |
| PA | Master | trim EQ | files pre-processed |
| World | Master | Low-pass (dead-zone cutoff, tweened) | parent of Ambience and SFX_World |
| Ambience | World | Compressor, sidechain PA | beds, pipes, door leaks, held tone |
| SFX_World | World | none | props, doors, object layers |
| Foley | Master | none | player; never dead-zone filtered |
| Tool | Master | none | T-01, beam, ledger pair |
| UI | Master | none | stamp, paper, meter; GUI Theme Bus |
| Rev_Hall / Rev_Corridor / Rev_Office | Master | Reverb large / medium / small | lobby / B1 corridors and PA / offices; active transfer targets use Rev_Office |
| Rev_Dead | Master | Reverb, wet ≤ 0.05, high damping | dead rooms |

On the Ryzen 5 4500U, audio is CPU work: keep reverbs to these buses, set `max_distance` everywhere, cap polyphony, Ogg Vorbis for loops and music, WAV or QOA (supported by `AudioStreamWAV` [P]) for one-shots, and profile the audio thread during a transfer.

### 8.2 Ambience per zone

| Zone | Bed | Accents | Reverb |
| --- | --- | --- | --- |
| Title, empty lobby | Large fan, 120 Hz buzz, far PA | Countdown display (소진까지) ticking once a second | Hall |
| 총무과 | Office HVAC, buzz | Stamps, paper, passing clones ("처음 뵙겠습니다") | Office |
| B1 corridor | HVAC, buzz, warm pipe hum in the walls | 3-horn PA, distant doors | Corridor |
| Dead room (edu_01–03) | Held 16:47 tone | Door leak, player, transfer | Dead |
| Restored room (edu_04) | Tone releases, HVAC, pipe chord | Dust settling, pipe gurgle | Office |
| Paid room | Clean HVAC only | none | Office, drier |

### 8.3 Transfer, dead zone, PA

Transfer: section 7. Blue falls inward, orange rises outward, one rate, equal level; the beam is the widest sound in a dead room and stops dry. Dead zone: section 4, rules 1–9. PA: section 5, A→E; in dead rooms only through the door leak, low-passed to about 3 kHz.

### 8.4 Cue list · `edu_01` (제1교육실 "값")

| # | Trigger | Sound | Bus |
| --- | --- | --- | --- |
| E01 | Corridor approach | Live bed, pipe hum, door leak ahead | Ambience |
| E02 | Threshold | 300–500 ms: HVAC and buzz out, low-pass closes, Rev_Dead on, held tone up, first dry steps | Ambience, World, Foley |
| E03 | 1 s after E02 | PA through the door: "첫 과제입니다. 출구로 나가십시오. 이 방에는 흐르는 시간이 없습니다. 방 안에서 찾으십시오." | PA |
| E04 | Facing the mirror | Cabinet creak once, from behind | SFX_World |
| E05 | Reticle on a port | Brass tick + type timbre | UI |
| E06 | LMB cabinet / RMB cake | Designate past / future | Tool |
| E07 | Aiming at designated cake | Preview ghost | SFX_World |
| E08 | F down | Couple → beam → object layers → ledger pair → meter | Tool, SFX_World, UI |
| E09 | F up mid-way | Clamp; resume from offset | Tool |
| E10 | Clock reaches 12 h | Full earcon, strain, clamp | Tool, UI |
| E11 | Cabinet upright | Reversed fall ends at wall contact; 0.5 s of held tone | SFX_World |
| E12 | After E11 ends | PA: "잘하셨습니다." [pause] "케이크는 귀하의 것이었습니다." | PA |
| E13 | R held 1 s | Rollback whirr + 반려 stamp | Tool, UI |
| E14 | Shot at a wall | Ricochet + "접속구 없음" | Tool, UI |
| E15 | Beam past 12 m | Cable snap | Tool |
| E16 | Exit door opened | Handle; corridor floods in as the leak opens; reverb returns | SFX_World, Ambience |
| E17 | Exit threshold | Reverse of E02 | Ambience |

No music in edu_01.

### 8.5 Sourcing and licences

**Libraries**

| Source | Decisive clause or status | Use |
| --- | --- | --- |
| Freesound CC0 | CC0 deed: use "even for commercial purposes, all without asking permission" [P]. FAQ: under CC0 you just cannot claim authorship; CC BY needs credit; BY-NC bars earning money; "Free Cultural Works" filter = CC BY or CC0 [P] | Yes; CC BY with credits; never BY-NC |
| Sonniss GDC bundles | "Licensee may use and modify the licensed sound effects for personal and commercial projects", no attribution, games named; no supplying them as sound effects or selling as-is; no AI training; v2.0 effective 2026-08-27, earlier downloads under the version of their date [P] | Yes; log download dates |
| Pixabay | No attribution; may modify; no "Standalone" sale or distribution; check third-party rights [P]. The summary page says nothing specific about music or sound effects, so read the full Content License before using audio | Yes, after reading the full licence |
| Kenney | 403 [U]; said to be published CC0 (unverified) | After reading the pack's licence file |
| OpenGameArt | 403 [U]; licence per asset | CC0 assets only |
| BBC Sound Effects | Fetch blocked [U]; said to allow personal, educational and research use only (unverified) | No, until the terms are read |
| CapCut library | ToS 2026-04-15, section 10: "NO RIGHTS ARE LICENSED WITH RESPECT TO SOUND RECORDINGS AND THE MUSICAL WORKS" embodied in them, except what the Terms and the separate CapCut Materials License Agreement expressly grant [P]. That agreement was not read | No, in build or trailer; editor only (the conservative reading) |
| Own recordings | ours | Priority for signature sounds |

**AI tools**

| Tool | Decisive clause | Consequence |
| --- | --- | --- |
| ElevenLabs TTS and SFX | ToU (2026-10-09) §1(c): free users "may only use the Services for non-commercial purposes"; paid users may use them commercially; you retain Output rights (§4(c)) [P]. "Commercial License" from Starter; SFX 200 credits per generation, or 40 per second with a manual duration [P pricing] | Paid plan only; confirm the owner's plan |
| Eleven Music | Music terms (2026-10-09), Free to Business: "All online and offline commercial use permitted, except film, TV, radio, and Studio Games". A Studio Game excludes an Indie Game, defined as under $500k revenue for the game since release and under $1M for the developer in its last financial year. Free to Pro are for individual use only. Free requires attribution and cannot download. "Music Streaming Distribution" (putting Output on a music streaming platform) is prohibited on Free and Starter and permitted from Creator [P]. The general ToU makes Free non-commercial; follow the stricter rule | Indie game on Starter or above. Releasing the soundtrack on music streaming platforms needs Creator or above. A trailer falls under the general media-rights row, not the streaming clause; the terms do not define "film" or "TV", so whether an online trailer counts is not settled by the text |
| Suno | Terms (eff. 2026-09-03): free users "will only use such Outputs for your lawful, personal and non-commercial purposes"; Pro/Premier get Suno's rights assigned; commercial use only for Output downloaded through an approved channel; keep watermarks and metadata; silent on upgrading old free songs [P] | Generate finals while on Pro/Premier; regenerate anything made on Free |
| OpenAI TTS | Disclosure duty; shutdown 2027-01-06 [P] | Scratch only; archive before then |

**Provenance.** One CSV row per shipped file: path, source URL, author, licence or tier, date, prompt, edits (the sibling report proposes the same sidecar). Credits list CC BY authors and any AI voice; Steam's AI disclosure covers shipped AI sound [P repo `imagegen.md`].

**Record ourselves (Proposal):** stamp on paper on a steel desk; steel drawers and a cabinet tipped and dragged (edu_01's reversed fall); a fluorescent fixture with starter; brass fittings; paper; a real cake (cream, dry sponge); one-shoe footsteps on terrazzo and concrete; a concrete stairwell for the corridor bed and its frozen version.

---

## 9. Disagreements and open points

- **Music in puzzles:** none (The Witness) versus reward (Portal 2) versus driver (INSIDE). Here: no score in observation rooms, diegetic reward, score at story beats.
- **Realism:** a truly frozen room might be silent, but total silence on laptop speakers reads as a crash and kills the contrast that makes the transfer loud; the held tone is a stylisation.
- **Evidence weight:** practitioners describe their own games; the studies are small or self-report only. Playtests decide.
- **Unverified this session:** Jørgensen, Collins, Klimmt et al., Tan et al., BBC and Kenney licence pages, Braid's rewind audio, Control's acoustics.

---

## 10. Checklist for 시간 관리국

1. `default_bus_layout.tres` has exactly the 8.1 buses; no sound plays directly on Master.
2. No clipping on Master during a 10-minute showcase run.
3. Within 0.5 s of an edu_01 threshold: World low-pass ≤ 2.5 kHz, HVAC and buzz ≤ −80 dB, Rev_Dead active.
4. The same footstep sample peaks identically on Foley inside and outside a dead zone.
5. In edu_01 the Master output never stays below −70 dBFS for more than 1 s.
6. The held tone has no audible seam or modulation over a 2-minute recording.
7. A dropped object in a dead room has no tail over 150 ms; in the corridor it does.
8. Couple and beam start within one frame plus output latency of the F press (logged).
9. Past and future stems measure within ±1 LU.
10. Logged ledger-pair pitch offsets sum to 0 every frame.
11. Releasing F stops all transfer layers within 30 ms with the clamp; no tail in dead rooms.
12. A second press after a partial release resumes object layers from their offsets.
13. The 2-day solution yields exactly 4 s of object sound per side, the reversed impact landing on the wall-contact frame.
14. The wall clock as future target triggers the full earcon at 12 h and halts the transfer.
15. Shooting a wall plays ricochet + "접속구 없음" within 50 ms and never the couple sound.
16. Beam beyond 12 m plays the snap and clears the pair.
17. R plays rollback + 반려; the ledger total is unchanged.
18. The success PA line starts only after the reseat sound ends; PA lines never overlap.
19. PA ducks Music and Ambience 4–6 dB and releases within 1 s.
20. In dead rooms the PA comes only from the door position, low-passed ≤ 3 kHz.
21. Every PA line has Korean and English subtitles within 100 ms of its start.
22. No Music bus activity in edu_01–03; M1–M3 transitions land on bar lines.
23. edu_04: valve restore releases the held tone and fades reverb in over ≥ 1 s; after 납부 no creak, flicker or rattle sounds remain.
24. Title screen plays only fan, distant PA and stamp.
25. Every 3D player has `max_distance`; at most 32 voices at once in edu_01.
26. A 10-minute soak on the 4500U laptop has no dropouts, and transfers do not raise frame time.
27. Every shipped audio file has a provenance row.
28. The provenance filter finds zero BY-NC, BBC, CapCut-library, Suno-free or ElevenLabs-free files in build or trailer. Any Eleven Music track was made on Starter or above (Creator or above if the soundtrack goes on music streaming platforms), and any Pixabay audio has a note that the full Content License was read.
29. If any TTS ships, credits and the Steam disclosure say so, and OpenAI lines were archived before 2027-01-06.
30. Playtest: at least 4 of 5 players, asked what holding F did, describe one thing improving while another worsened without citing the HUD.

---

## Sources

Accessed 2026-12-21. Tags as above.

**Games and practitioners.**
1. Andersen, "A Game That Listens: The Audio of INSIDE", GDC 2016. https://gdcvault.com/play/1023731/A-Game-That-Listens-The [P]
2. Game Developer (no byline), "Video: Designing the audio for Inside, a game that listens", 2016-07-22. https://gamedeveloper.com/audio/video-designing-the-audio-for-i-inside-i-a-game-that-listens [P; it repeats the GDC Vault overview text]
3. Designing Sound, "Limbo: exclusive interview with Martin Stig Andersen", 2011-08-01. https://designingsound.org/2011/08/01/limbo-exclusive-interview-with-martin-stig-andersen/ [P]
4. Designing Sound, "GDC Vault releases Martin Stig Andersen's INSIDE GDC talk", 2016-07-27. https://designingsound.org/2016/07/27/gdc-vault-releases-martin-stig-andersons-inside-gdc-talk [S]
5. Quillfeldt, T., "Control & LIMBO composer Martin Stig Andersen finds beauty inside the darkness", Laced Records, 2020-10-29. https://www.lacedrecords.com/blogs/blog/interview-control-inside-composer-martin-stig-andersen [P for Andersen's quoted remarks; S for the article's own narration, which is where the skull detail appears]
6. Andersen, talks list. https://martinstigandersen.com/talks [P]
7. Audiokinetic, "INSIDE: Game Audio Using Wwise". https://www.audiokinetic.com/en/blog/inside-game-audio-using-wwise [U]
8. Plogue, "An interview with Mike Morasky", ~2012. https://plogue.com/mike-morasky.html [P]
9. Wilde, GamesRadar Morasky interview, 2011-04-13. https://www.gamesradar.com/portal-2s-dynamic-music-an-interview-with-composer-mike-morasky-and-five-tracks-to-listen-to-now/ [U]
10. Wikipedia, "Music of Portal 2". https://en.wikipedia.org/wiki/Music_of_Portal_2 [S]
11. Kerr, C., "Q&A: How composer Petri Alanko created the otherworldly score for Control", Game Developer, 2019-10-05. https://gamedeveloper.com/audio/q-a-how-composer-petri-alanko-created-the-otherworldly-score-for-i-control-i- [P]
12. A Sound Effect, Control dev diaries, 2019. https://www.asoundeffect.com/control-remedy-sound , https://www.asoundeffect.com/control-game-audio [S]
13. alanwake.info, Remedy livestream recap, 2025-10-27. https://www.alanwake.info/2025/10/27th-october-2025-rewatch-last-weeks.html [S]
14. Blow, "On Music, Sound Effects, Story", 2015-11-19. http://the-witness.net/news/2015/11/on-music-sound-effects-story/ [P]
15. Kill Screen (byline "Chloi"), "The Witness won't have music, and for good reason", 2015-11-20. https://www.killscreen.com/the-witness-wont-have-music-and-for-good-reason/ [S]
16. Game Developer (staff, no byline), "The minimalist sound design of The Witness", 2016-01-26. https://gamedeveloper.com/audio/the-minimalist-sound-design-of-i-the-witness-i- [P; interview with Andrew Lackey]
17. Wikipedia, "Braid (video game)" (cites Tong, S., "Spot On: The music of Braid", GameSpot, 2008-09-28). https://en.wikipedia.org/wiki/Braid_(video_game) [S]; GameSpot https://www.gamespot.com/articles/spot-on-the-music-of-braid/1100-6197644/ [U]
18. Blow, "The Implementation of Rewind in Braid", GDC 2010. https://gdcvault.com/play/1012210/ [overview read; it does not mention audio; talk not watched]
19. Inácio, T., "An Alternate Approach To Time-Reversal Game Audio", MSc final project (Sound and Music for Interactive Games), Leeds Beckett University. https://time-reversal.boomla.net [P; student project, not peer-reviewed]
20. Filmsound.org, "Worldizing". https://filmsound.org/terminology/worldizing.htm [S]
21. Wikipedia, "GLaDOS". https://en.wikipedia.org/wiki/GLaDOS [S]
22. 위키백과, "성우". https://ko.wikipedia.org/wiki/성우 [S]
23. 위키백과, "강희선". https://ko.wikipedia.org/wiki/강희선 [S]

**Research.**
24. Nacke, Grimshaw, Lindley, "More than a feeling", *Interacting with Computers* 22(5):336–343, 2010, doi:10.1016/j.intcom.2010.04.005. https://ub-ir.bolton.ac.uk/esploro/outputs/journalArticle/More-than-a-feeling-Measurement-of/999710108841 [R]
25. Grimshaw, Lindley, Nacke, "Sound and immersion in the first-person shooter", Audio Mostly 2008. https://ub-ir.bolton.ac.uk/esploro/outputs/conferencePaper/Sound-and-immersion-in-the-first-person/999313908841 [R]
26. Ekman, I., Kajastila, R., "Localisation Cues Affect Emotional Judgements – Results from a User Study on Scary Sound", AES 35th International Conference: Audio for Games, London, 2009. https://www.aes.org/e-lib/browse.cfm?elib=15177 [R, abstract via search; full text not opened]
27. Asutay, E., Västfjäll, D., "Attentional and emotional prioritization of the sounds occurring outside the visual field", *Emotion* 15(3):281–286, 2015, doi:10.1037/emo0000045. https://research.chalmers.se/en/publication/211514 [R, abstract read; sample size not stated there]
28. Shepard, "Circularity in Judgments of Relative Pitch", *JASA* 36(12):2346, 1964, doi:10.1121/1.1919362 [citation confirmed; full text not opened]
29. Gaver, "Auditory Icons: Using Sound in Computer Interfaces", *Human-Computer Interaction* 2(2):167–177, 1986, doi:10.1207/s15327051hci0202_3 [citation confirmed; full text not opened]
30. Blattner, Sumikawa, Greenberg, "Earcons and Icons: Their Structure and Common Design Principles", *Human-Computer Interaction* 4(1):11–44, 1989, doi:10.1207/s15327051hci0401_1 [citation confirmed; full text not opened]
31. Collins, *Game Sound*, MIT Press, 2008. https://mitpress.mit.edu/9780262033787/game-sound/ [U]
32. Jørgensen, "Left in the dark: playing computer games with the sound turned off", 2008 [U]
33. Klimmt et al., *Media Psychology*, 2019, doi:10.1080/15213269.2018.1507827 [U]
34. Tan, Baxa, Spackman, *IJGCMS* 2(3), 2010, doi:10.4018/jgcms.2010070101 [U]

**Engine (Godot docs, stable).**
35. AudioStreamInteractive https://docs.godotengine.org/en/stable/classes/class_audiostreaminteractive.html [P]
36. AudioStreamSynchronized https://docs.godotengine.org/en/stable/classes/class_audiostreamsynchronized.html [P]
37. Area3D https://docs.godotengine.org/en/stable/classes/class_area3d.html [P]
38. AudioStreamWAV https://docs.godotengine.org/en/stable/classes/class_audiostreamwav.html [P]
39. AudioStreamPlayer3D https://docs.godotengine.org/en/stable/classes/class_audiostreamplayer3d.html [P]
40. Audio buses https://docs.godotengine.org/en/stable/tutorials/audio/audio_buses.html [P]
41. AudioEffectDistortion https://docs.godotengine.org/en/stable/classes/class_audioeffectdistortion.html [P]
42. AudioEffectReverb https://docs.godotengine.org/en/stable/classes/class_audioeffectreverb.html [P]
43. Sync with audio https://docs.godotengine.org/en/stable/tutorials/audio/sync_with_audio.html [P]
44. Audiokinetic, reverb zones. https://blog.audiokinetic.com/en/reverb-zones/ [U]
44a. AudioEffectCompressor (`sidechain`: the bus used for threshold detection, i.e. ducking) https://docs.godotengine.org/en/stable/classes/class_audioeffectcompressor.html [P; added by the fact-check]
44b. AudioEffectHardLimiter (`ceiling_db` default -0.3) https://docs.godotengine.org/en/stable/classes/class_audioeffecthardlimiter.html [P; added by the fact-check]

**Licences and terms.**
45. CC0 1.0 deed https://creativecommons.org/publicdomain/zero/1.0/ [P]
46. Freesound FAQ https://freesound.org/help/faq/ [P]
47. Sonniss GDC bundle licence v2.0 https://sonniss.com/gdc-bundle-license/ [P]
48. Pixabay licence summary https://pixabay.com/service/license-summary/ [P]
49. Kenney https://kenney.nl/support [U]
50. OpenGameArt FAQ https://opengameart.org/content/faq [U]
51. BBC Sound Effects licensing https://sound-effects.bbcrewind.co.uk/licensing [U]
52. ElevenLabs Terms of Use https://elevenlabs.io/terms-of-use [P]
53. ElevenLabs Pricing https://elevenlabs.io/pricing [P]
54. Eleven Music terms https://elevenlabs.io/music-terms [P]
55. Suno Terms https://suno.com/terms [P]
56. OpenAI TTS guide https://developers.openai.com/api/docs/guides/text-to-speech [P]
57. CapCut Terms of Service https://www.capcut.com/clause/terms-of-service [P]

**Repo (read-only).** `docs/story/00–03`; `docs/design/10` §5, `11`, `20` §3–4, `30`; `docs/art/style-bible.md`; `docs/DECISIONS.md` (C14–C22, P2, P28–P30); `docs/tech/research/architecture.md`; `docs/tech/research/imagegen.md`.

---

## Verification notes

Fact-check pass, 2026-12-22. 43 of the 57 original source entries were re-opened, plus two Godot class pages that were missing from the list: the GDC Vault and Game Developer pages for Andersen's talk, the Designing Sound Limbo interview, the Laced Records interview, the Plogue interview, Wikipedia on the music of Portal 2, Braid and GLaDOS, the Alanko Q&A, Blow's post and the Kill Screen article, the Lackey interview, Inácio's project page, the GDC Vault entry for Blow's rewind talk, the Bolton repository records for both Nacke/Grimshaw/Lindley papers, the AES abstract (via search), the Chalmers record, the Shepard, Gaver and Blattner citations, nine Godot doc pages, the CC0 deed, the Freesound FAQ, the Sonniss, Pixabay, ElevenLabs (terms, music terms, pricing), Suno, OpenAI and CapCut pages, filmsound.org, the two Korean Wikipedia pages, and the repo docs the report cites. No cited source turned out to be invented. Every checked quote is verbatim and under 15 words. All dated licence terms (Sonniss v2.0 of 2026-08-27, ElevenLabs 2026-10-09, Suno effective 2026-09-03, CapCut 2026-04-15, OpenAI shutdown 2027-01-06) match the live pages.

Corrected in place:

1. **Limbo, "sources kept ambiguous".** Not in the Designing Sound interview. Removed, and replaced with what the interview says (a continuum between representational and abstract sound). The "hard to localise" action item now points to the Ekman & Kajastila study as its only support. The 15 dB footstep figure is a total range from movement and ground material, not "by context".
2. **Control, the Board's voice.** The report merged two passages. The temp voice-over chain (sibilants removed, about two octaves down, formant, pitch and delay processing) was for a background ambience. The Board's sound is a separate passage about a C64 playback-emulation plugin. Rewritten; the action item now keeps both recipes without calling either "the Board recipe". "Paper tubes" are tissue-paper rolls in the article.
3. **Portal 2 music.** "Built on Left 4 Dead's system" overstated Wikipedia, which says the approach followed the success of that series' incidental music. Reworded. Added that the reward framing comes from Keighley's book via Wikipedia.
4. **Eleven Music.** "Streaming trailer music on Creator+" misread the terms. The streaming clause concerns putting Output on a music streaming platform. A trailer falls under the general media-rights row. Corrected, with the individual-use and attribution conditions added. Checklist item 28 adjusted.
5. **Ekman & Kajastila.** Title corrected to the published wording. Still abstract only.
6. **Chalmers study.** Identified as Asutay & Västfjäll, *Emotion* 15(3), 2015. The abstract supports "stronger negative emotions for sounds behind the listener". The "36 listeners" and "small effect" are not in the abstract and are now marked unverified.
7. **Nacke et al.** "Self-reported effects are solid" rested on one study; reworded. The 2008 paper is a preliminary report whose abstract gives no findings, not "methods only".
8. **Godot.** The docs say a renamed bus loses its reference and the player outputs to Master; "silently" was the author's word. `AudioStreamInteractive` also has a "previous position" entry mode. The docs do not discourage shrinking buffers in those words; they say the defaults should not need changing. Theme sounds in 4.8 come from the repo's `architecture.md`, which notes the feature was not tested.
9. **CapCut.** The capitalised clause is real, but it carries an exception for rights expressly granted in the Terms and in a separate Materials License Agreement, which was not read. "No" stays as the conservative reading and is labelled so.
10. **Pixabay.** The summary page says nothing specific about music or sound effects. The table now asks for the full Content License to be read first.
11. **강희선.** Years confirmed on ko.wikipedia. The page also records her death on 2026-07-04; noted.
12. **Bibliography.** Added authors, exact titles, dates and page ranges for items 2, 5, 11, 14 to 19 and 26 to 30. The Blow quote is now confirmed on the primary page.
13. **Bus effects.** The compressor `sidechain` property and the hard limiter used in section 8.1 were not covered by any page in the original source list. Both were checked in the Godot class reference and exist as described; the two pages were added to Sources as 44a and 44b.

Still unverified, and marked so in the text:

- Kenney, OpenGameArt and BBC licence pages (not reachable); the BBC and Kenney descriptions are hearsay.
- GamesRadar's Morasky interview, GameSpot's Braid article and Keighley's *Final Hours of Portal 2* (read only through Wikipedia).
- The A Sound Effect and alanwake.info pages on Control, and the Audiokinetic pages.
- The full texts of Shepard 1964, Gaver 1986, Blattner et al. 1989, Ekman & Kajastila 2009 and Asutay & Västfjäll 2015.
- Collins, Jørgensen, Klimmt et al. and Tan et al. remain listed as leads with no findings taken from them.
- The 120 Hz ballast figure is general electrical knowledge with no source in this report.

Evidence quality: the only experimental evidence here is Nacke et al. 2010 (one study, self-report effects, no whole-session physiological effect) and two small lab studies on sound location and emotion, neither run in a game. Everything about INSIDE, Limbo, Portal 2, Control, The Witness and Braid is practitioners describing their own work, and Inácio's method is a student proof of concept. The dead-zone rules, the PA chain, the Shepard-pair idea, the bus layout, the cue list and all numeric thresholds in the checklist are the author's proposals. No sources were removed, because none was fabricated; one unsupported claim (item 1) and one misreading (item 4) were taken out.
