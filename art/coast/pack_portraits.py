"""Pack the 302 transparent renders produced by verification/portrait_bake.gd.

node art/coast/offscreen.cjs web EMPTY_DIR portrait_bake 24 --all
python3 art/coast/pack_portraits.py EMPTY_DIR
"""
import argparse
import struct
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

def pack(folder):
    # Normal and shiny pairs in National Dex order. Keep every offset absolute
    # so an individual portrait can be read without decoding the rest.
    files = [folder / f"{dex:03}{suffix}.webp" for dex in range(1,152) for suffix in ("", "s")]
    offsets = [4 + 4 * (len(files) + 1)]
    frames = []
    for name in files:
        data = name.read_bytes()
        if (data[:4] != b"RIFF" or data[8:12] != b"WEBP" or
                struct.unpack_from("<I",data,4)[0] + 8 != len(data)):
            raise ValueError(f"Invalid render {name}")
        frames.append(data)
        offsets.append(offsets[-1]+len(data))
    return b"PRT1"+struct.pack(f"<{len(offsets)}I",*offsets)+b"".join(frames)

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder",type=Path)
    args = parser.parse_args()
    data = pack(args.folder)
    (ROOT/"project/data/partner_portraits.bin").write_bytes(data)
    print("Packed 151 pairs",len(data),"bytes")
