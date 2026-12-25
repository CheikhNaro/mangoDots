#!/usr/bin/env python3
import datetime as dt, pathlib

OUT = pathlib.Path.home() / ".local/share/calendars/fetes_internationales"
OUT.mkdir(parents=True, exist_ok=True)

def easter(y):
    a, b, c = y % 19, y // 100, y % 100
    d, e = b // 4, b % 4
    f = (b + 8) // 25
    g = (b - f + 1) // 3
    h = (19 * a + b - d - g + 15) % 30
    i, k = c // 4, c % 4
    l = (32 + 2 * e + 2 * i - h - k) % 7
    m = (a + 11 * h + 22 * l) // 451
    month = (h + l - 7 * m + 114) // 31
    day = ((h + l - 7 * m + 114) % 31) + 1
    return dt.date(y, month, day)

def nth_weekday(y, m, wd, n):          # lundi = 0
    d = dt.date(y, m, 1)
    d += dt.timedelta((wd - d.weekday()) % 7)
    return d + dt.timedelta(7 * (n - 1))

def last_weekday(y, m, wd):
    d = dt.date(y + (m == 12), m % 12 + 1, 1) - dt.timedelta(1)
    return d - dt.timedelta((d.weekday() - wd) % 7)

def fete_des_meres(y):
    # Dernier dimanche de mai, sauf s'il tombe sur la Pentecôte -> 1er dimanche de juin
    d = last_weekday(y, 5, 6)
    return d + dt.timedelta(7) if d == easter(y) + dt.timedelta(49) else d

def write(uid, d, title):
    e = d + dt.timedelta(1)
    ics = (
        "BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//fetes//FR\r\n"
        "BEGIN:VEVENT\r\n"
        f"UID:{uid}@fetes\r\nDTSTAMP:20260101T000000Z\r\n"
        f"DTSTART;VALUE=DATE:{d:%Y%m%d}\r\nDTEND;VALUE=DATE:{e:%Y%m%d}\r\n"
        f"SUMMARY:{title}\r\n"
        "END:VEVENT\r\nEND:VCALENDAR\r\n"
    )
    (OUT / f"{uid}.ics").write_text(ics, encoding="utf-8")

for y in range(2026, 2036):
    write(f"valentin-{y}",   dt.date(y, 2, 14),                      "Saint-Valentin")
    write(f"femme-{y}",      dt.date(y, 3, 8),                       "Journée internationale des femmes")
    write(f"meres-{y}",      fete_des_meres(y),                      "Fête des mères")
    write(f"peres-{y}",      nth_weekday(y, 6, 6, 3),                "Fête des pères")
    write(f"blackfriday-{y}", nth_weekday(y, 11, 3, 4) + dt.timedelta(1), "Black Friday")
print("OK")
