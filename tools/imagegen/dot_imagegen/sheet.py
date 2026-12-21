"""Contact sheets: one picture to review a batch, the queue, or a folder.

Tiles sit on mid-gray so alpha edges show. ``luma=True`` renders every tile in Rec. 709 luma,
which is the review item ``luminance_reads_in_grayscale``. Sheets go to ``art/_sheets/``
(git-ignored; they are regenerated at will).
"""

from __future__ import annotations

from collections.abc import Sequence
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

from . import SIDECAR_SUFFIX
from .paths import RepoPaths
from .provenance import image_of, read_sidecar

STATUS_COLOURS = {"approved": (82, 242, 220), "rejected": (178, 58, 46), "pending": (245, 244, 233)}
LABEL_COLOUR = (162, 179, 185)
BACKGROUND = (8, 23, 29)
TILE = (96, 96, 96, 255)


def collect(paths: RepoPaths, *, request_id: str | None = None, queue: bool = False,
            folder: Path | None = None) -> list[Path]:
    """Sidecars to show: a request's assets anywhere in art/, the review queue, or one folder."""
    if (request_id is not None) + bool(queue) + (folder is not None) != 1:
        raise ValueError("choose exactly one of request_id, queue, folder")
    if queue:
        return sorted(paths.review_dir.glob(f"*{SIDECAR_SUFFIX}")) if paths.review_dir.exists() else []
    if folder is not None:
        return sorted(folder.glob(f"*{SIDECAR_SUFFIX}"))
    return sorted(p for p in paths.art.rglob(f"*__{request_id}-*{SIDECAR_SUFFIX}")
                  if not paths.is_under(p, paths.sheets_dir))


def contact_sheet(sidecars: Sequence[Path], out: Path, *, cols: int = 4, cell: int = 420,
                  luma: bool = False) -> Path:
    if not sidecars:
        raise ValueError("no assets to put on a sheet")
    font = ImageFont.load_default(size=15)
    pad, label = 12, 62
    cols = max(1, min(cols, len(sidecars)))
    rows = -(-len(sidecars) // cols)
    sheet = Image.new("RGB", (cols * (cell + pad) + pad, rows * (cell + label + pad) + pad), BACKGROUND)
    draw = ImageDraw.Draw(sheet)
    for i, sp in enumerate(sidecars):
        side = read_sidecar(sp)
        x = pad + (i % cols) * (cell + pad)
        y = pad + (i // cols) * (cell + label + pad)
        tile = Image.new("RGBA", (cell, cell), TILE)
        img_path = image_of(sp, side)
        if img_path.is_file():
            with Image.open(img_path) as src:
                thumb = src.convert("RGBA")
            thumb.thumbnail((cell, cell), Image.Resampling.LANCZOS)
            if luma:
                alpha = thumb.getchannel("A")
                gray = thumb.convert("RGB").convert("L", (0.2126, 0.7152, 0.0722, 0))
                thumb = Image.merge("RGBA", (gray, gray, gray, alpha))
            tile.alpha_composite(thumb, ((cell - thumb.width) // 2, (cell - thumb.height) // 2))
        else:
            ImageDraw.Draw(tile).text((10, 10), "image missing", font=font, fill=(178, 58, 46))
        sheet.paste(tile.convert("RGB"), (x, y))
        gen, rev = side.get("generator", {}), side.get("review", {})
        colour = STATUS_COLOURS.get(rev.get("status"), LABEL_COLOUR)
        draw.text((x, y + cell + 4), str(side.get("asset_id")), font=font, fill=colour)
        model = gen.get("model_requested") or side.get("source", {}).get("tool") or "-"
        draw.text((x, y + cell + 23), f"{model} {gen.get('params', {}).get('quality', '')} "
                                      f"{side.get('width')}x{side.get('height')}", font=font, fill=LABEL_COLOUR)
        draw.text((x, y + cell + 42), f"{rev.get('status')} | {side.get('ship', {}).get('intent')} | "
                                      f"{side.get('source', {}).get('kind')}", font=font, fill=LABEL_COLOUR)
    out.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(out, quality=90)
    return out
