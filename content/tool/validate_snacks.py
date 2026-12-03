#!/usr/bin/env python3
"""Validate content/snacks.json: schema, word counts, forbidden words, commands.

Usage: python3 content/tool/validate_snacks.py [path/to/snacks.json]
Exit code 0 when valid. Standard library only, so it runs anywhere.
Link checking is separate: see check_links.py (network, weekly CI).
"""
import json
import re
import sys
from pathlib import Path

TOPICS = {"basics", "cgm", "food", "movement", "sleep", "stress",
          "highs", "lows", "appointments"}
TRIGGERS = {"first_week", "after_meal_spike", "post_walk", "overnight_high",
            "overnight_low", "high_variability", "high_time_in_range",
            "low_reading", "weekly_summary", "no_data"}
ID_RE = re.compile(r"^[a-z0-9]+(-[a-z0-9]+)*$")
URL_RE = re.compile(r"^https://[a-z0-9.-]+\.(gov)/\S*$")
BODY_WORDS = (35, 90)
TITLE_MAX_CHARS = 50
TAKEAWAY_MAX_WORDS = 20
MIN_SNACKS, MAX_SNACKS = 30, 40
# Words that make the app sound like it diagnoses, treats or gives dosing advice,
# or that moralise food.
FORBIDDEN = re.compile(
    r"\b(cure[sd]?|treat(s|ed|ing|ment|ments)?|diagnos\w*|prescri\w*|"
    r"dos(e|es|ed|ing|age|ages)|miracle|detox\w*|guarantee\w*|bad|"
    r"cheat\w*|junk|clean eating|must|should|never|always)\b", re.I)
# Steady is a lifestyle app, not a medical device: reads never name a
# condition, and neither do the titles of the pages they cite.
CONDITIONS = re.compile(
    r"\b(diabet\w*|prediabet\w*|type [12]|a1c|hba1c|insulin\w*|"
    r"hypoglyc\w*|hyperglyc\w*|disease\w*|patients?)\b", re.I)

# Reads explain; they do not tell the person what to do. A sentence may not
# open with a command ("Ask your care team", "Check drinks", "Do not wait"),
# including after a leading condition ("If you feel unwell, contact ...").
# Safety pointers stay as plain statements: "Feeling unwell is a reason to
# reach a care team or urgent care."
IMPERATIVE_VERBS = (
    "add|agree|aim|ask|avoid|be|begin|bring|call|check|choose|compare|"
    "consider|contact|cut|discuss|do|don't|drink|eat|fill|find|focus|follow|"
    "get|give|go|keep|know|learn|let|limit|log|look|make|mention|move|note|"
    "notice|pair|pick|plan|prepare|put|reach|read|record|remember|schedule|"
    "see|seek|share|skip|speak|start|stop|swap|take|talk|tell|think|track|"
    "try|use|wait|walk|watch|write")
IMPERATIVE = re.compile(
    rf"^(?:(?:if|when|before|after|while|once|until|unless)\b[^.]*?,\s*)?"
    rf"({IMPERATIVE_VERBS})\b", re.I)


def sentences(text):
    return [s for s in re.split(r"(?<=[.!?:])\s+|\n\n", text.strip()) if s]


def imperative(text):
    """The first sentence of [text] that opens with a command, or None."""
    for s in sentences(text):
        if IMPERATIVE.match(s.lstrip("\"'“‘(")):
            return s
    return None


def words(text):
    return len(re.findall(r"[A-Za-z0-9'’./%-]+", text))


def validate(data):
    errors = []
    sources = data.get("sources", {})
    if data.get("schemaVersion") != 1:
        errors.append("schemaVersion must be 1")
    for sid, s in sources.items():
        if set(s) != {"name", "title", "url"}:
            errors.append(f"source {sid}: keys must be name, title, url")
            continue
        if not URL_RE.match(s["url"]):
            errors.append(f"source {sid}: url must be an https .gov link")
        m = CONDITIONS.search(s["title"])
        if m:
            errors.append(f"source {sid}: condition word '{m.group(0)}' in title")
    snacks = data.get("snacks", [])
    if not MIN_SNACKS <= len(snacks) <= MAX_SNACKS:
        errors.append(f"expected {MIN_SNACKS}-{MAX_SNACKS} snacks, got {len(snacks)}")
    seen = set()
    used_sources = set()
    for sn in snacks:
        sid = sn.get("id", "<missing id>")
        where = f"snack {sid}"
        keys = {"id", "title", "topic", "body", "takeaway", "triggers", "sourceIds"}
        if set(sn) != keys:
            errors.append(f"{where}: keys must be exactly {sorted(keys)}")
            continue
        if not ID_RE.match(sid):
            errors.append(f"{where}: id must be kebab-case")
        if sid in seen:
            errors.append(f"{where}: duplicate id")
        seen.add(sid)
        if sn["topic"] not in TOPICS:
            errors.append(f"{where}: unknown topic {sn['topic']}")
        for t in sn["triggers"]:
            if t not in TRIGGERS:
                errors.append(f"{where}: unknown trigger {t}")
        if not sn["sourceIds"]:
            errors.append(f"{where}: needs at least one source")
        for s in sn["sourceIds"]:
            used_sources.add(s)
            if s not in sources:
                errors.append(f"{where}: unknown source {s}")
        if len(sn["title"]) > TITLE_MAX_CHARS:
            errors.append(f"{where}: title over {TITLE_MAX_CHARS} chars")
        n = words(sn["body"])
        if not BODY_WORDS[0] <= n <= BODY_WORDS[1]:
            errors.append(f"{where}: body is {n} words, want {BODY_WORDS[0]}-{BODY_WORDS[1]}")
        if words(sn["takeaway"]) > TAKEAWAY_MAX_WORDS:
            errors.append(f"{where}: takeaway over {TAKEAWAY_MAX_WORDS} words")
        if "—" in sn["body"] or "—" in sn["title"]:
            errors.append(f"{where}: no em dashes")
        for field in ("title", "body", "takeaway"):
            m = FORBIDDEN.search(sn[field])
            if m:
                errors.append(f"{where}: forbidden word '{m.group(0)}' in {field}")
            m = CONDITIONS.search(sn[field])
            if m:
                errors.append(f"{where}: condition word '{m.group(0)}' in {field}")
            cmd = imperative(sn[field])
            if cmd:
                errors.append(f"{where}: {field} tells the reader what to do: '{cmd}'")
    for sid in sources:
        if sid not in used_sources:
            errors.append(f"source {sid} is never used")
    # Every trigger needs at least one snack, and the daily pool must be large.
    covered = {t for sn in snacks for t in sn.get("triggers", [])}
    for t in sorted(TRIGGERS - covered):
        errors.append(f"trigger {t} has no snack")
    return errors


def main():
    path = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parent.parent / "snacks.json"
    errors = validate(json.loads(path.read_text(encoding="utf-8")))
    for e in errors:
        print("ERROR:", e)
    if not errors:
        print(f"OK: {path.name} is valid")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
