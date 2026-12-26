# Art direction, lighting and rendering: a high-end look on a low-end GPU (art-lighting)

Research date 2026-12-21. Scope: what a showcase vertical slice of 시간 관리국 needs from art direction, lighting and rendering, given a monochrome world with selective colour, Godot 4.8 Forward+ on Vulkan, and a Ryzen 5 4500U laptop iGPU as the target.

Evidence labels: **[Primary-practitioner]** slides, notes or commentary by the makers; **[Peer-reviewed]**, with whether the study was controlled; **[Secondary]** press; **[Tertiary]** Wikipedia; **[Docs]** official Godot docs; **[Measured]** numbers measured on the dev 4500U in the repo's `docs/tech/research/rendering.md`; **[Proposal]** my own judgement, not from a source.

Limits: the shared web-search budget ran out partway through. Control's Digital Foundry material, The Talos Principle, Superliminal, Olsen's full talk and the AC articles on Pleasantville and Sin City were not opened. Where only Wikipedia was reachable, the source is marked tertiary.

---

## 0. Summary

1. **Fidelity comes from a careful pixel pipeline, not from scene complexity.** INSIDE paired simple content with careful fog, glow and dithering. On the 4500U, lightmaps, a LUT, grain and debanding cost little (LUT +0.1 ms, grain +0.3 ms, debanding 0.0 ms; the baked test room ran within about 0.7 ms of the unbaked one); real-time GI, SSR and volumetrics are what cost frame time. AgX was not timed in the repo, and the docs call it the slowest tonemapper, so measure it before counting it as free. [Gjøl & Svendsen 2016; Measured]
2. **Bake nearly everything; keep one or two dynamic lights per room.** That is how Valve's Source and Mirror's Edge (Beast) got their looks. The Godot equivalent is LightmapGI with probes. [Mitchell et al. 2006; Larsson & Halén 2009; Docs]
3. **Selective colour reads only against a background with no chroma.** Colour pops out, but search slows as the distractors become varied or look like the target. A neutral grey world with ≤4 coloured objects in view keeps "colour = time" readable. [Principle: peer-reviewed, controlled lab studies of abstract search displays, full texts not opened. The ≤4 limit and the chroma thresholds are my proposals for playtesting, not findings.]
4. **In a monochrome world, value does the work hue normally does.** MadWorld fought eye strain and figure–ground loss. Schindler's List used filters and tone coordination to place colours on chosen greys. [Tertiary; AC 1994]
5. **Clean planes, controlled clutter.** Valve's Portal commentary says clutter distracted players, and Control trusted lighting over wall clutter. Mirror's Edge warns that clean white looks artificial. The answer is micro-variation in materials and clutter only in deliberate story clusters. [All practitioner opinion about their own games; none of it is experimental evidence.]

---

## 1. Playdead's INSIDE: "Low Complexity, High Fidelity" (GDC/GDCE 2016)

Source: the slides and speaker notes by Mikkel Gjøl and Mikkel Svendsen, linked from Playdead's presentation index. The PDF was downloaded and its text extracted. [Primary-practitioner]

What they did:

- **Renderer**: plain light-prepass deferred rendering in Unity, with a single backbuffer copy for translucency.
- **Fog was the art style.** In their words, many early scenes were "literally just fog + silhouettes". The global fog is simple linear fog, clamped to a maximum so bright objects such as headlights can "bleed through".
- **Glow**: there are two separate passes, a wide low-threshold "buttery" atmospheric glow and a tight HDR glow, because one combined pass made them interfere. One stated rule: if bloom is computed at some intensity, the source pixel must also be shown at that intensity. They also feed TAA output into the bloom so that the bloom mask is anti-aliased.
- **Local volumetric light**: ray-marched at half resolution with very few samples. Blue noise replaced Bayer and interleaved-gradient patterns because the eye forgives noise but not structure, and TAA then integrates the result. The brute-force version needed about 128 samples in the example scene, was still at 3.2 ms and showed stepping artefacts.
- **Banding**: work in the highest precision available, use sRGB-like encodings, dither every 8-bit write, and use triangular-PDF noise so that noise strength does not depend on the signal. They dithered after every pass, G-buffer normals included. The same author's earlier "Banding in Games" talk gives the decision tree: higher precision first, then sRGB, then noise. The talk's summary line is "when all else fails, add noise". [Primary-practitioner: Gjøl 2014]
- **Custom lights instead of GI**: wrap-lambert "bounce lights" stand in for GI. Multiplicative **AO decals** and projected **shadow decals** ground objects. The team avoided SSAO because of its "lack of local control and artefacts".
- **VFX restraint**: the companion talk "Turn it Down 90%" turned rain down "till it feels uncomfortable" (advice the speaker attributes to a colleague, Marek), coloured smoke from its background, and used near-blob particles. [Primary-practitioner, 2016; one artist's account of his own work, not a study]
- **Stutter-free 60 fps (Unite 2016)**: a master scene referencing 250 sub-scenes, activation work split over several frames, a zero-garbage policy and automated playback that sampled frame time on daily builds. [Primary-practitioner]

What it means for 시간 관리국:

- **Fog is our cheapest mood tool.** Godot's depth and height fog are rated nearly free in rendering.md (a judgement there, not a measured row). Every room gets a fog setting tuned for its value range. For example, in edu_01 the far wall should sit about half a zone lighter than near objects of the same albedo, so the 9 m depth reads.
- **Let colour bleed through fog.** Registered objects keep their colour through fog by opting out of fog in their shader. In Godot, a spatial shader can declare the `fog_disabled` render mode, which the stable shader reference describes as turning off depth-based and volumetric fog for that material [Docs: Spatial shaders; confirmed in the stable docs by the fact-check, not yet run in the 4.8 project]. Alternatively the chroma term can be added back after fog in the master shader. This is the INSIDE clamp adapted to our law that colour is information.
- **Run glow in two bands**: tight levels (1 to 3) at full strength for the beam, the fixture tubes and pipe flow, and a wide level (5 or 6) at a very low mix for haze. Gate glow with the HDR threshold so only emissives glow.
- **Dust in the key light without volumetric fog.** On the Low tier the shafts are additive card meshes with soft depth fade. The Godot docs name quad-mesh fog sprites as the cheap alternative to volumetric fog [Docs]. Real volumetric fog (and with it `FogVolume`) stays a High-tier extra, since volumetric fog cost +2.1 ms with 64×64×64 froxels [Measured].
- **Contact AO and blob shadows under hero props** are small multiplicative decals (see §7), following the INSIDE AO and shadow decals.
- **Debanding on, grain overlay on.** Grey gradients band badly, and this game is made almost entirely of grey gradients.

---

## 2. Remedy's Control and the brutalist bureau

Sources: Kerr (Game Developer 2019), summarising the Eurogamer interview with art director Janne Pulkkinen and world design director Stuart Macdonald [Secondary]; Cameron (Game Developer 2019), with Macdonald's named references [Secondary with developer statements]; Miro Vesterinen in Adobe Substance 3D Magazine 2019 [Primary-practitioner].

- **The mundane is the point.** The bureau headquarters signals authority, order and routine, so that the supernatural lands hard against it. Macdonald: "The mundanity of the space is important."
- **Let lighting carry bare walls.** Macdonald says the team could leave wall surfaces bare and trust the lighting artists to give them life, where earlier practice had been to cover walls in marks, water stains, cables and pipes. He describes the team as still trying to convince environment artists to leave walls alone; the article does not say they were fully persuaded. [One developer's account via a press summary, not a study]
- **Real references**: the Long Lines Building (Warnecke, 1974) is one of several origin points Macdonald names. Others: coffered ceilings (Andrews Building, Boston City Hall), Kevin Roche's John Deere headquarters interiors (the repeating secretarial pool), Breuer's rows of circular lights (Met Breuer), Ando's light slits, Scarpa's brass (Olivetti Showroom).
- **Materials**: about 50 concrete materials made up roughly 75 % of the tileable materials. They were authored at 4 × 4 m scale, with board-formed concrete as the backbone. Heights started from a 0.5 grey base, and diffuse maps carry a wide range of minor colour variations (more in the rougher concretes), because "concrete isn't just a gray mass".

What it means for us:

- **Our horror is the 16:47 routine.** Order and repetition are the baseline, and colour is the disruption. Keep architecture calm and gridded so that a coloured cake is the anomaly.
- **Borrow these specific devices**: (a) coffered or gridded ceilings with integrated fluorescent troffers, which give the high ceilings of C19 a readable structure; (b) rows of identical desks in the 총무과 for the Taylorist pool; (c) one Ando-like vertical light slit in the remittance room; (d) brass detailing, which in our world appears only on registered ports (see §6).
- **Material count**: 6 to 8 tileables (board-formed concrete, smooth painted plaster in two values, terrazzo in two aggregate sizes, linoleum, acoustic ceiling tile, painted steel, glass), all at 4 × 4 m scale, plus one trim sheet and one decal atlas [Proposal, scaled down from Vesterinen].
- **Value variation replaces colour variation.** Vesterinen's many minor colour variations become minor *value and roughness* variations here, because albedo colour is converted to grey (§6).

---

## 3. Portal and Portal 2 (Valve)

Sources: developer commentary transcripts on the Portal Wiki [Primary-practitioner statements, fan-hosted transcript]; Mitchell, McTaggart & Green, "Shading in Valve's Source Engine", SIGGRAPH 2006 course notes [Primary-practitioner].

- **Simplify for the puzzle.** Early cluttered chambers distracted players from portal training (Nick Maggiore). Test Chamber 13 was the first level to receive the final visual design, whose art direction aimed to make everything look purposefully placed (Jeremy Bennett).
- **Readable surfaces.** Non-portalable surfaces read from a distance through visual noise and reflectivity (Randy Lundeen).
- **Lighting as guidance.** In Test Chamber 14, shadows point at the box, and a warm light sets it apart from the cool chamber (Lars Jensvold). Observation rooms are the logical light sources (Realm Lovejoy).
- **Hot spots.** Round objects read as hot spots against the sharp background (Paul Graham).
- **Portal 2**: materials tell history, from marble and carpet in the rich era to plastic and linoleum in decline (Laura Dubuk). Vertical elements pull the eye up to show scale (Chris Chin).
- **Source philosophy**: baked radiosity, because "we can't tune lights shot-by-shot as in film production". Luxels were typically 4 × 4 inches (about 10 cm), specular came from cube maps rendered at sample points placed by level designers, and models got an ambient cube plus ≤2 local lights. Feature decisions were informed by the Steam hardware survey of about one million users' PCs.

What it means for us (C19 asks for a Portal feel):

- **Gameplay objects are round, the room is rectilinear.** The brass port is already a circle. Give registered objects curved or round silhouettes (clock face, cake, cabinet handles, port flanges) against the orthogonal brutalist grid.
- **Point shadows and value pools at the objects that matter.** We cannot use warm and cool light as Valve did, because lights are achromatic in our world. Use a value pool instead: the registered object sits where the key light falls, about one stop brighter than its surroundings.
- **Show progress in the space, not in menus**, as Portal 2's co-op hub did with status shown over its doors (Matt T. Wood, "Hub Design" node). For us, the remittance tally belongs on a physical board in the corridor, which matches 01-bureau's ranking board.
- **Map Valve's pipeline onto Godot one to one**: lightmaps at about 0.1 m texel for walls and floors and 0.05 m near hero props (Godot's default is 0.2 m [Docs]), one ReflectionProbe per room in place of cubemap sample points, LightmapGI probes in place of the ambient cube, and at most two real-time lights.
- **Make high ceilings legible.** Use vertical elements (pipe risers, pilaster rhythm, a light slit) so the eye climbs.

---

## 4. Mirror's Edge (DICE, Beast lightmaps)

Sources: Larsson (Illuminate Labs) & Halén (DICE), "The Unique Lighting of Mirror's Edge", GDC 2009, and Halén, "Style and Gameplay in Mirror's Edge", SIGGRAPH 2010. Both read as SlideShare transcripts, which are partly truncated. [Primary-practitioner]

- The team wanted realistic GI. Without it, they say, the stylised look "would not have worked".
- Colour bleeding is bounce from coloured surfaces. A blue matte material's bounce was raised deliberately to push blue into a room. The sun was usually placed so the player would run towards it.
- Workflow: iterate on small areas, with best results when there are no invisible lights. Re-baking an area took about 5 minutes on the farm. One level used about 200 × 3 lightmaps at 1024².
- Grading used curves for R, G, B and luminance as a post-process, so artists could set tone and contrast for different areas (2009 deck); the 2010 deck adds that curve sets can be interpolated for smooth transitions.
- Style rules (2010 deck): neutral materials; decide early and resist tweaking individual surfaces; trust the lighting; and "Clean white surfaces look artificial." The deck lists runner vision under Faith's heightened senses, with red guiding the player. A separate slide on Faith's colour vision notes a colour deficiency and a super power; reading the red guidance as her colour superpower is my interpretation of those two slides, not a statement in the deck.

What it means for us:

- **Bounce must stay grey.** Our law forbids Mirror's Edge's coloured bounce. The Godot baker ignores per-instance chroma, so registered objects bounce grey, provided `environment_mode` is disabled [Measured]. Only the pipe flow and the beam may cast colour, and both are dynamic.
- **Runner vision is our closest precedent**: colour reserved for one meaning. Faith's red means "go here", and our saturation means "time stored here". No other use of colour in the world, signage included.
- **Every light has a visible fixture**, and lights are not tweaked one by one. Decide the room recipe (§11) and trust it.
- **Per-area grading** becomes one 33³ LUT per zone (+0.1 ms [Measured]).

---

## 5. The Talos Principle and Superliminal

I found no primary art or lighting source for either game in this pass, so this is a **[Proposal]** reading only. Both separate a calm environment from a small set of puzzle devices with their own material language. The transferable rule matches Portal: puzzle objects belong to a different material family from the set dressing. Ours is the brass port, the numbered tag and colour.

---

## 6. Monochrome and selective colour: why it reads

**Film and game precedents**

- **Schindler's List.** The filmmakers had to choose between black-and-white negative and draining the colour from colour negative. Spielberg's wish to colourise specific elements forced the use of some colour negative (Kodak 5247 and 5296), which was matched to the black-and-white stocks 5231 and 5222; the article does not give the split between them. Yellow #15 and orange #21 filters lightened skin. A red #23 filter, used only occasionally, made faces too bright and lips too dark. Kamiński describes reading a wall at f/4 and exposing at f/2.8, deliberately over-lighting faces by his meter, and working with the production and costume designers so that set and wardrobe tones read either brighter or darker than skin. Selective colour was used sparingly: a faded blue stamp and a girl's red dress. [Primary-practitioner interview, AC Jan 1994]
- **Pleasantville.** The B&W town was shot in colour and desaturated digitally. Colour spreads as characters undergo emotional or experiential change. [Tertiary, citing AC Nov 1998]
- **Sin City.** Mostly B&W, with colour retained or added on selected objects. [Tertiary]
- **MadWorld.** Black, white and red, with red as blood feedback, influenced by Sin City. Early builds caused "disorientation and eye strain". The fix was to limit on-screen movement and add more gradual black-to-white transitions in the textures. Separately, to overcome lighting issues the lead character got two textures, one for bright areas and one for dark areas, and principal characters were adjusted so they would not blend into the background. [Tertiary: Wikipedia, citing McEachern, Computer Graphics World 32(6), June 2009, which was not opened]
- **Limbo.** Greyscale, film grain, focus and lighting carry the mood. Minimalism was partly a way to focus production on gameplay. [Tertiary]

**Perception research**

- Colour reliably guides attention, and a colour singleton pops out without serial search. [Peer-reviewed: Wolfe & Horowitz 2004 review; Treisman & Gelade 1980, controlled. Both citations were confirmed in PubMed, but neither has an abstract there and the full texts were not opened, so this is the standard textbook reading of the papers (unverified against the full text).]
- Search slows as targets resemble distractors and as distractors vary. [Peer-reviewed, controlled: Duncan & Humphreys 1989; citation confirmed, full text not opened (unverified against the full text)] Pop-out therefore needs few coloured objects on a uniformly achromatic background. That last step is my inference from the lab result (abstract search displays), not something the papers tested in 3D scenes.
- In a controlled colour-chip study, saturation mainly raised arousal (β ≈ .60) and brightness mainly raised pleasure (β ≈ .69) and lowered arousal (−.31); saturation also added a little pleasure (.22). [Peer-reviewed, controlled lab, not a game context: Valdez & Mehrabian 1994; coefficients checked against the PubMed abstract]

What makes selective colour read, and what to do about it:

1. **Rarity.** Keep coloured area ≤5 % of the frame (already in the style bible) and ≤4 distinct coloured objects in view, so pop-out holds [Proposal from Duncan & Humphreys].
2. **A truly neutral background.** Grey-world chroma must stay below the threshold where it reads as colour. Measure it: world pixels C\*ab ≤ 3, registered objects C\*ab ≥ 20 at level 0.5 [Proposal]. The style bible's warm and cool grey temperatures (2 %) must stay under that ceiling.
3. **Value separation as well as hue.** The MadWorld lesson. Each registered object needs at least one stop of local value contrast against its background. Hue alone is not enough, and colour-blind players depend on value.
4. **Channel-mixer greys.** Kamiński's filters show that how colour converts to grey is an artistic choice. The world master shader should expose RGB weights per zone. Use "yellow-filter" weights (for example R .35, G .50, B .15) in live areas so wood and skin-toned surfaces lift, and Rec.709 weights (.2126, .7152, .0722) in dead zones [Proposal].
5. **Let saturation and value carry the time story together.** Valdez & Mehrabian give a principled mapping. Over-lived phases should rise in saturation *and drop in value* (mould, rust, bruise: arousing and unpleasant). Rewound, new states should be pale and bright (pleasant, calm). That matches style-bible §3 ("over-lived = muddy and loud; rewound = clean and pale") and adds a value rule.
6. **Avoid eye strain.** No large areas of pure black or pure white, and no high-frequency B&W patterns such as fine grilles or striped signage. Keep the mid-grey dominant.

---

## 7. Modular kits, trim sheets, decals and vertex wear

Sources: Burgess & Purkeypile 2013 [Primary-practitioner]; Olsen 2015, overview only [Primary-practitioner]; Godot "Using decals" [Docs]; INSIDE decals (§1).

- **Kits** (Burgess): fixed footprints whose sub-kit sizes are multiples of each other, the largest workable snap, fixed floor thickness, and early standards for door size and passage width. Players notice repeated clutter before repeated architecture, and AO hides awkward joins.
- **Trim** (Olsen): the talk overview says a particular trim layout and normal-map structure addressed many of the team's problems with production speed, memory use and performance on Sunset Overdrive, and that the workflow was standardised early with a UV-layout script and a special shader. It gives no numbers. The slide-level details were not opened.
- **Godot decals**: albedo, normal, ORM and emission channels. Cost depends mainly on **screen coverage**, then on count. Up to 512 clustered elements (lights, decals and probes together) in view. There is a per-decal cull mask and distance fade. No custom shaders and no parallax.

What it means for us:

- **Grid**: snap at 0.5 m. Wall modules are 2 m wide and room footprints are multiples of 1 m. Wall height is built in bands: a 1.2 m glossy wainscot band, which the style bible calls the waist-height paint band, then plain wall, then a coffered ceiling zone. Ceiling height is a parameter (see the decisions below) [Proposal].
- **One 2048² trim sheet** for the wainscot cap, skirting, terrazzo border with divider strip, door casings, cabinet edges and cable trays. Unique textures only on hero props (T-01, registered objects, the remittance machine, the mirror frame) [Proposal].
- **Wear rules.** A registered object's wear must be driven by its `age`. Design doc 10 §2 says the same age must always give the same look, so registered wear is never painted statically. The grey world's wear is static and frozen at 16:47, authored with vertex colour in Blender (R = edge wear, G = grime and water, B = wax wear). Note: I did not verify whether Godot 4.8 has in-editor vertex painting [UNVERIFIED].
- **Where wear goes** [Proposal]: chips on the wainscot band at chair-back height; wax worn matte along walking lanes and in front of doors (higher roughness); water streaks below ceiling joints and pipes; polished brass on port rims, the one bright, worn edge on every registered object.
- **Decal discipline.** Keep decals small (screen coverage is the cost), set distance fade, and exclude the viewmodel and registered layers through the cull mask so wear never lands on the colour channel. Use decals for posters and slogans only where a mesh would z-fight. Otherwise a poster is a mesh.

---

## 8. Black-and-white tonality: Ansel Adams' Zone System

Source: Adams, *The Negative* (1981), not opened. The summary comes from the Wikipedia "Zone System" article. [Tertiary] The scale runs from Zone 0 to X, one stop apart, with Zone V as middle grey. II to VIII is the "textural" range. "Place and fall" means placing the key subject on a chosen zone and letting everything else fall where its brightness puts it.

What it means for us [Proposal; the sRGB values are my conversion of linear reflectance through sRGB encoding, compressed by the tonemapper's shoulder at the top]:

| Zone | Use in 시간 관리국 | Target 8-bit sRGB after tonemap |
| --- | --- | --- |
| II | Deepest shadow that must still show form (under desks, dead-zone corners) | 35–45 |
| III | Dead-zone walls away from the key | 55–65 |
| IV | Board-formed concrete in fill light | 80–90 |
| V | Grey card; average of a live office wall | 110–125 |
| VI | Painted plaster in fluorescent light; terrazzo floor | 150–165 |
| VII | Lit paper, forms, posters | 190–210 |
| VIII | Last zone with texture: fixture diffusers, glare on wax | 225–240 |
| IX–X | Tubes, beam core, specular highlights only | 245–255 |

Place-and-fall rule per room: the registered hero object is placed on Zone VI and its surroundings fall to IV–V. In dead zones the player's eye goes to the brightest textured value *and* the only colour, and those should be the same object.

---

## 9. Godot 4.8 practice for this look

Measured costs are from `docs/tech/research/rendering.md` (1280×720 on the 4500U). Doc statements are from the official 4.x docs listed in Sources.

- **LightmapGI**: one per room, ≤8 visible [Docs]; `directional`, `interior`, `environment_mode = DISABLED` (no leaks, neutral bake) [Docs; Measured: the repo's own test found that `interior` alone changed nothing in the 4.8.0 bake, so `environment_mode = DISABLED` is the setting that matters]; 3 bounces (the default); denoiser on (OIDN keeps more shadow detail than the bundled JNLM but must be installed separately [Docs]). Fills bake as **Static**, keys as **Dynamic** (indirect baked, direct real-time) [Docs]. Commit `*.unwrap_cache`.
- **Soft penumbrae, sharp contact.** Baked `light_size` gives soft penumbrae for free. PCSS costs +3.9 ms for six lights [Measured], so dynamic keys stay hard on Low, and AO decals ground contact.
- **ReflectionProbe**: one per room, Once, box projection, interior, registered layer culled so no stale colour is baked in. +1.3 ms Once vs +5.8 ms Always [Measured]. Waxed terrazzo at roughness 0.25–0.35 with lane wear gives the fluorescent streaks without SSR, which is off on Low (+3.9 ms [Measured]).
- **AO**: baked AO, plus half-size SSAO (+1.6 ms, measured at Medium quality [Measured]) at conservative intensity [Docs], with `ssao_light_affect` ≈ 0.1 so it shows under the direct doorway key [Docs: by default SSAO affects ambient light only; the docs note that values above 0 are not physically accurate].
- **Fog**: depth or height fog everywhere (rendering.md rates it "nearly free"; it has no measured row). Volumetric fog is High-tier only; the docs warn that it can band at higher densities and that a smaller volume is faster. Their "64×64×64 or lower" advice is about 3D noise density textures, not about the fog volume itself [Docs].
- **Tonemapping**: AgX is the slowest option but is better than the others at holding hue as colours brighten [Docs], which the beam and pipes need. It also desaturates very bright values [Docs], so expect the beam core to drift toward white. Start at white 16.29 and contrast 1.25 (the 4.8 defaults as recorded in rendering.md; the tutorial page does not list them), and tune contrast in AgX (no extra cost [Docs]).
- **Grade**: one 33³ LUT per zone (+0.1 ms [Measured]), swapped at thresholds under the dead-zone audio muffle.
- **Grain**: a `blend_mul` canvas overlay (+0.3 ms [Measured]); debanding on (free).
- **Hygiene**: a pipeline warm-up scene (rendering.md §10), threaded loading, no allocations in `_process`, and an automated playback route that logs frame time, as INSIDE ran daily.

---

## 10. Korean 1970s–90s government architecture: references and licences

- **Buildings to study** [Tertiary, all from English Wikipedia]: Government Complex Seoul (정부서울청사; the infobox gives reinforced concrete and steel, and the year 1970 appears only in the page's categories, not in its text). Kim Swoo-geun's Freedom Center (1963), Seun Sangga (1966–67, eight Brutalist buildings in a row), SPACE Group Building (the page gives both 1971 and 1978), Kyungdong Church (1980) and the Marronnier Park arts centres (1979). Materials (exposed concrete vs brick) were not verified; check before citing them in a pitch.
- **Archives**: e영상역사관 (Korea Policy Broadcasting) holds 대한뉴스 newsreels from the 1950s onward and 국가기록사진 (national record photos). Its licence was not stated on the front page, and it routes photo enquiries to 문화체육관광부. 국가기록원 and 서울역사아카이브 did not return readable pages to the fetcher. The Wikimedia Commons category for the Government Complex had nothing older than 1999.
- **Licences (KOGL, 공공누리)**: of the four numbered types, only **Type 1** allows commercial use *and* modification. Type 3 allows commercial use but forbids modification. Types 2 and 4 forbid commercial use. Attribution is required in all four. The licence page now also lists a newer **Type 0** (free use, commercial use and modification allowed, no attribution condition) and a separate **AI type** that covers use as AI training data only and otherwise falls back to the numbered type shown with it. [Primary: kogl.or.kr, re-read by the fact-check on 2026-12-22]

What it means for us: archive photos are **reference only** (proportion, fixtures, signage typography, desk layout). They become textures only if the item is KOGL Type 0 or Type 1, or CC0, with provenance recorded per ADR 0008. An item marked only with the AI type does not qualify. Use real government emblems in no case. Invent the bureau seal (already in the 20-ui plan).

---

## 11. Art-direction brief for the showcase

### 11.1 Palette in zones (prologue: lobby and 총무과 → corridors → three training rooms → first remittance → mirror)

| Zone | Grey temperature (via LUT, never via light colour) | Black / white point (sRGB) | Colour allowed |
| --- | --- | --- | --- |
| A. Lobby, 총무과 (live) | Warm: highlights b\* ≈ +2.5, shadows b\* ≈ +1 | 10 / 240 | Registered office objects only (badge reader, a mandarin in the break room) |
| B. Live corridors | Warm, same LUT as A | 10 / 240 | None except the remittance board numbers (UI mint, diegetic) |
| C. Dead-zone training rooms | Cool: highlights b\* ≈ −1, shadows b\* ≈ −2.5 | 8 / 230 (crushed top, more drama) | Registered objects in the puzzle, saturation = level |
| D. Remittance and pipe room | Neutral | 8 / 245 | Pipe flow, plus coloured light cast by pipes (the one sanctioned coloured light) |
| E. Mirror reveal | Neutral, contrast +1 step | 6 / 245 | The protagonist's colour-tinged hand, if the beat uses it |
| Transfer moment (any room) | Unchanged | Unchanged | Beam: past `#67BAFF`, future `#FFA659` (C22), the brightest chroma on screen |

All values are [Proposal]. In every zone the grey-world chroma limit is C\* ≤ 3.

### 11.2 Light recipes per room type (ratios measured on an in-scene 18 % grey card; key:fill is the classic cinematographer's ratio [convention, not sourced this pass])

- **Live office and lobby: "평온, 지루함" (calm, boring).** Key: rows of baked ceiling fluorescents (Static, `light_size` 0.3–0.5 for wide soft shadows). Fill: 3 baked bounces. **Key:fill 2:1 (1 stop).** Wall average Zone V, floor Zone VI with probe streaks. Real-time lights: 0–1. Fog: depth fog begins at about 15 m so long halls fade toward Zone VI.
- **Dead-zone training room: "정지, 긴장" (stillness, tension).** Key: the doorway corridor light (SpotLight3D, Dynamic bake mode, shadows on, hard edge on Low). Fill: one emergency light (small Static omni). Fluorescents off. **Key:fill 8:1 (3 stops).** Nothing needed for play goes below Zone III. The hero object sits in the key's path (Zone VI) with dust cards in the beam. Real-time shadowed lights: 1.
- **Remittance and pipe room: "경이" (wonder).** Key: the emissive pipe flow plus 2–3 unshadowed omni lights whose colour and energy follow the pipe's chroma (dynamic, never baked). Fill: dim baked overhead. **Key:fill 4:1.** At remittance, pipe lights ramp to grey over the drain animation and the room LUT drops a step in contrast.
- **Mirror room.** One overhead downlight pool on the player's standing mark (Dynamic, shadowed) at 4:1 against the room. The background seen in the reflection sits at least one stop below the lit side of the reflected figure, so the figure is the highest local contrast in the frame. Mirror at half resolution on Low (+1.3 ms [Measured]).
- **T-01 viewmodel (all rooms).** A camera-attached unshadowed omni at very low energy, culled to the viewmodel layer only, so the tool never merges into a dark background (the MadWorld principal-character lesson).

### 11.3 Material wear rules

1. Wear means lived time. Registered wear comes from `age`. Grey-world wear is static, frozen at 16:47.
2. Wear goes where bodies touch and water runs (§7). Never apply uniform grime.
3. Every registered object has the same brass port in the same relative place, with polished rims. This is the readable-from-distance material language (Lundeen).
4. Big planes stay clean, with only roughness and value micro-variation (Control). Clutter comes in deliberate story clusters, such as the spilled coffee and frozen dust of dead zones, and stays at Zone III–V and C\* ≤ 3.
5. A remitted room is "new and grey": roughness up to uniform, wear masks to 0, everything still and showroom-clean.

### 11.4 Composition rules for screenshots and the trailer

1. One coloured focal object per shot, placed on a third, and it carries the highest local value contrast.
2. Leading lines (fluorescent rows, terrazzo border, reflection streaks) converge on it.
3. Three depth planes: a dark foreground frame (door jamb, desk edge), a lit mid-ground subject, and a fogged background (the INSIDE silhouette lesson).
4. Shoot high ceilings with a low camera and a vertical element in frame (Chin). Avoid a horizon-centred eye-level frame for hero shots.
5. Coloured area ≤5 % except in the transfer shot, where the beam may take up to 15 %.
6. No UI in hero stills, except the lifeline gauge shot, which is "the logo of the game" per 10 §5.
7. Grain stays on in captures. Check that no shot clips to 0 or 255 across more than 1 % of pixels, except tubes and the beam.

### 11.5 Performance budget per frame (target: 1080p output on the 4500U, FSR 1.0 at 0.5–0.67, FXAA)

| Item | Budget (ms, GPU) | Basis |
| --- | --- | --- |
| Opaque, lightmapped, probes, depth prepass | 8.0 | Measured baseline of 8.6 ms at 720p native; FSR 0.5 lowers this; real textures raise it |
| Real-time shadows (≤2 lights) | 1.5 | Measured: 1.2 ms for six static lights, +2.0 ms when everything moves |
| SSAO (Low, half) | 1.6 | Measured |
| Glow | 1.4 | Measured |
| Transparents: dust cards and beam VFX | 1.5 | Proposal; keep the beam as thin ribbons, never full-screen sprites |
| Mirror (mirror room only, half resolution) | 1.3–2.1 | Measured |
| Post: LUT, grain, FXAA, FSR | 1.0 | Measured parts |
| Headroom | ≥1.5 | Proposal |
| **Total** | **≤16.7 (60 fps) in simple rooms; ≤25 worst case; never >33.3** | rendering.md measured 15.1 ms at 1080p in a light test room |

CPU: ≤8 ms in total, with ≤1,000 instance-uniform updates per frame (0.9 ms [Measured]). Draw calls ≤800 per view [Proposal; 669 measured with 240 moving props]. Stutter: after the warm-up scene, no frame above 50 ms during the scripted showcase route.

---

## 12. Disagreements and evidence quality

- **SSAO vs AO decals**: INSIDE avoided SSAO; the Godot docs and Burgess value AO. Resolved as subtle SSAO plus AO decals on hero props.
- **Clean vs detailed**: Portal and Control favour clean; Mirror's Edge says clean white looks fake; Skyrim says repeated clutter is noticed first. Resolved in §11.3.
- **Flashy beam (C22) vs "turn it down 90 %"**: these are compatible if everything else is restrained. Seif El-Nasr et al. tie shifts from low to high contrast to rising tension (qualitative film analysis plus an informal demo, no statistics), so the beam is the peak because the rest of the frame is quiet.
- **Guidance vs autonomy**: in the same paper, experienced players felt dynamic lighting made the game too easy. Light the usable *objects*, never the *answer*.
- **Lab perception studies** transfer as principles, not numbers. The C\* thresholds and the ≤4-object limit are proposals for playtesting.

---

## Checklist for 시간 관리국

1. Every room screenshot: grey-world pixels have C\*ab ≤ 3, and registered objects at level ≥0.5 have C\*ab ≥ 20 (measured with a script over a capture).
2. Coloured pixel area ≤5 % of the frame in all `--shots` captures except the transfer shots (≤15 %).
3. No view in the prologue route shows more than 4 distinct coloured objects at once.
4. Each registered object has ≥1 stop of local value contrast against its immediate background (grey-card check or a luminance probe in the capture).
5. Lightmaps: one LightmapGI per room, ≤8 visible, `environment_mode` disabled, directional on, denoiser on, `*.unwrap_cache` committed. Grey walls next to registered objects sample at C\* ≤ 3.
6. Each room has one ReflectionProbe set to Once with box projection, interior on and the registered layer culled.
7. ≤2 real-time shadowed lights in any view; all fills Static (debug overlay count).
8. Grey-card key:fill: dead zones about 3 stops (±0.5), live rooms about 1 stop, the pipe room about 2 stops.
9. No gameplay-relevant surface below sRGB 35 (Zone II). Fewer than 1 % of pixels clipped at 0 or 255, excluding tubes and the beam.
10. AgX tonemapper, with contrast tuned only through `tonemap_agx_contrast` (`adjustment_contrast` left at 1.0).
11. One 33³ LUT per zone, swapped only at thresholds.
12. Debanding on: a dark fogged gradient shows no bands at 100 % zoom. Grain overlay present with amplitude ≤ ±4/255.
13. Volumetric fog off on Low; dust shafts are card meshes with soft depth fade.
14. Registered objects keep their hue through fog at 20 m (first confirm in the 4.8 project that the `fog_disabled` render mode works with the master shader).
15. Registered-object wear changes only with `age`: two captures at the same age are pixel-identical in the wear masks.
16. Decals never land on the viewmodel or registered objects (cull mask), and every decal has distance fade.
17. Kit pieces snap to a 0.5 m grid with 2 m wall modules; no z-fighting in a fly-through capture.
18. The brass port sits in a consistent place on every registered object and reads from 12 m (aim range).
19. The T-01 silhouette differs by ≥1 stop from whatever is behind it in all captures.
20. Frame-time log of the showcase route on the 4500U: median ≤16.7 ms in training rooms, 99th percentile ≤33.3 ms, no frame >50 ms after warm-up.
21. Draw calls ≤800 and instance-uniform updates ≤1,000 per frame on the route.
22. The mirror renders at half resolution on Low and is disabled when not visible.
23. Archive photos used as textures are KOGL Type 0 or Type 1, or CC0, with recorded provenance (an AI-type mark alone does not count). No real government emblem appears.
24. Every hero still passes §11.4: focal object on a third, three depth planes, one focal colour.

---

## Sources

**Primary: practitioners**

1. Gjøl, M. & Svendsen, M. (Playdead). "Low Complexity, High Fidelity: The Rendering of INSIDE." GDC / GDC Europe 2016. Slides: https://github.com/playdeadgames/publications/blob/master/INSIDE/rendering_inside_gdc2016.pdf (text read); index: https://blog.playdead.com/articles/inside_presentations/inside_publications.html. The videos were not watched.
2. Gjøl, M. "Banding in Games: A Noisy Rant." DTU VisionDay 2014. https://github.com/playdeadgames/publications/blob/master/INSIDE/banding_in_games.pdf (text read)
3. Playdead VFX artist (first name Mikkel per the speaker notes; surname not shown). "Turn it Down 90% – INSIDE VFX." Control Conference 2016. https://github.com/playdeadgames/publications/blob/master/INSIDE/turn_it_down_90pct.pptx (speaker notes read)
4. Kjems, K., Rodrigues Pedersen, E. & Trautner Madsen, S. (Playdead). "Tools, Tricks and Technologies for Reaching Stutter Free 60 FPS in INSIDE." Unite 2016. https://docs.google.com/presentation/d/1dew0TynVmtQf8OMLEz_YtRxK32a_0SAZU9-vgyMRPlA/edit (text export read)
5. Mitchell, J., McTaggart, G. & Green, C. "Shading in Valve's Source Engine." SIGGRAPH 2006 course notes, ch. 7. https://advances.realtimerendering.com/s2006/Chapter7-Shading_in_Valve's_Source_Engine.pdf (read)
6. Valve developer commentary, Portal (2007), transcript: https://theportalwiki.com/wiki/Portal_developer_commentary (fan-hosted transcript)
7. Valve developer commentary, Portal 2 (2011), transcript: https://theportalwiki.com/wiki/Portal_2_developer_commentary (fan-hosted transcript)
8. Larsson, D. (Illuminate Labs) & Halén, H. (DICE). "The Unique Lighting of Mirror's Edge." GDC 2009. https://www.slideshare.net/slideshow/henrikgdc09-compat/3128065 (transcript, truncated; the page itself names no venue, and "GDC 2009" comes from the file name)
9. Halén, H. (DICE). "Style and Gameplay in Mirror's Edge." SIGGRAPH 2010. https://www.slideshare.net/slideshow/style-and-gameplay-in-the-mirrors-edge/127661765 (slide text only)
10. Olsen, M. (Insomniac). "The Ultimate Trim: Texturing Techniques of Sunset Overdrive." GDC 2015. https://gdcvault.com/play/1022323/The-Ultimate-Trim-Texturing-Techniques (overview only; talk not opened)
11. Burgess, J. & Purkeypile, N. (Bethesda). "Skyrim's Modular Approach to Level Design." GDC 2013; Game Developer, 1 May 2013. https://gamedeveloper.com/design/skyrim-s-modular-approach-to-level-design ; slides https://www.slideshare.net/JoelBurgess/gdc2013-kit-buildingfinal (slides not opened)
12. Vesterinen, M. (Remedy). Substance 3D Magazine, 28 Aug 2019. https://www.adobe.com/products/substance3d/magazine/control-how-one-senior-environment-artist-created-entire-brutalist-material-library.html
13. Erbach, K. "Schindler's List Finds Heroism Amidst Holocaust." American Cinematographer, Jan 1994 (republished on theasc.com). https://theasc.com/articles/schindlers-list-finds-heroism-amidst-holocaust

**Peer-reviewed**

14. Seif El-Nasr, M., Niedenthal, S., Knez, I., Almeida, P. & Zupko, J. "Dynamic Lighting for Tension in Games." Game Studies 7(1), 2007. https://gamestudies.org/0701/articles/elnasr_niedenthal_knez_almeida_zupko (qualitative analysis plus informal demo; no statistics)
15. Treisman, A. & Gelade, G. "A feature-integration theory of attention." Cognitive Psychology 12(1), 97–136, 1980. https://doi.org/10.1016/0010-0285(80)90005-5 (metadata via PubMed; full text not opened)
16. Duncan, J. & Humphreys, G. W. "Visual search and stimulus similarity." Psychological Review 96(3), 433–458, 1989. https://doi.org/10.1037/0033-295x.96.3.433 (metadata via PubMed; full text not opened)
17. Wolfe, J. M. & Horowitz, T. S. "What attributes guide the deployment of visual attention and how do they do it?" Nature Reviews Neuroscience 5(6), 495–501, 2004. https://doi.org/10.1038/nrn1411 (metadata via PubMed; full text not opened)
18. Valdez, P. & Mehrabian, A. "Effects of color on emotions." Journal of Experimental Psychology: General 123(4), 394–409, 1994. https://doi.org/10.1037/0096-3445.123.4.394 (abstract via PubMed)

**Secondary and tertiary**

19. Kerr, C. "How Remedy harnessed the ethereal beauty of brutalism to shape Control." Game Developer, 4 Sep 2019 (summarises Eurogamer, 3 Sep 2019). https://gamedeveloper.com/design/how-remedy-harnessed-the-ethereal-beauty-of-brutalism-to-shape-i-control-i-
20. Cameron, P. "The real buildings that inspired Control's Oldest House." Game Developer, 14 Oct 2019. https://gamedeveloper.com/art/the-real-buildings-that-inspired-i-control-i-s-oldest-house
21. Wikipedia: Pleasantville (film), https://en.wikipedia.org/wiki/Pleasantville_(film) ; Sin City (film), https://en.wikipedia.org/wiki/Sin_City_(film) ; MadWorld, https://en.wikipedia.org/wiki/MadWorld (its development claims cite McEachern, M., "It's a Mad, Mad, Mad, MadWorld", Computer Graphics World 32(6), June 2009, not opened) ; Limbo, https://en.wikipedia.org/wiki/Limbo_(video_game) ; Zone System, https://en.wikipedia.org/wiki/Zone_System ; Government Complex Seoul, https://en.wikipedia.org/wiki/Government_Complex_Seoul ; Kim Swoo-geun, https://en.wikipedia.org/wiki/Kim_Swoo-geun ; Seun Sangga, https://en.wikipedia.org/wiki/Sewoon_Sangga [all tertiary]
22. Wikimedia Commons, Category:Government Complex Seoul. https://commons.wikimedia.org/wiki/Category:Government_Complex_Seoul

**Docs, licences, archives**

23. Godot docs: Using Lightmap GI https://docs.godotengine.org/en/stable/tutorials/3d/global_illumination/using_lightmap_gi.html ; Reflection probes https://docs.godotengine.org/en/stable/tutorials/3d/global_illumination/reflection_probes.html ; Using decals https://docs.godotengine.org/en/stable/tutorials/3d/using_decals.html ; Environment and post-processing https://docs.godotengine.org/en/stable/tutorials/3d/environment_and_post_processing.html ; Volumetric fog https://docs.godotengine.org/en/stable/tutorials/3d/volumetric_fog.html ; Optimizing 3D performance https://docs.godotengine.org/en/stable/tutorials/performance/optimizing_3d_performance.html ; GPU optimization https://docs.godotengine.org/en/stable/tutorials/performance/gpu_optimization.html ; Spatial shaders (render modes, `fog_disabled`) https://docs.godotengine.org/en/stable/tutorials/shaders/shader_reference/spatial_shader.html (added by the fact-check)
24. Repo: `docs/tech/research/rendering.md`, measurements on the dev Ryzen 5 4500U, 2026-12-21.
25. 공공누리 (KOGL) licence types. https://www.kogl.or.kr/info/license.do
26. e영상역사관 (Korea Policy Broadcasting). https://www.ehistory.go.kr/ (licence not shown on the front page)

---

## Verification notes

Fact-check pass, 2026-12-22. 24 of the 26 source entries were re-opened (36 pages in all): the three Playdead decks (PDF and PPTX text extracted locally), the Unite 2016 slide export, the Playdead publications index, the Valve SIGGRAPH 2006 chapter, both Portal commentary transcripts, both Mirror's Edge decks, Kerr, Cameron, Vesterinen, Burgess, the Olsen GDC Vault overview, Seif El-Nasr et al., the AC Schindler's List article, the four perception papers in PubMed (citation data for all four; an abstract only for Valdez & Mehrabian), five Godot doc pages (Lightmap GI, decals, environment and post-processing, volumetric fog, spatial shaders), the KOGL licence page, eight Wikipedia pages, and the repo's `rendering.md`. Not re-opened: Wikimedia Commons, e영상역사관, and the Godot pages on reflection probes and optimisation (the reflection-probe figures were checked against `rendering.md` instead). No cited source turned out to be invented, and every direct quote that was checked is verbatim and under 15 words.

Corrected in place:

1. **Control, Long Lines Building.** The report called it "the stated origin point". Cameron's article has Macdonald naming it as one of several origin points. Reworded.
2. **Control, bare walls.** The report said environment artists "were persuaded" not to add stains, cables and pipes. Kerr's summary says the team was trying to convince them to leave walls alone. Reworded, and labelled as one developer's account.
3. **Control, material colour.** "Broad colour variation" overstated Vesterinen, who describes a wide range of minor variations. Reworded in §2 and in the action item.
4. **Schindler's List, film stock.** The report said the film was shot on colour negative matched to B&W stocks. The AC article says some colour negative (5247, 5296) was used because of the selective-colour shots and was matched to the B&W stocks 5231 and 5222. Corrected. The "metered walls and skin separately" claim was replaced with what the article states (a wall reading, over-lit faces). "Red garment" is a dress in the article text.
5. **Portal, Test Chamber 13.** The commentary says it was the first level to get the final visual design, not that it was rebuilt. Reworded.
6. **Mirror's Edge, runner vision.** "Framed as Faith's colour superpower" joins two separate slides. Now marked as my interpretation. "Photoshop-like" curves removed (not in the decks).
7. **Olsen, trim sheets.** "Cut production time, memory and performance cost" was stronger than the overview, which says the technique addressed problems in those areas and gives no numbers. Reworded.
8. **Godot volumetric fog.** The docs' "64×64×64 or lower" advice is about 3D noise density textures, not the fog volume. Corrected. The +2.1 ms figure is for volumetric fog with 64³ froxels, not for `FogVolume` nodes specifically.
9. **Godot `fog_disabled`.** Was marked unverified. It is a documented spatial render mode in the stable docs. Still to be run in the 4.8 project.
10. **KOGL.** The licence page now lists a Type 0 (no conditions) and an AI-training type alongside Types 1 to 4. §10 and checklist item 23 updated.
11. **"Measured" labels.** Depth and height fog being "nearly free" and AgX being cheap are not measured rows in `rendering.md`; AgX has no timing there at all. Labels changed, and Summary item 1 now says to measure AgX. The SSAO figure is for Medium quality at half size. The AgX defaults (16.29, 1.25) come from `rendering.md`, not the tutorial page. `rendering.md` also records that `interior` alone did not keep environment light out of a 4.8.0 bake, which is now noted in §9.
12. **MadWorld.** Added the two-texture detail for the lead character and the underlying Computer Graphics World citation (via Wikipedia, not opened).

Still unverified, and marked so in the text:

- Treisman & Gelade 1980, Duncan & Humphreys 1989 and Wolfe & Horowitz 2004: the citations are correct, but the claims attributed to them rest on the standard reading of these papers, not on the opened text.
- In-editor vertex painting in Godot 4.8.
- Licence terms of e영상역사관, 국가기록원 and 서울역사아카이브.
- The year 1970 for Government Complex Seoul (it appears only in Wikipedia's categories).
- The sRGB zone table, C\* thresholds, ≤4-object limit, key:fill ratios and the per-frame budget split are the author's proposals. They are labelled [Proposal] and are not supported by any source.

Evidence quality: the only controlled experimental evidence in this report is the perception literature in §6 (lab studies on abstract displays and colour chips). Everything about INSIDE, Portal, Control, Mirror's Edge, Skyrim and Sunset Overdrive is practitioners describing their own work. Seif El-Nasr et al. is peer-reviewed but qualitative, with an informal demo and no statistics. No removed sources: nothing was fabricated, so nothing was deleted from the Sources list.
