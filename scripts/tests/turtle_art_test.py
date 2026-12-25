"""Check that Coco and the field-guide turtle share the revised shell treatment."""

from pathlib import Path
import subprocess


ROOT = Path(__file__).resolve().parents[2]


def magick(path: str, *arguments: str) -> str:
    return subprocess.check_output(
        ["magick", str(ROOT / path), *arguments], text=True
    ).strip()


def check_asset(path: str, size: str, shell_crop: str) -> None:
    actual = magick(path, "-format", "%wx%h", "info:")
    assert actual == size, f"{path}: expected {size}, got {actual}"
    channels = magick(path, "-format", "%[channels]", "info:")
    assert "a" in channels.lower(), f"{path}: missing transparency"
    shell_luma = float(
        magick(
            path,
            "-crop", shell_crop,
            "+repage",
            "-colorspace", "Gray",
            "-alpha", "off",
            "-format", "%[fx:mean]",
            "info:",
        )
    )
    assert shell_luma < 0.28, f"{path}: shell is too light ({shell_luma:.3f})"


check_asset("assets/characters/coco/idle.png", "128x128", "18x12+27+18")
check_asset("assets/characters/coco/portrait.png", "64x64", "18x12+27+18")
check_asset("assets/eco/turtle_box.png", "256x185", "40x30+105+45")
print("Turtle art: dimensions, transparency, and dark shell pass")
