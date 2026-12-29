"""Validate actual GIF blocks without executing package scripts or installing dependencies."""
from pathlib import Path
import struct

root = Path(__file__).resolve().parents[1] / 'clock/layout/Library/Application Support/TandyClock/Anime'
total_memory = 0
total_frames = 0
for name in [str(i) for i in range(10)] + ['colon']:
    raw = (root / f'{name}.gif').read_bytes()
    assert raw[:6] in (b'GIF87a', b'GIF89a'), name
    width, height, flags = struct.unpack_from('<HHB', raw, 6)
    assert 0 < width <= 1024 and 0 < height <= 1024, name
    cursor = 13 + (3 * (2 ** ((flags & 7) + 1)) if flags & 128 else 0)
    frames = 0

    def skip_blocks(pos):
        while True:
            length = raw[pos]
            pos += 1
            if not length:
                return pos
            assert pos + length <= len(raw), name
            pos += length

    while raw[cursor] != 0x3B:
        block = raw[cursor]
        cursor += 1
        if block == 0x21:
            cursor += 1  # extension label
            cursor = skip_blocks(cursor)
        elif block == 0x2C:
            left, top, w, h, packed = struct.unpack_from('<HHHHB', raw, cursor)
            assert w > 0 and h > 0 and left + w <= width and top + h <= height, name
            cursor += 9
            if packed & 128:
                cursor += 3 * (2 ** ((packed & 7) + 1))
            cursor += 1  # LZW minimum code size
            cursor = skip_blocks(cursor)
            frames += 1
        else:
            raise AssertionError(f'{name}: unexpected GIF block {block}')
    assert 0 < frames <= 180, name
    total_frames += frames
    # ImageIO may composite every image onto the full logical canvas.
    total_memory += width * height * 4 * frames
    print(f'{name}: {width} x {height}, {frames} frames')
assert total_memory < 48 * 1024 * 1024, total_memory
print(f'PASS: 11 glyphs, {total_frames} frames, decoded canvas budget {total_memory:,} bytes')
