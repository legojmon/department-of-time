# Department of Time: PA voice, music and sound. Options, licences, production plan

Accessed 2026-12-21. Engineering research for a game to be sold on Steam. It is not legal advice.

Evidence tags:

- **[R]**: read on the provider's own page in this session (URL and date in section 9).
- **[S]**: search-result summary or a third-party page only. Treat it as unverified.
- **[N]**: looked for and not found.

Each official source is quoted at most once, in a clause under 15 words. Everything else is paraphrase.

**Fact-check pass (2026-12-21):** an independent fact checker reopened every official terms, pricing and product page and corrected this file in place. Corrections are marked *(corrected)*. Claims that could not be confirmed on a primary source are marked *(unverified)*. Section 10 lists what changed.

---

## 0. 요약

- **방송 음성 1순위는 사람 녹음입니다.** 본인이나 지인이 녹음하고, 연기가 약하면 유료 성우를 씁니다. 여기에 방송 스피커와 낡은 테이프 느낌을 내는 처리를 겁니다. 설정상 방송은 "40년 전 총무과장의 녹음"이라 이 방식이 가장 잘 맞습니다. 음성에 대한 AI 고지 의무나 라이선스 문제도 없습니다.
- **AI로 간다면 2순위는 ElevenLabs입니다.** Voice Design으로 우리만의 목소리를 만들 수 있습니다. 같은 목소리가 영어에서도 유지되는지는 공식 문서에 없으므로 직접 들어 보고 확인해야 합니다(unverified). 상업 이용은 Starter($6/월)부터 됩니다. 웹에서는 1글자에 1크레딧이므로 Starter의 30k 크레딧이면 한국어 녹음 전체를 다시 녹음분까지 포함해 감당할 수 있습니다. 남은 1,028자로는 부족하므로 Starter나 Creator로 올려야 합니다. *(corrected)*
- **3순위는 Typecast입니다.** 한국어 성우 기반이고 Plus $19, Pro $29입니다. 게임 탑재가 별도 계약 대상인지는 문구가 모호하므로 서면 확인이 필요합니다. 한국어 정책은 별도 계약 대상의 예로 "음원 기반 신규 콘텐츠 생성 서비스"를 들기 때문에 고정 대사 게임은 해당하지 않을 가능성이 큽니다. 다만 Typecast 블로그는 회사·기관에 Business 플랜($69)을 안내하므로, 사업자로 출시한다면 Business 플랜도 예산에 넣어 두십시오. *(corrected)*
- **Suno로 음성 만들기:** Suno가 2026-10-01에 Speech(beta)를 내놨고 배경음악을 끌 수 있습니다. 그러나 한국어 지원 여부, 클립 사이의 목소리 일관성, 음성 클립별 상업 조건은 공식 자료에서 찾지 못했습니다. 다운로드 한도도 Pro 월 20회, Premier 월 60회라 짧은 대사 150줄에는 맞지 않습니다. 5줄 정도 시험해 보는 용도로만 권합니다.
- **OpenAI TTS는 권하지 않습니다.** gpt-4o-mini-tts, tts-1, tts-1-hd가 **2027-01-06에 종료**됩니다(16일 남음). 대체 모델은 /v1/audio/speech에서 돌지 않고, 대본을 글자 그대로 읽는다는 보장도 없습니다. 1월 6일 전에 임시 녹음용으로만 쓸 만합니다.
- **CapCut의 TTS와 음악 라이브러리는 게임에 넣으면 안 됩니다.** 약관은 CapCut에서 만든 콘텐츠의 일부가 아닌 형태로 소재를 단독 이용하는 것을 금지합니다. 웹사이트·앱·제품에서 제공하는 것은 "플랫폼과 경쟁하는 방식"일 때 금지됩니다. 효과음은 이 Platform Materials에 들어갑니다. Commercial Sounds(음악)는 CapCut·TikTok 안에서만 쓸 수 있습니다. CapCut은 트레일러 편집기로만 쓰십시오. *(corrected)*
- **NAVER CLOVA Dubbing도 게임 탑재용으로는 사실상 쓸 수 없습니다.** 소프트웨어 탑재는 Premium에서도 "CLOVA Voice 이용"으로만 안내됩니다. 그런데 CLOVA Voice는 실시간 API 전용이고 파일 다운로드를 지원하지 않습니다. *(corrected)*
- **음악은 Suno Pro($10/월, 연간 결제 시 월 $8) 또는 Premier($30/월, 연간 결제 시 월 $24)를 씁니다.** 유료 구독 중에 다운로드한 곡만 상업적으로 쓸 수 있고, 게임 사용은 공식 도움말에 명시돼 있습니다. 저작권 보호는 보장되지 않습니다. 드론, 스팅어, 데드존은 음악보다 사운드 디자인의 영역이므로 직접 녹음과 Sonniss·Freesound CC0 소스로 만드는 편이 낫습니다.
- **모든 오디오 파일은 이미지와 똑같이 출처 사이드카(`.prov.json`)로 관리합니다.** Steam의 Pre-Generated AI 신고에 음악과 음성을 추가합니다.

---

## 1. What the game needs

| Need | Size for the 15-minute prologue | Notes from the repo |
| --- | --- | --- |
| PA / announcement voice, Korean | 80-150 short lines, about 25-50 characters each, so about 4,000-7,500 characters in all; English later | The PA is "a recording of the first general-affairs chief", read from a forty-year-old script; off-script lines creep in later (`docs/story/02-characters.md`). Example line: "첫 과제입니다. 출구로 나가십시오. 이 방에는 흐르는 시간이 없습니다." (`docs/design/30-stage-edu-01.md`) |
| Music | Title theme; low drones; a short stinger on puzzle solve; dead-zone silence | UI design says: no music, a ventilation fan and a distant PA; the stamp is the only UI sound (`docs/design/20-ui-typography.md`). Music is therefore sparse |
| SFX | Stamps, paper, doors, fluorescent hum, HVAC, ledger devices | The stamp sound is an identity asset |
| Trailer | 60-90 s | Edited possibly in CapCut |

Implication: the voice is the largest and most exposed audio asset. Music is small (perhaps 4-8 cues). The "music" items called drones, stinger and dead zone are closer to sound design.

---

## 2. Options in detail

### 2.1 Suno (music, plus Speech beta)

**What it produces**

- Songs and instrumentals. Instrumental output comes from the Instrumental toggle or an empty lyrics box [S].
- Stems: two types on Pro, three on Premier [R pricing]. Stems do not count as extra downloads [R file types].
- File types: MP3 on all plans, on web and mobile. WAV is for Pro and Premier and is listed on suno.com; mobile downloads default to MP3. MIDI is for Suno Studio songs on Premier [R file types]. *(corrected: the help page does not say WAV is impossible on mobile; it says mobile defaults to MP3.)* Sample rate and bit depth are not stated [N].
- **Speech (beta)**, launched 2026-10-01, makes spoken audio from your own script [R blog, R help]. The help page says it is available on all Suno plans [R help].
  - Simple mode takes a free prompt. In Advanced mode the Tone field shapes delivery [R help]. (The launch post itself does not describe these controls.)
  - Background music can be switched off [R help].
  - Vocal gender and a Variety control are the only other settings [R help].
  - Languages, maximum length, export formats and Speech-specific commercial terms are not stated [N].
  - The launch post admits that accents drift: "Occasionally, British accents can wander off to Australia and back." [R blog]

**Spoken Korean**

- Korean is not listed for Speech, and no Korean user reports were found [N].
- No documented way exists to keep the same voice across separate generations [N]. That matters for 150 lines in one consistent voice.
- Pro and later plans can "record, upload, and create with your own voice" [R pricing]. Whether Speech can use that voice is [N].

**Controllability**

- Music: style prompt, lyrics or instrumental mode, Studio on Premier (MIDI, effects, automation) [R pricing].
- Speech: Tone text, gender and variety only. There is no SSML and no per-word control [R help].

**Price for this scope** [R pricing, R blog S5, R FAQ]

| Plan | Price | Downloads |
| --- | --- | --- |
| Free | $0 | 7 lifetime trial downloads, personal use only |
| Pro | $10 monthly, or $96 a year ($8 a month) | 20 a month |
| Premier | $30 monthly, or $288 a year ($24 a month) | 60 a month. The pricing page lists only 60; the 2026-08-10 blog (S5) says Premier users working in Suno Studio have no download limit *(corrected source)* |
| Platinum | $120 monthly, or $1,200 a year | 120 a month |

- Extra downloads can be bought [R pricing, R S5].
- One Speech clip is presumably one download [N]. To fit the cap, put several lines in one generation and cut them apart. Whether that cutting counts as incidental editing is unclear (see below).

**Commercial licence (Terms: revised 2026-08-10, effective 2026-09-03)** [R terms]

- Free or basic tier: lawful, personal, non-commercial use only.
- Pro and Premier: Suno assigns its right, title and interest in Output to you. That assignment stays subject to the Terms, including the commercial-use limits.
- The decisive condition is the download. You "may not commercially exploit Output that has not been downloaded by you". Commercial use needs a permitted download through an approved channel, within your allocation.
- Rights in a download are perpetual. Running out of downloads, later pricing changes or cancelling do not affect them.
- The help centre says downloads made while subscribed carry commercial rights, and lists video games as an example use [R help 9601665]. It also warns: "granting commercial use rights does not guarantee copyright protection!" [R help 9601665]
- Trial downloads never carry commercial rights [R FAQ].

**Restrictions** [R terms]

- Remixes can never be used commercially, on any tier.
- You may edit, process or convert an Output only where that use is incidental. Cutting loops or stingers out of a track may or may not count as incidental [N].
- You may not remove, alter or obscure Suno's fingerprint, watermark or metadata.
- Stream-ripping or recording an Output instead of downloading it is prohibited.
- You may not use Outputs to train other AI models.
- Suno takes a worldwide, perpetual, sublicensable licence to your Output, including for improving its models.
- Rights holders may be entitled to collect revenue when Outputs are distributed on third-party platforms. How that touches a Steam soundtrack DLC or a YouTube trailer is [N].
- There is no AI-disclosure duty. Suno may identify Outputs publicly as made with Suno.

**Terms that change over time**

- Download caps started 2026-09-03 and also apply to songs made before that date [R FAQ].
- Suno says new models "developed in partnership with the music industry" are coming, and all earlier models will then be retired [R blog S5] *(corrected: confirmed on Suno's own blog; the FAQ does not mention it)*. Retiring a model does not affect existing songs [R FAQ].
- **Practical rule:** download every final file and stem in the same month you make it, while subscribed. Do not count on regenerating a variation later.

**Content ID**

- Suno's help pages say nothing about Content ID [N].
- YouTube lets you dispute a claim if you hold the rights [S].
- Third-party guides advise keeping the song URL or ID, the creation date, proof of payment and the prompts [S]. The provenance sidecar in section 7 stores exactly these.

**Steam:** music and sound count as AI content in the content survey (section 4).

**Verdict**

- **Music: yes.** This is the owner's choice and it is licensable on Pro or Premier.
- **PA voice: test only.** Try five Korean lines with music off, in the same month as the music downloads.

#### 2.1a Bark (Suno's open-source TTS)

- MIT licence, and the README says it is available for commercial use [R GitHub].
- Korean is listed.
- Output runs about 13-14 s per generation and varies widely between runs. It can add music or noise, it cannot clone a voice, and it was built for research [R GitHub].
- **Verdict:** no. It is not controllable or consistent enough for 150 lines.

### 2.2 OpenAI text-to-speech API

**What it produces** [R guide]

- Models: `gpt-4o-mini-tts`, `tts-1` and `tts-1-hd` on `/v1/audio/speech`.
- Thirteen voices: alloy, ash, ballad, coral, echo, fable, nova, onyx, sage, shimmer, verse, marin and cedar. Marin and cedar are recommended for quality. `tts-1` and `tts-1-hd` support only a subset that excludes ballad, verse, marin and cedar [R guide] *(added)*.
- `gpt-4o-mini-tts` takes `instructions`, which can steer accent, emotional range, intonation, impressions, speed, tone and whispering.

**Korean**

- Supported, because language support follows Whisper's list [R guide].
- The voices are optimised for English [R guide].
- No Korean listening reports were found [N]. Developers report that pitch and speed instructions are followed inconsistently [S].

**Output** [R guide]

- MP3 by default; also Opus, AAC, FLAC, WAV and PCM.
- PCM is 24 kHz, 16-bit, without a header.

**Deprecation (decisive)** [R deprecations]

- All three TTS models were announced deprecated on 2026-10-01 and **shut down on 2027-01-06**.
- The named replacement is `gpt-realtime-2.1-mini`, and "The listed text-to-speech replacement can't run on /v1/audio/speech".
- That replacement runs only on the Realtime API [R model page].
- OpenAI also warns that speech from the replacement may not match the text word for word [R deprecations].
- Consequence: after 6 January no pickups, no English version in the same voice, and no verbatim scripted reads through a supported path.

**Price** [R pricing, R model page]

| Model | Price |
| --- | --- |
| `gpt-4o-mini-tts` | $0.60 per 1M text input tokens; $12 per 1M audio output tokens |
| `tts-1` | $15 per 1M characters |
| `tts-1-hd` | $30 per 1M characters |
| `gpt-realtime-2.1-mini` | $0.60 per 1M text input tokens; $20 per 1M audio output tokens (audio input $10; text output $2.40) |

- At about 20k characters with takes, `tts-1-hd` costs about $0.60. Cost is not the issue.

**Licence**

- Services Agreement (effective 2026-01-01): "OpenAI hereby assigns to Customer all OpenAI's right, title, and interest" in Output. Output may not be used to build competing models [R].
- The TTS guide says the usage policies require "a clear disclosure to end users that the TTS voice they are hearing" is AI-generated and not human [R guide].
- The Usage Policies page itself (updated 2026-12-17) has no explicit disclosure sentence. It does prohibit using someone's voice without consent, and impersonation [R].
- To comply, add a credits line, a store-page note and the Steam disclosure.
- Custom voices need a consent recording and are limited to eligible customers [R guide, R blog].

**Verdict:** not for the shipped voice. It is usable only as a scratch track generated before 2027-01-06.

### 2.3 ElevenLabs

**What it produces**

- Speech: Korean is listed for Eleven v4, v4 Turbo, v3, v3 Conversational, Multilingual v2 and Flash v2.5 [R models]. (Turbo v2.5 is deprecated.)
- v4 is described as the most emotive model, and v3 offers dramatic delivery. On the models page only v4 Turbo and v3 Conversational list audio tags for fine-grained control [R models].
- Character limit per request: 5,000 for v3, 10,000 for Multilingual v2, 40,000 for Flash v2.5, 100,000 for v4 [R models].
- Voice cloning: Instant from Starter, Professional from Creator [R pricing]. Voice Design builds a synthetic voice from a text description, so no real person's consent is needed. Voice Design v4 is the default. The guide recommends naming the language and region in the prompt, and says Professional Voice Clones give the most consistent quality [R Voice Design docs]. The owner's ElevenLabs connector exposes `creative_design_voice` in this session.
- **Whether one designed voice keeps its identity when speaking both Korean and English is not stated (unverified).** Test it before relying on "one voice for both languages".
- Music and sound effects are also available (2.3a).

**Korean quality**

- Vendor demo pages exist [S].
- A Korean-language Unite.ai review (2026-09-21, updated 2026-12-14) found that community Voice Library voices vary a lot in quality. It also found that v3 obeys tags such as [whispers] **inconsistently**: one whisper tag was ignored and a laugh tag was skipped. Punctuation, not tags, set the pauses. The review tested English and Spanish, **not Korean** [third-party, read] *(corrected: the earlier text said v3 tags control pauses and whispers)*.
- No independent blind Korean test was found [N]. A listening test is needed (section 6).

**Output** [R pricing, re-checked]

- 128 kbps, 44.1 kHz on Free and Starter.
- 128 and 192 kbps from Creator.
- 44.1 kHz PCM through the API from Pro.

**Price** [R pricing]

| Plan | Price | Credits a month |
| --- | --- | --- |
| Starter | $1 for the first month, then $6 (or $60 a year) | 30k |
| Creator | $11 for the first month, then $22 (or $220 a year) | 121k |
| Pro | $99 (or $990 a year) | 600k |

- Credit cost *(now verified)*: on the website every model costs 1 credit per character. Through the API, v4, v3 and Multilingual v2 cost 1 credit per character, and Turbo, Flash and v3 Conversational cost 0.5 [R pricing].
- Korean pass: about 4-7.5k characters times three or four takes, so 15-30k characters. That fits Starter's 30k credits, with little room to spare at the top of the range.
- Korean plus English: Creator.
- The account currently has 1,028 characters left until about January 10. That is not enough, so the plan must be upgraded.

**Licence (Terms updated 2026-10-09)** [R terms]

- Free plan: "you may only use the Services for non-commercial purposes".
- Paid plans may use the services commercially, subject to the Prohibited Use Policy.
- You retain all rights in your Output, as between you and ElevenLabs. ElevenLabs still takes a broad, perpetual licence to your Content so it can provide and improve the Services. The Terms warn that other users may receive identical or similar Output [R terms].
- You may create a voice model only of your own voice or of one you are authorised to use [R terms].
- The Terms carry no AI-disclosure duty. *(corrected)* The Prohibited Use Policy (2026-10-09) adds a limited one. You must disclose AI where the law requires it, or where people interacting with the AI would otherwise be materially misled. It also bars disguising AI-generated content or evading detection [R use policy]. A pre-recorded PA voice in a game, with an AI credit line and the Steam disclosure, should satisfy this. That is an inference, not vendor guidance.
- After cancelling you keep access until the end of the paid period. Export your files before then.

**Restrictions to note**

- A Voice Library voice can be removed by its owner. The effect on later pickups was not checked [N]. Prefer a Voice Design voice owned by this project.

**Steam:** AI voice is Pre-Generated content (section 4).

**Verdict: the best AI route.**

- One designed voice may serve Korean and English (unverified; test it).
- The API gives request IDs, so provenance can be automated.
- The connector already exists in this session.

#### 2.3a Eleven Music and sound effects

- Music Terms (updated 2026-10-09) [R]: every plan from Free to Enterprise Music Lite has "Standard" media rights. These allow all online and offline commercial use except film, TV, radio and Studio Games. Only Enterprise Music has no carve-outs.
- An **Indie Game** has earned under $500,000 since release, net of platform fees, refunds and chargebacks. Its developer's games must also have earned under $1M in the last financial year. Only Studio Games are carved out, so Indie Games fall under Standard rights by implication. The table does not name them [R].
- If the game stops qualifying, you have 60 days to move to a plan that permits Studio Games. Copies distributed before that deadline may keep the music [R].
- **Eligibility** *(added)*: Free, Starter, Creator and Pro are for "individuals only". Scale needs fewer than 10 employees and Business fewer than 50 [R].

| Plan | Eligibility | Attribution | Soundtrack streaming distribution | Generation a month | Downloads a month |
| --- | --- | --- | --- | --- | --- |
| Free | Individuals | Required | Prohibited | 11 min | None |
| Starter | Individuals | Not required | Prohibited | 17 min | 30 min |
| Creator | Individuals | Not required | Permitted | 62 min | 250 min |
| Pro | Individuals | Not required | Permitted | 304 min | 500 min |

- Music costs about 900 credits a minute, and the pricing page says this varies by plan [R pricing]. The Music Terms' minute caps govern.
- Note: the Music Terms give Free "Standard" commercial media rights, but the general Terms make Free non-commercial and Free has no downloads. Treat Free as unusable.
- **Verdict:** a licensed fallback for music. To release the soundtrack on streaming services, Creator is the minimum.

### 2.4 Typecast (Neosapience)

**What it produces** [R pricing]

- Korean AI voice actors.
- Speed control from Plus.
- From Pro: Smart Emotion and Custom Emotion presets, plus intonation and pitch.

**Korean quality**

- Typecast is a Korean company with a Korean-native catalogue and Korean demo pages [S].
- No independent test was found [N].

**Output** [R pricing]

- 44.1 kHz on paid plans, 16 kHz on Free.
- The file format is not stated [N].

**Price** [R pricing]

| Plan | Price | Credits a month (about) |
| --- | --- | --- |
| Free | $0 | 3,000 lifetime credits, about 5 min |
| Basic | $5 (or $54 a year) | 30k, about 35 min |
| Plus | $19 (or $204 a year) | 40k, about 50 min |
| Pro | $29 (or $312 a year) | 75k, about 90 min |
| Business | $69 (or $744 a year) | 200k, about 250 min |

- This scope is roughly 8-15 minutes of audio with takes. Plus or Pro covers it.

**Licence** [R pricing, R policy, R help]

- Free plan: "Attribution is required for all content downloaded on the Free plan" [R pricing], and it has no commercial licence. Paid plans include a commercial licence, and attribution is optional.
- The policy grants a non-exclusive, non-transferable right to use generated audio for personal or commercial purposes.
- The policy does not say who owns the audio [N]. Voice actors keep ownership of their voice models [R policy].
- After the plan ends: "After expiration, you may continue using previously downloaded audio" [R policy]. New edits and new downloads then need an active plan. Pickups therefore need a new subscription.
- Separate agreements are required for integrating the audio into automated systems or content-creation programs [R policy]. *(narrowed)* The Korean policy's example of this is services that use the audio inside automatic generation programs, such as a service that generates new content from the audio [R kr policy]. A game that plays fixed pre-rendered lines is probably not that, but the policy never mentions games. Get confirmation.
- Each separate branch or company needs its own subscription. The Korean policy adds that affiliates with their own business registration subscribe separately [R policy, R kr policy].
- *(corrected)* The help centre (2025-07-08) says plans are chosen by user type whatever the purpose; Business is for businesses wanting customised solutions [R help]. Typecast's own blog (2026-09-09) points companies, public institutions and agencies to business pricing rather than personal-creator plans [R S25]. A sole individual developer can likely use Plus or Pro. If the game ships under a registered company, budget for Business ($69) or get written confirmation.
- The Korean policy also lists API services and custom-voice services as separate-contract items [R kr policy].

**Verdict**

- A strong Korean-native alternative.
- Before shipping, get Typecast's written confirmation that Plus or Pro covers a Steam game with pre-rendered lines for a sole developer. Ask also whether a registered company needs Business.
- English needs a different voice.

### 2.5 Supertone Play (Supertone; pages now hosted by Antinode Audio)

- Antinode Audio's home page says the Supertone product line is moving to Antinode Audio. It names Clear, Air and Shift. Antinode Audio Co., Ltd. is in Yuseong-gu, Daejeon. Existing licences and purchased voices remain valid [R antinodeaudio.com]. *(corrected)* That page does not name Supertone Play. However, the Supertone Play FAQs and support articles now redirect to antinodeaudio.com, so Play appears to be part of the move. Whether Play itself is rebranded is unverified.
- FAQ 2 (2026-09-14) says Starter plans and above allow unlimited commercial use without attribution. Businesses may use individual plans, and Free gets 3,000 credits a month [R FAQ 2].
- *(now verified)* FAQ 1 (2026-09-14) says Supertone Play supports Korean, English and Japanese. Commercial use is allowed during the free trial if "Supertone Play" is credited; paid subscribers need no credit [R FAQ 1]. Neither FAQ says who owns the generated audio [N].
- Prices (unverified, from a search summary of a Supertone help article that returned HTTP 403 when opened): Starter $2.99 a month, Creator $14.99, Pro $79.99 [S]. The subscription host `play.supertone.ai` did not resolve.
- Formats and emotion controls were not found [N].
- **Verdict:** check again after the brand transition settles. Its Korean support and paid-plan commercial use are now confirmed. It is still not a first choice while its prices and ownership terms cannot be read.

### 2.6 NAVER CLOVA (Voice and Dubbing)

**Free NAVER CLOVA Dubbing**

- Attribution is required, and use and commercial use are limited [R NCP overview].
- Not usable for Steam.

**Paid NAVER Cloud Platform (NCP) CLOVA Dubbing**

- The overview says paid use is commercial without attribution [R overview, updated 2026-11-24].
- Standard: generated files can be downloaded for content creation, but only for personal and non-profit use. Paid sale or resale needs Premium [R service plan, KO and EN].
- *(corrected)* **Product or service embedding (hardware, software)** is not allowed on Standard. On Premium the cell reads "네이버 클라우드 플랫폼의 CLOVA Voice 이용" [R service plan]. The English version says embedding is through NCP CLOVA Voice. CLOVA Voice is real-time API only, with no file download (below). So shipping pre-rendered voice files inside a game does not appear to be offered on either plan. Whether a game counts as "content made for paid sale" with downloads allowed is unclear (unverified). It would need NAVER's written confirmation.
- Premium covers broadcast, advertising and public-address use in buildings and venues; Standard does not [R service plan].
- Prices were not found [N]. A search summary of NCP's price table says Premium includes 100 projects, 150 downloads and 180,000 characters a month, and Standard 20 projects, 40 downloads and 30,000 characters (unverified) [S].

**NCP CLOVA Voice (API)**

- "CLOVA Voice 는 반드시 실시간 API 호출 방식으로 이용해야 합니다." There is no file download, and neither the API nor generated files may be resold [R policy, 2026-11-24].
- So CLOVA Voice cannot be used for pre-rendered game files. Calling it at run time would break the project's no-run-time-generation rule.

**Verdict** *(corrected)*: NAVER routes software embedding to real-time CLOVA Voice, so neither CLOVA product fits pre-rendered game audio. Dubbing Premium is possible only if NAVER confirms in writing that downloaded files may ship inside a paid game. Its price is also unknown. Do not plan on it.

### 2.7 CapCut (TTS and music library)

**TTS**

- Neither the Terms of Service (2026-04-15) nor the Materials License Agreement (2026-01-22) mentions TTS or AI voices [R; N for TTS].
- The Terms license "Company Content" as non-transferable and revocable, for your projects only. The licence can be ended at any time. Commercial use on the CapCut app, desktop and web follows the Materials License [R ToS].
- *(added)* Some AI features use third-party AI technology and APIs, and those providers' terms then apply. CapCut gives no warranty that generated content is legal or appropriate. The Terms do not say who owns AI-generated output [R ToS].

**Materials and music** [R Materials License]

- Platform Materials include video clips, pictures, stickers, text effects, fonts and **sound effects**. Music Materials are the licensed music library. Voice or TTS is not named in either definition.
- Commercial use is allowed only for materials carrying the commercial (Dual Use) mark.
- Mixing a Dual Use material with a non-commercial one makes the whole piece non-commercial.
- Dual Use materials may be edited only on the platform, and after export they must be shown without further changes.
- Materials may not be exploited on a stand-alone basis, meaning not as part of content you create on the platform. *(corrected)* The separate bar on making materials available for download, sale or distribution in other websites, apps or products is limited to use "in any manner that competes with the Platform". The stand-alone clause is the one that rules out shipping a CapCut audio file inside a game.
- Dual Use content may be used commercially as promotional or advertising material, including distribution via other online media.
- Content containing a Commercial Sound (music) may be shared only within CapCut, TikTok and TikTok for Business. Other platforms need separate permission from the rights holders.

**Verdict**

- Never ship CapCut TTS or CapCut library audio in the game.
- For a trailer on Steam or YouTube, never use CapCut library music (Commercial Sounds). Dual-Use-marked sound effects may technically be allowed in promotional videos on other online media. Avoid them anyway, because the trailer audio should match the game's cleared, sidecar-tracked audio.
- Use CapCut only as an editor for the game's own cleared audio and footage.

### 2.8 Another good method: Google Gemini TTS (Cloud Text-to-Speech)

- Models: `gemini-2.5-flash-tts` and `gemini-2.5-pro-tts` are GA. `gemini-2.5-flash-lite-preview-tts` and `gemini-3.1-flash-tts-preview` are in preview [R docs]. *(added)* The docs also call Gemini 3.8 Flash TTS and 3.8 Flash-Lite TTS GA, but the pricing page labels them Preview. Their status is unverified.
- **ko-KR is listed as GA** in the docs' general "available languages" table. *(corrected)* The page has no per-model language breakdown, so "GA for 2.5 Flash and Pro" specifically is unverified.
- Style, accent, pace, tone and emotion are steered with natural-language prompts. Markup tags such as [whispering] and [short pause] are in preview. Emotion tags like [scared] may be read aloud, so the docs prefer a style prompt.
- Output formats (unary): LINEAR16 (default), ALAW, MULAW, MP3 and OGG_OPUS. Each output is capped at about 655 s, and the text and prompt fields are limited to 4,000 bytes each [R docs].
- Licence: "Google does not assert any ownership rights in any new intellectual property" in Generated Output [R Service Specific Terms §20(a)]. Output may not be used to build competing or substitute models (§17). No disclosure clause was found in the part read [N].
- *(added)* §20(d) bars using a Generative AI Service as part of an application likely to be accessed by under-18s. That concerns calling the service from the app, not pre-rendered Output. It is one more reason never to call Gemini at run time.
- *(corrected: the price is now found)* [R Cloud TTS pricing]. Gemini 2.5 Flash TTS costs $0.50 per 1M text tokens in and $10 per 1M audio tokens out. Gemini 2.5 Pro TTS and 3.1 Flash TTS (Preview) cost $1 in and $20 out. Audio is 25 tokens per second, and Gemini TTS has no free tier. About 100 minutes of takes (6,000 s, 150k audio tokens) costs about $1.50 on Flash or $3 on Pro.
- **Verdict:** a credible, cheap fallback with a clear licence. Add it to the A/B test if ElevenLabs disappoints.

Azure Neural TTS (brief): a Microsoft moderator answered a question about a game on 2022-09-27. The answer says a paid pay-as-you-go subscription may be used for personal and commercial purposes, and that free-credit subscriptions should not be used commercially [R, old]. *(corrected)* The answer itself never mentions games, Steam or shipping audio files inside a product, and it is not a licence. Current terms were not read [N].

### 2.9 Recording a human (owner or friend) with heavy PA and radio processing

**What it produces**

- Exactly the intended Korean delivery: polite, flat and slightly wrong.
- It fits the story, in which the PA is a decades-old recording of a real (in-fiction) person.
- Off-script lines (O5: who edits the tape) can be made by real tape-style splicing from a recorded word bank. The edit is then audible in the fiction.

**Cost**

- The owner or a friend costs nothing beyond a decent USB or XLR microphone and a quiet, dead room.
- A professional through Kmong:
  - The category page FAQ quotes typical fees of ₩50k-300k. It gives ₩50-100k for 30 s and ₩150-300k for 5 minutes or more. Emotional or character acting can cost two to three times as much [R Kmong category FAQ]. *(corrected: the category page shows no individual listings.)*
  - Individual listings (unverified, search summary only) [S]: one charges ₩30,000 per 500 characters excluding spaces and quotes games separately. Another charges ₩70,000 for up to 500 characters, games included, plus ₩10,000 per extra 100 characters.
  - At 4-7.5k characters that is roughly ₩240k-770k, before any character-acting premium (unverified, rough).

**Licence**

- The project owns the recording. Get a short signed release from the performer covering:
  - perpetual, worldwide use in the game, its updates, localisation and marketing;
  - editing and processing of the recording;
  - an explicit statement on whether the voice may ever be used to train or clone a model (recommend no, unless separately agreed).
- In Korea, item (타) of Article 2(1) of the Unfair Competition Prevention Act protects identity markers, voice explicitly included, of people who are widely known in Korea and whose identity has economic value. It covers unauthorised use of them in your business against fair commercial practice. It took effect on 2022-04-20 [read: Law Times, 2021-11-19, a third-party legal newspaper; not the statute text]. A contract covers everyone else.
- No AI disclosure is needed for the voice.

**Processing chain**

Offline, reproducible and recorded in the sidecar:

1. Record dry at 48 kHz, 24-bit.
2. Edit and de-noise.
3. Gentle compression.
4. Band-limit like a ceiling horn speaker: high-pass around 300-400 Hz, low-pass around 4-5 kHz. This is a design starting point, not a sourced figure.
5. Light saturation.
6. Tape age: wow and flutter, hiss, a slight pitch drift.
7. Convolution reverb with a corridor impulse response.

Alternative to step 7 is "worldizing": play the line through a real speaker in a stairwell and re-record it. Walter Murch used this for radios and loudspeakers [S].

In the engine, play the processed line from `AudioStreamPlayer3D` nodes at the ceiling-speaker positions, with room reverb buses. Keep the dry master so the line can be re-processed.

**Verdict: first choice for the shipped Korean PA.** English later needs an English performer, or the same person if fluent.

---

## 3. Comparison

| Option | Spoken Korean, controllable | Instrumental music | Commercial basis for Steam | Main risk | Rough cost for this scope |
| --- | --- | --- | --- | --- | --- |
| Human + PA chain | Yes, full control | n/a | Own recording plus a signed release | Acting quality, recording time | ₩0, or about ₩240-770k professional (unverified) |
| ElevenLabs | Yes (v3/v4, tags, Voice Design); Korean quality unverified | Eleven Music (indie games OK; individuals-only plans up to Pro) | Paid plan; you retain rights | Korean naturalness; one voice for KO+EN unverified | $6-22 a month |
| Typecast | Yes (Korean actors, emotion on Pro) | No | Paid plan, commercial licence | Separate-agreement clause (probably not games, unconfirmed); companies may need Business; pickups need an active plan | $19-29 a month ($69 Business) |
| Gemini TTS | Yes (prompts), ko-KR GA in general table | No | Google asserts no ownership | Quality untested | About $1.50-3 for this scope |
| Suno Speech | Unknown [N] | Suno music: yes | Paid plan plus a download | Korean, voice consistency, download cap | Inside the music subscription |
| Suno music | n/a | Yes, WAV and stems | Paid plan plus a download; games named in the help centre | No copyright guarantee; only incidental edits allowed; old models will be retired | $10-30 a month |
| OpenAI TTS | Yes, voices English-optimised | No | Customer owns Output; disclosure required | **Shutdown 2027-01-06** | under $1 |
| Supertone Play | Yes (Korean listed in its FAQ) | No | Starter and up, no attribution | Prices unverified; ownership unstated; rebrand | About $3-15 a month (unverified) |
| CLOVA Dubbing (NCP Premium) | Yes | No | Premium for paid sale; **software embedding only via real-time CLOVA Voice** | Pre-rendered files in a game appear not to be offered; price [N] | [N] |
| CapCut TTS / library | Yes / n/a | Library only | **Not for games**; Commercial Sounds only on CapCut and TikTok | Stand-alone use is prohibited | in CapCut plan |
| Bark | Yes, poorly | n/a | MIT | Quality and consistency | free, needs a GPU |

---

## 4. Steam and Korean disclosure

**Steam**

- The content survey's AI section covers "content such as artwork, sound, narrative, localization, etc." [R Steamworks].
- Pre-Generated content must be described.
- Valve says efficiency gains are not the focus of the section.
- You promise that the game matches its marketing materials.
- Any Suno or Eleven music, or any AI voice, that ships is Pre-Generated AI content. Add it to the same disclosure as the images (ADR 0008, `docs/legal/ai-disclosure.md`).
- A human-recorded PA needs no voice disclosure.
- Whether the disclosure text appears on the store page is not stated on the Steamworks page [N]. Press reports say it does [S, from imagegen.md].

**Korea**

- The AI Basic Act has been in force since 2026-01-22.
- etoday (2026-01-21) reports the science ministry's (MSIT) explanation [read: third-party news, not the statute]. Labelling duties fall on AI developers and on businesses that build services on AI models, foreign ones included. Individuals, YouTubers and creators, media outlets and film producers are outside the Act. Games are not mentioned.
- The same article reports that fines and fact-finding are both deferred for at least one year.
- The game generates nothing at run time (imagegen R10), so it most likely falls outside the Act. That is not confirmed.
- A credits line naming the tools costs nothing and also satisfies OpenAI's disclosure rule if OpenAI is ever used.

---

## 5. Ranked recommendation

### PA voice

1. **A human recording (owner or friend; a paid Korean voice actor if the acting is weak) through the PA and tape chain.** It fits the fiction (an old recording, later tape edits), gives full control of Korean delivery, needs no AI licence or disclosure, and allows pickups whenever the performer is available.
2. **ElevenLabs with a Voice Design voice owned by the project** (Starter $6 now; Creator $22 when English starts). It is the best AI path: multilingual models (whether one designed voice stays the same in Korean and English is unverified), an API with request IDs, already connected. Use it now for the **scratch track**, and as the final voice if it wins the A/B test.
3. **Typecast Plus or Pro** (Business if shipping as a company). The Korean-native alternative. Get written confirmation for game use before shipping.
4. **Google Gemini TTS.** Clear ownership terms and a cost of a few dollars. Test it if 2 and 3 disappoint.
5. **Suno Speech (beta).** Test five lines only. It could suit a one-off line spoken over the title music, if Korean works.
6. **OpenAI `gpt-4o-mini-tts`.** Scratch lines only, and only before 2027-01-06.
7. Supertone Play: not until its prices and ownership terms can be read. CLOVA Dubbing Premium: effectively excluded, because NAVER routes software embedding through real-time CLOVA Voice; only NAVER's written confirmation could change that.
8. CapCut TTS and Bark: do not use.

### Music

1. **Suno Pro, or Premier if Studio, MIDI or more than 20 downloads a month are needed.**
   - Title theme.
   - A diegetic "bureau hold music" muzak loop heard through the PA. It is cheerful, out of place and on tone.
   - One or two sparse underscore beds.
   - Download WAV and stems in the same subscribed month.
2. **Eleven Music on Starter** as the licensed fallback (indie games allowed; Starter through Pro are for individuals only). Use Creator if the soundtrack will be released on streaming services.
3. **Drones, the solve stinger and the dead zone are sound-designed, not generated:**
   - Field recordings: fluorescent ballasts, HVAC, a lift motor.
   - Sonniss GDC bundles: royalty-free, no attribution, unlimited projects; "Use for AI/ML training is strictly prohibited under our license terms." [R]
   - Freesound CC0 sounds, or CC BY with credits. Never CC BY-NC: "you can't earn any money with the piece of work you create!" [R FAQ]
   - The stinger is built from the stamp (the game's only UI sound) plus a small bell and a tape stop.
   - The dead zone is the HVAC cutting out, a low room tone and a low-pass on the master bus.
4. CapCut library: never, for the game or the trailer.

---

## 6. Decision gate: a blind A/B test (one afternoon)

1. Choose 10 representative lines:
   - neutral instruction;
   - praise that sounds wrong ("잘하셨습니다. 케이크는 귀하의 것이었습니다.");
   - the stock phrase "반출 결재.";
   - a number or time read aloud;
   - one off-script line.
2. Write numbers and times out in Hangul for the TTS candidates, for example "17:52" as "열일곱 시 오십이 분". Words that sound alike, such as 결재 and 결제, are checked by ear.
3. Produce the 10 lines with:
   - (a) the owner's voice;
   - (b) an ElevenLabs Voice Design voice;
   - (c) a Typecast announcer-type voice;
   - (d) Suno Speech, if it speaks Korean.
4. Run all of them through the same PA chain and play them in-engine in the edu_01 room.
5. The owner and two other listeners rank them blind.
6. Record the result in `docs/DECISIONS.md` (open item O4).

---

## 7. Production plan

### 7.1 Who does what

| Step | Who | Output |
| --- | --- | --- |
| Lock the PA script as loc keys (for example `pa.edu01.enter`) in the game's translation files, with a TTS-reading column for Hangul-spelled numbers | Agent drafts, owner approves | Script of record; text hash per line |
| Subscribe: Suno Pro or Premier for one or two months; ElevenLabs Starter (or Creator later) | Owner (payment) | Invoice IDs for the sidecars |
| Write `tools/audiogen/` modelled on `tools/imagegen/` | Agent | `plan`, `run` (ElevenLabs and Gemini API adapters, key from an environment variable only), `record --source suno\|typecast\|human\|library\|elevenlabs-connector`, `process` (PA and tape chain as a logged post step), `review`, `promote`, `audit` |
| Scratch VO for all lines (ElevenLabs, or OpenAI before 2027-01-06) | Agent runs, owner approves spend | Timed placeholder lines in-engine |
| Blind A/B test (section 6) | Owner plus two listeners | Decision O4 |
| Final VO: recording session (about 1-2 h) or final TTS pass | Owner or performer; agent edits and processes | Dry masters plus processed files |
| Music in the Suno web UI: Instrumental toggle; no artist names, no uploads, Remix or Cover; download WAV and stems while subscribed | Owner | Suno masters, song URLs and IDs |
| `record` each download at once, with plan and download date | Agent | Sidecars |
| SFX: own Foley (stamps, paper, steel cabinets), Sonniss, Freesound CC0 or CC BY | Agent and owner | Library sidecars with licence and URL |
| Godot import, buses, 3D PA speakers; `AudioStreamInteractive` for title-theme transitions | Agent | Scenes and bus layout |
| Disclosure: `docs/legal/ai-disclosure.md`, Steam survey text, in-game credits | Agent drafts, owner submits | Disclosure entries |
| Trailer: edit in CapCut with only cleared game audio and the Suno theme | Owner | 60-90 s trailer |

### 7.2 Files and formats

```
audio/                              masters, outside the Godot project (like art/), Git LFS
  _inbox/                           gitignored drop folder
  vo/pa/ko/  vo/pa/en/              dry masters + <id>.prov.json
  music/                            provider bytes exactly as downloaded (WAV, stems)
  sfx/                              recordings and library files + sidecars
game/assets/generated/audio/...    shipped AI-derived files, each with <file>.prov.json (audited)
game/assets/audio/...              shipped human or library files, each with a sidecar (audited too)
```

- Masters stay unmodified. Suno forbids removing its watermark or metadata, and imagegen R9 keeps provider bytes as they are.
- The repository already sends `*.wav`, `*.ogg` and `*.mp3` to LFS (`.gitattributes`).
- Human recordings: 48 kHz, 24-bit WAV. AI output: the best available (ElevenLabs PCM 44.1 kHz on Pro through the API, otherwise WAV or 192 kbps; Typecast at 44.1 kHz; Suno WAV).
- Shipped formats follow the Godot guidance [R docs]: Ogg Vorbis for speech, music and long ambiences; WAV for short, frequently repeated SFX. Loop points are set at import.
- Every export preset already excludes `*.prov.json` (ADR 0008). Extend `audit` to `.wav`, `.ogg` and `.mp3`.

### 7.3 Provenance sidecar for audio

This is the ADR 0008 schema with audio fields added.

```json
{
  "schema": "dot.audiogen.provenance/1",
  "asset_id": "mus_title-theme__a0003-01",
  "file": "mus_title-theme__a0003-01.wav",
  "sha256": "…", "bytes": 0, "duration_s": 0.0, "sample_rate": 48000, "channels": 2, "bit_depth": 24,
  "created_utc": "…",
  "request": {"id": "a0003", "manifest": "tools/audiogen/requests/a0003_title-theme.yaml", "manifest_sha256": "…", "use": "music", "owner": "audio"},
  "generator": {"provider": "suno", "model_returned": "<as shown in UI>", "params": {"instrumental": true, "style": "…"},
                "params_verified": false},
  "source": {"kind": "web-ui", "url": "https://suno.com/song/<id>", "job_id": "<song id>",
             "plan_at_download": "pro", "download_utc": "…", "invoice_ref": "<owner's invoice id>",
             "terms": "Suno ToS rev. 2026-08-10, eff. 2026-09-03; help 9601665 (video games listed)"},
  "script": null,
  "prompt": {"final_text": "…"},
  "derived_from": [],
  "post": [{"step": "trim_loop", "tool": "tools/audiogen/post.py", "params": {"loop_start_s": 0.0}}],
  "performer": null,
  "review": {"status": "approved", "by": "…", "date": "…", "checklist": {"no_artist_names_in_prompt": true, "no_uploaded_audio": true, "no_remix": true}},
  "license": {"status": "ai-generated", "commercial_basis": "paid-plan download", "contains_real_person_voice": false},
  "ship": {"intent": "candidate", "clearance": "cleared", "steam_disclosure": "pre-generated", "shipped_as": []}
}
```

**Voice lines** set three fields:

- `script`: `{"loc_key": "pa.edu01.enter", "lang": "ko", "text_sha256": "…"}`. With this, CI can flag a stale VO file when the loc text changes after recording.
- `generator`: provider, `voice_id` and model, for an AI voice.
- `performer`: a release-form ID and date, for a human voice.

**Licence status** takes one of these values: `human-made`, `ai-generated`, `ai-generated+human-edited`, `third-party` (with the licence named, for example CC0, Sonniss GDC 2024 or CC BY with the author).

Connector output (for example the ElevenLabs connector in this session) is recorded as `source.kind: connector` and stays concept-only until its terms are noted, the same rule as imagegen R8.

### 7.4 Proposed ADR 0011 (audio)

ADR 0011 would mirror ADR 0008 for audio:

- sidecars for every audio file;
- masters kept in `audio/`;
- only cleared files under `game/assets/…`;
- no CapCut library or TTS audio in the game or the trailer;
- Suno and Eleven files only from paid-plan downloads;
- the PA voice chosen by the section 6 test;
- every shipped AI audio file listed in `docs/legal/ai-disclosure.md`;
- no generative calls at run time.

---

## 8. Open questions and uncertainty

See the `uncertain` list in the structured result. The most important open items:

1. Does Suno Speech speak Korean, keep one voice across clips, and count each clip as a download?
2. Is cutting stingers and loops out of a Suno track allowed as incidental editing?
3. Is a Steam game with pre-rendered Typecast lines an integration that needs a separate agreement, and does a company need the Business plan?
4. What does Supertone Play cost, and who owns its output? May CLOVA Dubbing Premium files ship inside a paid game at all?
5. Is ElevenLabs' Korean good enough, and does one Voice Design voice stay the same in Korean and English? Only listening tests can answer that.

---

## 9. Sources (all accessed 2026-12-21)

| ID | Source | URL |
| --- | --- | --- |
| S1 | Suno Terms of Service (rev. 2026-08-10, eff. 2026-09-03) | https://suno.com/terms |
| S2 | Suno pricing | https://suno.com/pricing |
| S3 | Suno help: rights with a paid subscription | https://help.suno.com/en/articles/9601665 |
| S4 | Suno help: downloads, models and Terms FAQ | https://help.suno.com/en/articles/13614785 |
| S5 | Suno blog: downloads policy and Terms update (2026-08-10) | https://suno.com/blog/suno-updates-tos |
| S6 | Suno blog: Introducing Speech (beta) (2026-10-01) | https://suno.com/blog/introducing-speech-beta |
| S7 | Suno help: What is Suno Speech (beta)? | https://help.suno.com/en/articles/14617089 |
| S8 | Suno help: file types | https://help.suno.com/en/articles/13926081 |
| S9 | Bark repository | https://github.com/suno-ai/bark |
| S10 | OpenAI text-to-speech guide | https://developers.openai.com/api/docs/guides/text-to-speech |
| S11 | OpenAI deprecations | https://developers.openai.com/api/docs/deprecations |
| S12 | OpenAI API pricing | https://developers.openai.com/api/docs/pricing |
| S13 | OpenAI `gpt-realtime-2.1-mini` model page | https://developers.openai.com/api/docs/models/gpt-realtime-2.1-mini |
| S14 | OpenAI Services Agreement (eff. 2026-01-01) | https://openai.com/policies/services-agreement/ |
| S15 | OpenAI Usage Policies (2026-12-17) | https://openai.com/policies/usage-policies/ |
| S16 | OpenAI blog: audio model updates | https://developers.openai.com/blog/updates-audio-models |
| S17 | ElevenLabs pricing | https://elevenlabs.io/pricing |
| S18 | ElevenLabs Terms of Use (2026-10-09) | https://elevenlabs.io/terms-of-use |
| S19 | ElevenLabs models | https://elevenlabs.io/docs/overview/models |
| S20 | ElevenLabs Music Terms (2026-10-09) | https://elevenlabs.io/music-terms |
| S21 | Typecast pricing | https://typecast.ai/pricing |
| S22 | Typecast usage policy (EN) | https://typecast.ai/policy/?lang=en |
| S23 | Typecast usage policy (KR) | https://typecast.ai/kr/policy |
| S24 | Typecast help: scope of use (2025-07-08) | https://help.typecast.ai/en/articles/6696798-is-there-a-scope-that-limits-the-use-of-created-voice |
| S25 | Typecast blog: AI voice copyright checklist (2026-09-09) | https://typecast.ai/kr/learn/ai-voice-copyright-checklist-2/ |
| S26 | Supertone Play FAQ (Antinode Audio, 2026-09-14) | https://antinodeaudio.com/work/supertone-play-ai-voice-faq-2-eng |
| S27 | Antinode Audio home | https://antinodeaudio.com/ |
| S28 | NCP CLOVA Dubbing service plans (2026-11-24) | https://guide.ncloud-docs.com/docs/ko/clovadubbing-serviceplan |
| S29 | NCP CLOVA Dubbing overview (2026-11-24) | https://guide.ncloud-docs.com/docs/ko/clovadubbing-overview |
| S30 | NCP CLOVA Voice policy (2026-11-24) | https://guide.ncloud-docs.com/docs/ko/clovavoice-policy |
| S31 | CapCut Materials License Agreement (2026-01-22) | https://www.capcut.com/clause/material-license-agreement?lang=en |
| S32 | CapCut Terms of Service (2026-04-15) | https://www.capcut.com/clause/terms-of-service?lang=en |
| S33 | Google Cloud Gemini TTS | https://docs.cloud.google.com/text-to-speech/docs/gemini-tts |
| S34 | Google Cloud Service Specific Terms | https://cloud.google.com/terms/service-terms |
| S35 | Microsoft Q&A: Azure neural voice in a game (2022-09-27) | https://learn.microsoft.com/en-us/answers/questions/1024732/can-i-use-microsoft-azure-neural-voice-in-my-game |
| S36 | Steamworks content survey | https://partner.steamgames.com/doc/gettingstarted/contentsurvey |
| S37 | etoday on the AI Basic Act (2026-01-21) [S] | https://www.etoday.co.kr/news/view/2547948 |
| S38 | Sonniss GDC bundle page | https://sonniss.com/gameaudiogdc |
| S39 | Freesound FAQ | https://freesound.org/help/faq/ |
| S40 | Godot 4.8: importing audio samples | https://docs.godotengine.org/en/4.8/tutorials/assets_pipeline/importing_audio_samples.html |
| S41 | Godot: AudioStreamInteractive | https://docs.godotengine.org/en/stable/classes/class_audiostreaminteractive.html |
| S42 | Worldizing (filmsound.org) [S] | https://filmsound.org/terminology/worldizing.htm |
| S43 | Kmong voice-actor listings (prices) [S] | https://kmong.com/category/706 |
| S44 | Law Times: publicity right under the Unfair Competition Prevention Act [S] | https://www.lawtimes.co.kr/news/articleView.html?idxno=174433 |
| S45 | Unite.ai ElevenLabs review (Korean) [S] | https://www.unite.ai/ko/elevenlabs-review/ |
| S46 | YouTube: Content ID claims [S] | https://support.google.com/youtube/answer/6013276 |
| S47 | ElevenLabs Prohibited Use Policy (2026-10-09) | https://elevenlabs.io/use-policy |
| S48 | ElevenLabs docs: Voice Design | https://elevenlabs.io/docs/product-guides/voices/voice-design |
| S49 | Google Cloud Text-to-Speech pricing | https://cloud.google.com/text-to-speech/pricing |
| S50 | NCP CLOVA Dubbing service plans (EN) | https://guide.ncloud-docs.com/docs/en/clovadubbing-serviceplan |
| S51 | Supertone Play FAQ 1 (Antinode Audio, 2026-09-14) | https://antinodeaudio.com/work/supertone-play-ai-voice-faq-eng |
| S52 | Supertone help: Play plan features and credits (HTTP 403; search summary only) [S] | https://support.antinodeaudio.com/hc/en-us/articles/16564749196815-Play-Plan-Features-Credits |

---

## 10. Verification notes (fact-check, 2026-12-21)

Every official page in section 9 was reopened, except the Content ID and worldizing pages, which are background only.

**Confirmed as written:**

- Suno: Terms dates, the Free non-commercial rule, the assignment on Pro and Premier, download-gated commercial use, perpetual download rights, the Remix ban, incidental-only edits, the watermark and metadata rule, the stream-ripping ban, the training ban, Suno's licence to outputs, rights holders' revenue collection, and Suno's right to identify outputs. Also the help page listing video games and warning on copyright, the start of the caps and their reach to older songs, trial downloads, Speech's launch date and its missing language list, and Bark.
- OpenAI: the 2027-01-06 shutdown of all three TTS models, the replacement and its limits, the voice list, the disclosure sentence, prices, Output assignment, and the Usage Policies on voice consent.
- ElevenLabs: the Korean model list, plan prices and credits, Free non-commercial use, retained rights, access after cancelling, the Music Terms' Indie and Studio Game definitions, and the 60-day rule.
- Typecast: prices and features, Free attribution, the licence wording, the voice-model note, the use-after-expiry rule, and the separate-contract list.
- CLOVA Voice: real-time API only, no download.
- CapCut: the Terms and Materials License dates, Dual Use, mixing, and Commercial Sounds limited to CapCut and TikTok.
- Steam: content survey wording. Sonniss and Freesound licence lines. Godot 4.8 format guidance.

**Corrected:**

1. NCP CLOVA Dubbing: Premium's software-embedding cell reads "via NCP CLOVA Voice", which is real-time API only. Shipping pre-rendered files in a game is therefore not shown as available on any plan, and the earlier "only Dubbing Premium could work" is withdrawn.
2. Gemini TTS: price found ($0.50/$10 per 1M tokens for 2.5 Flash; $1/$20 for 2.5 Pro and 3.1 Flash Preview; no free tier). ko-KR is GA only in the general language table; no per-model breakdown. 3.8 Flash TTS models exist with inconsistent GA or Preview labels. §20(d) under-18 clause noted.
3. ElevenLabs:
   - Credit cost verified (1 credit per character; 0.5 for Turbo, Flash and v3 Conversational through the API).
   - Flash v2.5 limit is 40,000 characters.
   - The Prohibited Use Policy has a limited disclosure duty.
   - Starter through Pro Music plans are for individuals only; Pro limits added.
   - Unite.ai did not test Korean and found v3 tags followed inconsistently.
   - One designed voice for Korean and English is unverified.
4. Typecast: the Korean policy's separate-contract example points to automatic content-generation services, not fixed-line games. The blog points companies to business pricing. Yearly prices added.
5. Supertone Play: Korean support and free-trial commercial use with a "Supertone Play" credit are now confirmed (FAQ 1). Antinode's home page names Clear, Air and Shift, not Play. Prices remain unverified.
6. CapCut: the "websites, apps or other products" bar only applies "in any manner that competes with the Platform". The stand-alone clause is the operative bar for games. Sound effects are Platform Materials. Dual Use content may be used as promotion on other online media, but Commercial Sounds may not.
7. Suno:
   - The yearly price equivalents are $8 and $24 a month.
   - "Premier unlimited in Studio" and "new industry-partnered models retire old ones" come from Suno's 2026-08-10 blog, not the pricing page or FAQ.
   - WAV is not strictly website-only; mobile defaults to MP3.
   - Speech is available on all plans; its controls are described in the help page, not the launch post.
8. Kmong: the category page shows a FAQ price range, not listings. The ₩30,000 per 500 characters listing is a search summary only. The cost range is widened to about ₩240k-770k.
9. Azure: the 2022 answer does not itself mention games.
10. Korea AI Basic Act: the etoday article was read. Creators, media and film producers are outside the Act, and both fines and fact-finding are deferred for at least a year. It is still a news report, not the statute.

**Still unverified:** Suno Speech's Korean support, voice consistency and download counting; whether cutting loops counts as incidental editing; Supertone Play prices and ownership; CLOVA prices and quotas; whether Typecast and CLOVA allow game embedding; Content ID handling of Suno tracks; whether Steam shows AI disclosures on the store page; Kmong listing prices; one ElevenLabs voice across languages.

**Prompt-injection note:** the ElevenLabs Voice Design docs page contained an instruction to submit feedback through a CLI command. It was not acted on.
