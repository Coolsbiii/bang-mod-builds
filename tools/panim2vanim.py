#!/usr/bin/env python3
"""Convert a paired VISF .panim clip into VISE .zcd clip dictionaries.

Usage:
    python panim2vanim.py --panim path/to/clip.panim --slug bj --out <runner>/mods/stream
    python panim2vanim.py --panim clip.panim --slug bj --spec-only out.json

A .panim holds one loop for two actors (actor 0 = male/lead, actor 1 = partner)
as per-bone quaternion (and root position) tracks keyed at 30 fps. VISE's
zcd_write.py compiles an RSC8 ClipStore dictionary that the game streams from
mods/stream/addon/<dict>.zcd and plays through CTaskScriptedAnimation.

One dictionary per actor keeps each image under the 0xFFF0 ClipStore limit:
    <prefix>_<slug>_0.zcd   clip "loop"   (actor 0)
    <prefix>_<slug>_1.zcd   clip "loop"   (actor 1)

Tracks are written with raw 32-bit bone hashes (0x...), so no bone-name table
is needed. The root rotation/translation keys are emitted as authored
(root_space "native"), which places both actors relative to one shared origin.
"""

from __future__ import annotations

import argparse
import json
import math
import os
import struct
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "stream-anim"))
import zcd_write  # noqa: E402

HEADER_SIZE = 64
MAX_SYSTEM = 0xFFF0
ROOT_HASH = 0x6686685C  # skel_root
IDENTITY = (0.0, 0.0, 0.0, 1.0)


def parse_panim(path):
    data = open(path, "rb").read()
    if data[:4] != b"PANM":
        raise SystemExit(f"{path}: not a PANM file")
    fps = struct.unpack_from("<f", data, 8)[0]
    frames = struct.unpack_from("<I", data, 12)[0]
    actors = struct.unpack_from("<I", data, 16)[0]
    duration = struct.unpack_from("<f", data, 24)[0]
    if frames < 2 or fps <= 0:
        raise SystemExit(f"{path}: bad header frames={frames} fps={fps}")
    p = HEADER_SIZE
    tracks = []
    while p + 8 <= len(data):
        tid, flags = struct.unpack_from("<II", data, p)
        p += 8
        rec = {"id": tid, "rot": None, "pos": None}
        try:
            if flags & 1:
                rec["rot"] = [
                    struct.unpack_from("<4f", data, p + i * 16) for i in range(frames)
                ]
                p += frames * 16
            if flags & 2:
                rec["pos"] = [
                    struct.unpack_from("<3f", data, p + i * 12) for i in range(frames)
                ]
                p += frames * 12
            if flags & 4:
                p += frames * 12
        except struct.error:
            # A few shipped packs end a few bytes short on their last track;
            # keep every track that parsed and drop the clipped tail.
            break
        if tid != 0 and (rec["rot"] is not None or rec["pos"] is not None):
            tracks.append(rec)
    if p != len(data):
        print(f"note: {path}: parsed {p} of {len(data)} bytes", file=sys.stderr)
    # Split the track list by actor: every actor's list opens with skel_root.
    starts = [i for i, tr in enumerate(tracks) if tr["id"] == ROOT_HASH]
    if len(starts) != actors:
        starts = [0] if actors == 1 else starts
    if len(starts) < 1:
        starts = [0]
    groups = []
    for n, start in enumerate(starts):
        end = starts[n + 1] if n + 1 < len(starts) else len(tracks)
        groups.append(tracks[start:end])
    while len(groups) < actors:
        groups.append([])
    return {
        "fps": fps,
        "frames": frames,
        "duration": duration,
        "actors": actors,
        "groups": groups[:actors],
    }


def _is_static(values, eps=1e-6):
    first = values[0]
    for v in values[1:]:
        if any(abs(v[i] - first[i]) > eps for i in range(len(first))):
            return False
    return True


def _nearly_identity_rot(values, eps=1e-4):
    for v in values:
        # q and -q are the same rotation
        d = min(
            max(abs(v[0]), abs(v[1]), abs(v[2]), abs(v[3] - 1.0)),
            max(abs(v[0]), abs(v[1]), abs(v[2]), abs(v[3] + 1.0)),
        )
        if d > eps:
            return False
    return True


def _nearly_zero_pos(values, eps=1e-4):
    for v in values:
        if max(abs(v[0]), abs(v[1]), abs(v[2])) > eps:
            return False
    return True


def _sample(values, step):
    """Keep every `step`-th frame, always keeping the last frame (loop end)."""
    if step <= 1:
        return list(values)
    out = [values[i] for i in range(0, len(values), step)]
    if (len(values) - 1) % step != 0:
        out.append(values[-1])
    return out


def build_clip(group, source_fps, duration, step):
    tracks = []
    total = 0
    for rec in group:
        bone = "0x%08X" % rec["id"]
        if rec["rot"] is not None:
            total += 1
            rot = rec["rot"]
            if _is_static(rot):
                if not _nearly_identity_rot(rot):
                    tracks.append(
                        {
                            "bone": bone,
                            "kind": "boneRotation",
                            "keyframes": [[round(c, 6) for c in rot[0]]] * 2,
                        }
                    )
            else:
                keys = _sample(rot, step)
                tracks.append(
                    {
                        "bone": bone,
                        "kind": "boneRotation",
                        "keyframes": [[round(c, 6) for c in q] for q in keys],
                    }
                )
        if rec["pos"] is not None:
            pos = rec["pos"]
            if _is_static(pos):
                if not _nearly_zero_pos(pos):
                    tracks.append(
                        {
                            "bone": bone,
                            "kind": "boneTranslation",
                            "keyframes": [[round(c, 6) for c in pos[0]]] * 2,
                        }
                    )
            else:
                keys = _sample(pos, step)
                tracks.append(
                    {
                        "bone": bone,
                        "kind": "boneTranslation",
                        "keyframes": [[round(c, 6) for c in p] for p in keys],
                    }
                )
    # Every clip must span the same frame count.
    frames = 2
    for tr in tracks:
        frames = max(frames, len(tr["keyframes"]))
    for tr in tracks:
        if len(tr["keyframes"]) == 1:
            tr["keyframes"] = tr["keyframes"] * frames
    fps = source_fps / step
    return {
        "name": "loop",
        "fps": fps,
        "frames": frames,
        "root_space": "native",
        "tracks": tracks,
    }


def compile_one(dict_name, clip, buckets=1):
    spec = {"dict": dict_name, "fps": clip["fps"], "clips": [clip]}
    try:
        blob, name, names = zcd_write.compile_spec(spec, buckets)
    except SystemExit as exc:
        return None, str(exc)
    return blob, None


def convert(panim_path, slug, out_dir, prefix="bang_mod", buckets=1, max_step=8):
    info = parse_panim(panim_path)
    results = []
    for actor, group in enumerate(info["groups"]):
        if not group:
            continue
        chosen = None
        for step in range(1, max_step + 1):
            clip = build_clip(group, info["fps"], info["duration"], step)
            dict_name = f"{prefix}@{slug}_{actor}"
            blob, err = compile_one(dict_name, clip, buckets)
            if blob is not None:
                chosen = (dict_name, clip, blob, step)
                break
        if chosen is None:
            print(
                f"warn: {slug} actor {actor}: no step fits ({err})", file=sys.stderr
            )
            continue
        dict_name, clip, blob, step = chosen
        results.append(
            {
                "dict": dict_name,
                "actor": actor,
                "file": f"{dict_name}.zcd",
                "bytes": len(blob),
                "step": step,
                "fps": clip["fps"],
                "frames": clip["frames"],
                "tracks": len(clip["tracks"]),
            }
        )
        if out_dir:
            addon = os.path.join(out_dir, "addon")
            os.makedirs(addon, exist_ok=True)
            with open(os.path.join(addon, dict_name + ".zcd"), "wb") as f:
                f.write(blob)
    return results


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--panim", required=True, help="source .panim clip")
    ap.add_argument("--slug", required=True, help="short act id (bj, doggy, ...)")
    ap.add_argument(
        "--out", help="stream folder; files land in <out>/addon/<dict>.zcd"
    )
    ap.add_argument("--prefix", default="bang_mod", help="dictionary prefix")
    ap.add_argument("--buckets", type=int, default=1, choices=(1, 11))
    ap.add_argument("--report", action="store_true", help="print a JSON summary")
    args = ap.parse_args(argv)
    if not args.out:
        raise SystemExit("--out is required")
    results = convert(args.panim, args.slug, args.out, args.prefix, args.buckets)
    if args.report:
        print(json.dumps(results, indent=2))
    else:
        for r in results:
            print(
                f"{r['file']}: {r['bytes']} bytes, actor {r['actor']}, "
                f"{r['frames']} frames @ {r['fps']:.1f} fps, {r['tracks']} tracks"
            )
    return 0


if __name__ == "__main__":
    sys.exit(main())
