"""Filter graph construction, loudness parsing and (when ffmpeg is installed) a real run."""

from __future__ import annotations

import math
import shutil
import struct
import wave
from pathlib import Path

import pytest

from dot_audiogen import ffmpeg as ff


def test_ceiling_pa_graph_has_every_stage_in_order() -> None:
    chain = ff.preset("ceiling_pa")
    graph = chain.graph
    wanted = ["highpass=f=300", "lowpass=f=3800", "acompressor=", "asoftclip=type=tanh", "equalizer=f=1250", "aecho=1:0.6:1.3|2.9", "vibrato=f=0.55", "vibrato=f=7.5", "aecho=1:1:83|147"]
    positions = [graph.index(token) for token in wanted]
    assert positions == sorted(positions), "band-limit, compress, saturate, horn, wow and flutter, room: in that order"
    assert graph.count("highpass=f=300:poles=2") == 2 and graph.count("lowpass=f=3800:poles=2") == 2  # 24 dB/oct
    assert all(purpose and flt for purpose, flt in chain.stages)


def test_intercom_has_no_room_and_a_wider_band() -> None:
    graph = ff.preset("intercom_close").graph
    assert "highpass=f=220" in graph and "lowpass=f=5200" in graph
    assert "83|147" not in graph and "vibrato=f=0.55" not in graph


def test_preset_digest_tracks_graph_and_version() -> None:
    chain = ff.preset("ceiling_pa")
    bumped = ff.Preset(id=chain.id, version=chain.version + 1, summary=chain.summary, stages=chain.stages)
    edited = ff.Preset(id=chain.id, version=chain.version, summary=chain.summary, stages=chain.stages[:-1])
    assert len({chain.digest, bumped.digest, edited.digest}) == 3
    with pytest.raises(ff.FfmpegError, match="unknown preset"):
        ff.preset("cathedral")


def test_assemble_graph_splices_with_pauses_head_and_tail() -> None:
    graph = ff.assemble_graph([400, 0, 0], head_ms=60, tail_ms=220)
    chains = graph.split(";")
    assert len(chains) == 4
    assert chains[0].startswith("[0:a]aformat=sample_fmts=flt:channel_layouts=mono,aresample=48000:resampler=soxr")
    assert chains[0].endswith("apad=pad_dur=0.400[s0]")
    assert "apad" not in chains[1] and chains[1].endswith("[s1]")
    assert chains[2].endswith("apad=pad_dur=0.220[s2]")  # the tail replaces the last pause
    assert chains[3] == "[s0][s1][s2]concat=n=3:v=0:a=1,adelay=60:all=1[out]"
    assert graph.count("silenceremove=start_periods=1:start_threshold=-50dB") == 6  # head and tail of each part
    single = ff.assemble_graph([0], head_ms=0, tail_ms=0)
    assert single.endswith(";[s0]anull[out]") and "concat" not in single and "adelay" not in single
    with pytest.raises(ff.FfmpegError):
        ff.assemble_graph([])
    with pytest.raises(ff.FfmpegError):
        ff.assemble_graph([-5])


def test_commands_are_bit_exact_and_use_the_documented_formats(tmp_path: Path) -> None:
    src, out = tmp_path / "in.wav", tmp_path / "out"
    assemble = ff.assemble_command([ff.Part(src, 300), ff.Part(src)], out.with_suffix(".wav"))
    master = ff.master_command(src, out.with_suffix(".wav"), -3.456)
    chain = ff.chain_command(src, out.with_suffix(".wav"), ff.preset("ceiling_pa"))
    encode = ff.encode_command(src, out.with_suffix(".ogg"), 11.2, limit=True)
    for command in (assemble, master, chain, encode):
        assert command[0] == "ffmpeg" and "-nostdin" in command
        assert "+bitexact" in command and command[command.index("-map_metadata") + 1] == "-1"
        assert command[command.index("-ar") + 1] == "48000" and command[command.index("-ac") + 1] == "1"
    assert assemble.count("-i") == 2 and assemble[assemble.index("-map") + 1] == "[out]"
    assert master[master.index("-c:a") + 1] == "pcm_s24le" and master[master.index("-af") + 1] == "volume=-3.46dB"
    assert chain[chain.index("-af") + 1] == ff.preset("ceiling_pa").graph
    assert encode[encode.index("-c:a") + 1 :] == ["libvorbis", "-q:a", "5", str(out.with_suffix(".ogg"))]
    assert encode[encode.index("-af") + 1] == "volume=11.20dB,alimiter=limit=0.7499:attack=2:release=60:level=false"
    assert ff.encode_filters(2.0, limit=False) == "volume=2.00dB"
    assert ff.measure_command(src)[-3:] == ["-f", "null", "-"]


def test_parse_loudness_and_gain() -> None:
    stderr = '[Parsed_loudnorm_0 @ 000001]\n{\n\t"input_i" : "-29.81",\n\t"input_tp" : "-8.69",\n\t"input_lra" : "1.10",\n\t"input_thresh" : "-40.2",\n\t"output_i" : "-18.0"\n}\n'
    loudness = ff.parse_loudness(stderr)
    assert (loudness.integrated_lufs, loudness.true_peak_dbtp, loudness.range_lu) == (-29.81, -8.69, 1.1)
    assert ff.gain_to(loudness, ff.SHIP_LUFS) == (11.81, True)  # -8.69 + 11.81 is above the -1.5 dBTP ceiling
    assert ff.gain_to(loudness, ff.MASTER_LUFS) == (6.81, False)
    with pytest.raises(ff.FfmpegError, match="no loudness report"):
        ff.parse_loudness("Conversion failed!")
    with pytest.raises(ff.FfmpegError, match="silent or too short"):
        ff.parse_loudness('{"input_i" : "-inf", "input_tp" : "-inf", "input_lra" : "0.00"}')


def test_display_shortens_paths_and_quotes_graphs() -> None:
    line = ff.display(["ffmpeg", "-i", "C:/tmp/work/seg.wav", "-af", "a=1,b=2|3", "C:/repo/x.ogg"], {"C:/tmp/work/seg.wav": "<work>/seg.wav", "C:/repo/x.ogg": "game/x.ogg"})
    assert line == 'ffmpeg -i <work>/seg.wav -af "a=1,b=2|3" game/x.ogg'


def test_checked_raises_with_the_end_of_stderr() -> None:
    with pytest.raises(ff.FfmpegError, match="Invalid argument"):
        ff.checked(lambda _args: ff.RunResult(1, "line\nInvalid argument"), ["ffmpeg", "x"])


@pytest.mark.ffmpeg
@pytest.mark.skipif(shutil.which("ffmpeg") is None, reason="ffmpeg is not on PATH")
@pytest.mark.parametrize("preset_id", sorted(ff.PRESETS))
def test_real_ffmpeg_runs_every_stage(tmp_path: Path, preset_id: str) -> None:
    """The graphs parse and the result lands on the loudness target, twice with the same bytes."""
    raw = tmp_path / "raw.wav"
    rate = 22050
    with wave.open(str(raw), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(rate)
        tone = [0] * (rate // 4)
        tone += [int(8000 * math.sin(2 * math.pi * 440 * n / rate) * (0.6 + 0.4 * math.sin(2 * math.pi * 3 * n / rate))) for n in range(rate * 2)]
        tone += [0] * (rate // 4)
        wf.writeframes(struct.pack(f"<{len(tone)}h", *tone))
    outputs = []
    for attempt in ("a", "b"):
        assembled, master, chained, shipped = (tmp_path / f"{name}_{attempt}{ext}" for name, ext in (("asm", ".wav"), ("master", ".wav"), ("chain", ".wav"), ("ship", ".ogg")))
        ff.checked(ff.run_ffmpeg, ff.assemble_command([ff.Part(raw, 300), ff.Part(raw)], assembled))
        gain, _ = ff.gain_to(ff.measure(ff.run_ffmpeg, assembled), ff.MASTER_LUFS)
        ff.checked(ff.run_ffmpeg, ff.master_command(assembled, master, gain))
        assert abs(ff.measure(ff.run_ffmpeg, master).integrated_lufs - ff.MASTER_LUFS) < 0.5
        # 2 s + 0.3 s pause + 2 s, minus trimmed silence, plus head and tail
        assert 4.3 < ff.wav_duration(master) < 4.9
        ff.checked(ff.run_ffmpeg, ff.chain_command(master, chained, ff.preset(preset_id)))
        gain, limit = ff.gain_to(ff.measure(ff.run_ffmpeg, chained), ff.SHIP_LUFS)
        ff.checked(ff.run_ffmpeg, ff.encode_command(chained, shipped, gain, limit=limit))
        loudness = ff.measure(ff.run_ffmpeg, shipped)
        assert abs(loudness.integrated_lufs - ff.SHIP_LUFS) < ff.LOUDNESS_TOLERANCE_LU
        assert loudness.true_peak_dbtp < 0
        outputs.append((master.read_bytes(), shipped.read_bytes()))
    assert outputs[0] == outputs[1]


def test_listening_copies_join_with_silence(tmp_path: Path) -> None:
    sources = [tmp_path / "a.wav", tmp_path / "b.ogg", tmp_path / "c.wav"]
    command = ff.concat_command(sources, tmp_path / "compare.mp3", gap_ms=700)
    graph = command[command.index("-filter_complex") + 1]
    assert command.count("-i") == 3 and graph.count("apad=pad_dur=0.700") == 2, "a gap between parts, none after the last"
    assert graph.endswith("[c0][c1][c2]concat=n=3:v=0:a=1[out]")
    assert command[command.index("-c:a") + 1] == "libmp3lame"
    assert ff.mp3_command(sources[0], tmp_path / "a.mp3")[-5:] == ["-c:a", "libmp3lame", "-q:a", "2", str(tmp_path / "a.mp3")]
    with pytest.raises(ff.FfmpegError, match="nothing to join"):
        ff.concat_command([], tmp_path / "x.mp3", gap_ms=700)
