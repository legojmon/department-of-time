# Interface fonts

Every downloaded face is licensed under the SIL Open Font License 1.1 (OFL). Each folder holds the font
files and the licence text that came with them. The files were downloaded on 2026-12-21 from
the official distribution of each family; nothing was modified.

| Folder | Family, version | Files | Official source | Licence file |
| --- | --- | --- | --- | --- |
| `pretendard/` | Pretendard 1.3.9 | Medium, SemiBold, Bold (`.otf`) | github.com/orioncactus/pretendard, tag `v1.3.9`, `packages/pretendard/dist/public/static/` | `LICENSE.txt` (from the same tag) |
| `maruburi/` | MaruBuri (마루 부리) 2.000 | Regular, Bold (`.otf`) | hangeul.naver.com/fonts/search?f=maru, download `hangeul.pstatic.net/0/hangeul/2022/zip_v2/maruburi.zip` | `OFL.txt`, see below |
| `ibm_plex_mono/` | IBM Plex Mono 2.005 (package `@ibm/plex-mono@2.5.0`) | Medium (`.ttf`) | github.com/IBM/plex, tag `@ibm/plex-mono@2.5.0`, `packages/plex-mono/fonts/complete/ttf/` | `LICENSE.txt` |
| `ibm_plex_sans_kr/` | IBM Plex Sans KR 1.003 | Medium (`.otf`) | github.com/IBM/plex, same tag, `packages/plex-sans-kr/fonts/complete/otf/` | `LICENSE.txt` |
| `barlow_condensed/` | Barlow Condensed 1.408 | SemiBold (`.ttf`) | github.com/google/fonts, `ofl/barlowcondensed/` (upstream github.com/jpt/barlow) | `OFL.txt` |
| `nanum_pen_script/` | Nanum Pen Script 1.10 | Regular (`.ttf`) | github.com/google/fonts, `ofl/nanumpenscript/` | `OFL.txt` |

`dot_beam/` is different: DOT Beam is this project's own face. `tools/fonts/build_beam_font.py`
draws every glyph from centre lines, so it is built, not downloaded, and holds nothing of another
font. It covers the 2,350 syllables of KS X 1001 and whatever else the game's tables use; run it
again after adding text.

MaruBuri's zip carries no licence file. Naver's font page states that MaruBuri is an open-licence
font under the same terms as the Nanum fonts, and Naver's Nanum licence page
(help.naver.com, service 1074, category 3497) lists "MaruBuri" among the Reserved Font Names of
the SIL Open Font License 1.1. `maruburi/OFL.txt` is that copyright line followed by the
unmodified OFL 1.1 text.

IBM Plex Sans KR is not one of the five families in docs/design/20-ui-typography.md. It is the
Hangul fallback of the gauge face, so unit words next to numbers ("2일", "3시간") match IBM Plex
Mono instead of switching to Pretendard.

SHA-256:

```
d39e50e4bb52b4993b6a4eeb821a171254745bd824446af01e1f616b89fface0  pretendard/Pretendard-Medium.otf
c89bc43027dc7cde5726e96223376f8eec09302b2fc1f8147fd5b57cfc376118  pretendard/Pretendard-SemiBold.otf
2e91915fab54df71cc9598ebf608b2bdb54c6fe3c066ac61dff0bc44fca71cc7  pretendard/Pretendard-Bold.otf
5a849f92307bc6e705319577f6a6c92ffae04f54277d1eb01a7d52ca7e5e3e6c  maruburi/MaruBuri-Regular.otf
4bd645ece6d1c753591a647d55df92ddd406a71ade66c81cdb86458d525743db  maruburi/MaruBuri-Bold.otf
98fbd727aae340b236955879dabed4d991aac9e8e90b3b2a67ce4a59221cc97c  ibm_plex_mono/IBMPlexMono-Medium.ttf
d42f23d1ab94c7851156d48bf08fb8878f8bfec11041577a961fc4a13fe51efe  ibm_plex_sans_kr/IBMPlexSansKR-Medium.otf
7b619d14bc2327509a9ef32b0890f709626f7ecc9ff61191c2a4314c5499d2d9  barlow_condensed/BarlowCondensed-SemiBold.ttf
6f0d1ab29c7894010dc88831fb7a0a51edb79136e450344183de5b1a8b52bd43  nanum_pen_script/NanumPenScript-Regular.ttf
```

The theme never references these files directly. It uses the `FontVariation` resources in this
folder (`body.tres`, `official.tres`, `gauge.tres`, ...), which also set the fallback chains so
that every face renders Hangul. Exports must ship the licence files with the fonts: the export
preset's include filter needs `ui/fonts/*/*.txt`, or the texts go into a third-party notices file.
