"""Cedar's manual pallet jack, in metres from the floor under the pump."""

from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))

from common import (DARK, RUBBER, STEEL, YELLOW, Vector, bevel, box, cylinder,
                    export, join, prism, rounded_rect, sweep)


def main():
    parts = []
    for side in (-1, 1):
        x = side * 0.20
        profile = [(-0.81, 0.035), (-0.71, 0.125), (0.14, 0.14),
                   (0.17, 0.074), (-0.70, 0.04)]
        parts.append(bevel(prism("TaperedFork", profile, x - 0.065, x + 0.065, YELLOW), 0.008))
        parts.append(cylinder("LoadRoller", (x, 0.044, -0.64), 0.042, 0.108, "x", 16, DARK))
        parts.append(cylinder("SteerWheel", (side * 0.115, 0.085, 0.245), 0.082, 0.064, "x", 20, RUBBER))
        parts.append(cylinder("Hub", (side * 0.15, 0.085, 0.245), 0.044, 0.014, "x", 16, STEEL))
    parts += [
        bevel(box("Yoke", (0, 0.16, 0.12), (0.53, 0.19, 0.14), YELLOW), 0.022),
        cylinder("PumpBody", (0, 0.198, 0.24), 0.089, 0.225, "y", 20, YELLOW),
        cylinder("PumpRod", (0, 0.32, 0.24), 0.032, 0.085, "y", 16, STEEL),
        sweep("Tiller", [Vector((0, 0.34, 0.24)), Vector((0, 0.77, 0.30))],
              rounded_rect(0.055, 0.037, 0.012), DARK),
    ]
    loop = [(-0.06, 0.76), (-0.135, 0.8), (-0.15, 0.91), (-0.12, 0.96),
            (0.12, 0.96), (0.15, 0.91), (0.135, 0.8), (0.06, 0.76)]
    parts.append(sweep("Handle", [Vector((x, y, 0.30)) for x, y in loop],
                       rounded_rect(0.033, 0.032, 0.012), RUBBER,
                       side=Vector((0, 0, 1)), caps=False, closed=True))
    parts.append(bevel(box("Release", (0.078, 0.92, 0.28), (0.026, 0.046, 0.022), STEEL), 0.004))
    join("PalletJack", parts)
    export(str(Path(__file__).resolve().parents[1] / "models" / "pallet_jack.glb"))


main()
