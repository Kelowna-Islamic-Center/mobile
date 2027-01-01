"""Reads and writes the app's files for run.sh, and makes screenshots small enough for a log."""

import html
import json
import re
import struct
import sys
import zlib
from datetime import datetime, timedelta, timezone

KELOWNA = timezone(timedelta(hours=-7))


def preferences(content):
    return f"<?xml version='1.0' encoding='utf-8' standalone='yes' ?>\n<map>\n{content}\n</map>\n"


def text(key, value):
    return f'<string name="{key}">{html.escape(value)}</string>'


def times(at, asr_at=None):
    """Prayer times with Duhr at [at], and Asr at [asr_at] on the same day. Enough days that the app has nothing to download."""
    duhr = datetime.fromtimestamp(at, KELOWNA)
    others = {"fajr": "06:57", "shurooq": "08:55", "asr": "15:20", "maghrib": "17:06", "isha": "18:44", "jumuah": "13:30"}
    if asr_at:
        others["asr"] = datetime.fromtimestamp(asr_at, KELOWNA).strftime("%H:%M")
    days = [
        {
            "date": str(duhr.date() + timedelta(days=day)),
            "method": "HANAFI",
            "times": {**others, "duhr": duhr.strftime("%H:%M")},
        }
        for day in range(-2, 4)
    ]
    return preferences(text("days", json.dumps(days)))


def settings(alert_type, paused_until=None):
    """
    Only the athan of Duhr is on. In the form of the app's first version, which the app must still understand.
    With [paused_until], the end of an hour's pause, those of Duhr and Asr are on, and it is everything that the present app saves.
    """
    if paused_until is None:
        athans = '<set name="athans"><string>DUHR</string></set>'
        return preferences("\n".join([athans, text("alertType", alert_type), text("language", "ENGLISH")]))
    prayers = ["FAJR", "DUHR", "ASR", "MAGHRIB", "ISHA", "JUMUAH"]
    return preferences("\n".join([
        '<set name="athans"><string>DUHR</string><string>ASR</string></set>',
        '<set name="reminders" />',
        *(f'<int name="minutesBefore.{prayer}" value="10" />' for prayer in prayers),
        f'<long name="pausedFrom" value="{(paused_until - 3600) * 1000}" />',
        f'<long name="pausedUntil" value="{paused_until * 1000}" />',
        text("alertType", alert_type),
        text("calculationMethod", "HANAFI"),
        text("iftarCountdown", "RAMADAN"),
        '<int name="hijriCorrection" value="0" />',
        text("language", "ENGLISH"),
    ]))


def plan(*alerts):
    """Test alerts, such as REMINDER:1767225600. The app keeps them when it plans again."""
    planned = []
    for alert in alerts:
        kind, at = alert.split(":")
        trigger = int(at) * 1000
        athan = trigger + (600_000 if kind == "REMINDER" else 0)
        planned.append({"kind": kind, "prayer": "DUHR", "athanAt": athan, "trigger": trigger, "isTest": True})
    return preferences(text("plan", json.dumps({"alerts": planned})))


def result(kind, at):
    """Finds an alert in the app's own list of the last alerts: its result and its delay in seconds."""
    saved = re.search(r'<string name="entries">(.*?)</string>', sys.stdin.read(), re.S)
    for entry in json.loads(html.unescape(saved[1])) if saved else []:
        if entry["alert"]["kind"] == kind and entry["alert"]["trigger"] == int(at) * 1000:
            delay = (entry["startedAt"] - entry["alert"]["trigger"]) / 1000 if "startedAt" in entry else "-"
            return f"{entry['result']} {delay}"
    return ""


def screen_texts():
    found = re.findall(r'(?:text|content-desc)="([^"]+)"', sys.stdin.read())
    return " | ".join(html.unescape(found_text) for found_text in found)


def middle(label):
    """Where to tap the first element with this text."""
    for node in re.findall(r"<node [^>]*>", sys.stdin.read()):
        bounds = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', node)
        if bounds and re.search(rf'(?:text|content-desc)="{label}"', node, re.I):
            left, top, right, bottom = map(int, bounds.groups())
            return f"{(left + right) // 2} {(top + bottom) // 2}"
    return ""


def small_png(source, target):
    """Half the size and fewer colours. Only for the kind of PNG that screencap makes: 8 bits, not interlaced."""
    data = open(source, "rb").read()
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        sys.exit("not a PNG")
    at, packed = 8, b""
    while at < len(data):
        length, kind = struct.unpack(">I4s", data[at : at + 8])
        body = data[at + 8 : at + 8 + length]
        if kind == b"IHDR":
            width, height, bits, colours, _, _, interlaced = struct.unpack(">IIBBBBB", body)
        elif kind == b"IDAT":
            packed += body
        at += length + 12
    if bits != 8 or colours not in (2, 6) or interlaced:
        sys.exit("unknown kind of PNG")
    size = 4 if colours == 6 else 3
    raw = zlib.decompress(packed)
    stride = width * size
    previous, small = bytearray(stride), bytearray()
    for y in range(height):
        start = y * (stride + 1)
        method, line = raw[start], bytearray(raw[start + 1 : start + 1 + stride])
        for x in range(stride if method else 0):
            left = line[x - size] if x >= size else 0
            up = previous[x]
            corner = previous[x - size] if x >= size else 0
            if method == 1:
                guess = left
            elif method == 2:
                guess = up
            elif method == 3:
                guess = (left + up) // 2
            else:
                guess = min((left, up, corner), key=lambda value: abs(left + up - corner - value))
            line[x] = (line[x] + guess) & 255
        if y % 2 == 0:
            small.append(0)
            for x in range(0, width - 1, 2):
                small += bytes(value & 0xF0 for value in line[x * size : x * size + 3])
        previous = line

    def chunk(kind, body):
        return struct.pack(">I", len(body)) + kind + body + struct.pack(">I", zlib.crc32(kind + body))

    header = struct.pack(">IIBBBBB", width // 2, (height + 1) // 2, 8, 2, 0, 0, 0)
    with open(target, "wb") as file:
        file.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"IDAT", zlib.compress(small, 9)) + chunk(b"IEND", b""))


if __name__ == "__main__":
    command, *arguments = sys.argv[1:]
    if command == "times":
        print(times(*map(int, arguments)), end="")
    elif command == "settings":
        print(settings(arguments[0], *map(int, arguments[1:])), end="")
    elif command == "plan":
        print(plan(*arguments), end="")
    elif command == "result":
        print(result(*arguments))
    elif command == "texts":
        print(screen_texts())
    elif command == "middle":
        print(middle(*arguments))
    elif command == "small-png":
        small_png(*arguments)
    else:
        sys.exit(f"unknown command {command}")
