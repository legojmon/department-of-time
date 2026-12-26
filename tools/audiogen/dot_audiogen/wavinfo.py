"""Read the format of a RIFF/WAVE file without decoding it (PCM, float and extensible headers)."""

from __future__ import annotations

import struct
from dataclasses import dataclass
from pathlib import Path


class WavError(ValueError):
    """The file is not a WAV the pipeline can size."""


@dataclass(frozen=True)
class WavInfo:
    sample_rate: int
    channels: int
    bits: int
    frames: int

    @property
    def seconds(self) -> float:
        return self.frames / self.sample_rate if self.sample_rate else 0.0


def wav_info(path: Path) -> WavInfo:
    with path.open("rb") as fh:
        head = fh.read(12)
        if len(head) < 12 or head[:4] != b"RIFF" or head[8:12] != b"WAVE":
            raise WavError(f"{path} is not a RIFF/WAVE file")
        rate = channels = bits = 0
        while True:
            chunk = fh.read(8)
            if len(chunk) < 8:
                raise WavError(f"{path}: no data chunk")
            tag, size = chunk[:4], struct.unpack("<I", chunk[4:])[0]
            if tag == b"fmt ":
                body = fh.read(size + (size & 1))
                if len(body) < 16:
                    raise WavError(f"{path}: short fmt chunk")
                _, channels, rate, _, _, bits = struct.unpack("<HHIIHH", body[:16])
            elif tag == b"data":
                if not rate or not channels or not bits:
                    raise WavError(f"{path}: data before fmt")
                position = fh.tell()
                fh.seek(0, 2)
                available = fh.tell() - position
                # ffmpeg writes 0xFFFFFFFF when it cannot seek back; trust the file size then.
                size = min(size, available) if size != 0xFFFFFFFF else available
                return WavInfo(sample_rate=rate, channels=channels, bits=bits, frames=size // (channels * bits // 8))
            else:
                fh.seek(size + (size & 1), 1)
