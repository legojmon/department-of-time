# Voice engine licences

What was read before any audio was made, where the decisive text is, and the verdict.
Every URL below was fetched on **2026-12-21** and fetched again on **2026-12-22**; both fetches
returned the same bytes. Nothing here is a guess: where a licence could not be read, the engine
is excluded and the reason says so.

Rules for this project (see `docs/tech/adr/00XX-audio-provenance.md`):

- commercial use must be allowed by the licence of the code **and** of the exact checkpoint;
- unclear is the same as no;
- **no voice is cloned from a recording of a real person.** Only voices that ship with a model,
  or voices designed from a text description, may be used.

`tools/audiogen/engines.yaml` is the machine-readable form of the "cleared" rows. The audit fails
when an evidence file named there is missing.

## Cleared and in use

| Engine | Code | Weights | Decisive text | Evidence in this folder |
|---|---|---|---|---|
| **Supertonic 3** (Supertone Inc.), package `supertonic` 1.3.1, checkpoint `Supertone/supertonic-3` revision `724fb5abbf5502583fb520898d45929e62f02c0b` | MIT, © 2025 Supertone Inc. `https://raw.githubusercontent.com/supertone-inc/supertonic-py/main/LICENSE` (same text in `supertone-inc/supertonic`) | BigScience Open RAIL-M (2022-08-18) `https://huggingface.co/Supertone/supertonic-3/raw/main/LICENSE`; model card front matter `license: openrail` at `https://huggingface.co/Supertone/supertonic-3/raw/main/README.md` | Licence section 2: perpetual, worldwide, royalty-free copyright licence to use and distribute the model and derivatives. Section 6: the licensor claims no rights in the output. Attachment A lists the use restrictions. The card lists Korean and says the voices are fixed preset styles. | `supertonic-3-LICENSE.txt` (sha256 `0d944a91…5e9f`), `supertonic-py-LICENSE.txt` (sha256 `f41cb0ff…4c03`). Model card sha256 on both dates: `d414e4b0…dc7d5`. |

Obligations that come with Open RAIL-M, and how the project meets them:

1. Attachment A (e): do not present machine-generated content as human-made. The Steam AI
   disclosure and the in-game credits say the announcer is a synthetic voice
   (`docs/legal/ai-disclosure-audio.md`).
2. Attachment A (c), (f), (g): no false information meant to harm, no defamation, no
   impersonation of a person. The announcer is a fictional recording with a stock voice.
3. Section 4: anyone who redistributes the model must pass on the licence and its restrictions.
   The game ships audio files only, never the weights.

4. Section 7: the licensor may restrict use of the model that violates the licence, and asks
   users to stay on the latest version. This concerns the model, not audio already made
   (section 6).

Notes: the upstream GitHub repository says development has ended and the repository is archived;
the published weights keep their licence. The identical licence text is also at
`https://huggingface.co/supertone-oss-archive/supertonic-3/raw/main/LICENSE`. The checkpoint is
pinned by revision and by the sha256 of each file, so a private backup of the checkpoint folder
is all that is needed to render the same audio later.

## Licence is clean, not used

| Engine | Licence | Decisive text | Why it is not used |
|---|---|---|---|
| Qwen3-TTS-12Hz-0.6B-CustomVoice (Alibaba) | Apache-2.0, code and weights | `https://raw.githubusercontent.com/QwenLM/Qwen3-TTS/main/LICENSE`; card `https://huggingface.co/Qwen/Qwen3-TTS-12Hz-0.6B-CustomVoice/raw/main/README.md` (built-in timbres, one Korean: Sohee) | Measured on this machine (3 threads, torch 2.16.0 CPU): 41 to 103 times slower than real time. One Korean voice, female and young. Revisit with a GPU. |
| VoxCPM2 (OpenBMB) | Apache-2.0 | `https://huggingface.co/openbmb/VoxCPM2/raw/main/README.md` | Designs a voice from text and lists Korean, but is a 2 B parameter model. Not run on this CPU. The first thing to try on a GPU. |
| CosyVoice 2 / Fun-CosyVoice 3 (0.5B-2512) / CosyVoice-300M-SFT (Alibaba) | Apache-2.0 | `https://raw.githubusercontent.com/FunAudioLLM/CosyVoice/main/LICENSE`; cards `https://huggingface.co/FunAudioLLM/CosyVoice2-0.5B/raw/main/README.md`, `https://huggingface.co/FunAudioLLM/Fun-CosyVoice3-0.5B-2512/raw/main/README.md`, `https://huggingface.co/FunAudioLLM/CosyVoice-300M-SFT/raw/main/README.md` | Versions 2 and 3 speak from a prompt recording, which is cloning. The SFT model has built-in speakers, but a built-in Korean speaker could not be confirmed from the card. Not installed. |
| Chatterbox Multilingual (Resemble AI) | MIT | `https://raw.githubusercontent.com/resemble-ai/chatterbox/master/LICENSE`; card `https://huggingface.co/ResembleAI/chatterbox/raw/main/README.md` | Korean needs a reference clip of a speaker, which is cloning. Output carries an inaudible watermark. |
| GPT-SoVITS | MIT | `https://raw.githubusercontent.com/RVC-Boss/GPT-SoVITS/main/LICENSE`; card `https://huggingface.co/lj1995/GPT-SoVITS/raw/main/README.md` | Works only from reference audio of a speaker: cloning. |
| Zonos v0.1 (Zyphra) | Apache-2.0 | `https://huggingface.co/Zyphra/Zonos-v0.1-transformer/raw/main/README.md` | Needs a speaker reference: cloning. |
| Kokoro-82M | Apache-2.0 | `https://huggingface.co/hexgrad/Kokoro-82M/raw/main/README.md`, voices `https://huggingface.co/hexgrad/Kokoro-82M/raw/main/VOICES.md` | The voice list has no Korean voice. |

## Excluded: non-commercial, unclear or unreadable

| Engine | What the source says | Decisive text |
|---|---|---|
| MeloTTS-Korean (MyShell) | Code and card say MIT, but Korean text goes through `kykim/bert-kor-base`, whose card states no licence. Unclear, so excluded. It was also the worst speaker in the bake-off (four wrong words in eight lines). | `https://raw.githubusercontent.com/myshell-ai/MeloTTS/main/LICENSE`, `https://huggingface.co/myshell-ai/MeloTTS-Korean/raw/main/README.md`, `https://huggingface.co/kykim/bert-kor-base/raw/main/README.md` |
| Piper `ko_KR-kss-*` | Trained on the KSS dataset, CC BY-NC-SA 4.0. The current Piper code is GPL-3.0. | `https://huggingface.co/rhasspy/piper-voices/raw/main/ko/ko_KR/kss/medium/MODEL_CARD` |
| XTTS-v2 (Coqui) | Coqui Public Model License: non-commercial. | `https://huggingface.co/coqui/XTTS-v2/raw/main/README.md` |
| F5-TTS | CC-BY-NC-4.0 weights. | `https://huggingface.co/SWivid/F5-TTS/raw/main/README.md` |
| MMS-TTS Korean (Meta) | CC-BY-NC 4.0. | `https://huggingface.co/facebook/mms-tts-kor/raw/main/README.md` |
| OmniVoice (k2-fsa) | Weights are non-commercial. | `https://huggingface.co/k2-fsa/OmniVoice/raw/main/README.md` |
| Fish Audio s1-mini | The card is gated (HTTP 401 without an account); the licence could not be read. | `https://huggingface.co/fishaudio/s1-mini/raw/main/README.md` |
| Orpheus Korean fine-tune (`canopylabs/3b-ko-ft-research_release`) | Gated; the licence could not be read. | model page, access restricted |
| Kani-TTS | Card front matter says `license: other` (`lfm1.0`) while the body shows an Apache badge. Contradictory, so unclear. | model card front matter (saved copy only; URL not recorded) |
| edge-tts and other wrappers around online services | Not a licence at all: they call a service outside its terms. | n/a |
| ElevenLabs and other paid services | Out of scope: the pipeline must be free and local. | n/a |

## QA tool (its output never ships)

| Tool | Licence | Decisive text |
|---|---|---|
| faster-whisper 1.2.1 with `faster-whisper-large-v3-turbo` | MIT, code and model | `https://raw.githubusercontent.com/SYSTRAN/faster-whisper/master/LICENSE`; card front matter `license: mit` at `https://huggingface.co/dropbox-dash/faster-whisper-large-v3-turbo/raw/main/README.md` (the old `mobiuslabsgmbh/` address redirects there), fetched 2026-12-22 |
| ffmpeg 9.1 | GPL build used as a command-line tool; nothing of it is linked into the game. | `ffmpeg -L` |
