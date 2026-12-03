# Learn content

`snacks.json` holds the short reads ("snacks") the app offers in context and
lists in Settings > Library: 30 to 40
plain-language notes, about 35 to 90 words each, with a one-line takeaway, a
topic, the situations they suit (`triggers`) and the sources they are based on.
`LICENSES.md` lists those sources and the rules for using them.

## Shape

- `schemaVersion`: 1. `contentVersion`: a whole number, raised by one in
  every edit (the app only takes a higher one than it has).

- `sources`: id to `{name, title, url}`. Only https `.gov` links.
- `snacks[]`: `id`, `title`, `topic`, `body` (paragraphs split by a blank line),
  `takeaway`, `triggers`, `sourceIds`.
- `topic`: basics, cgm, food, movement, sleep, stress, highs, lows, appointments.
- `triggers`: when a read suits the moment: `after_meal_spike`,
  `post_walk`, `overnight_high`, `overnight_low`, `high_variability`,
  `high_time_in_range`, `low_reading`, `weekly_summary`, `no_data`, `first_week`.
  The app fires them from the data (`ReadTrigger` in `steady_features`) and
  offers a read whose trigger fired; with no match it offers the next unread
  one. A read that was opened is not offered again.

## Rules for writing

Plain, calm words. No advice to dose or change treatment, no diagnosis, no
food morality ("bad", "cheat"). Reads explain; they never tell the person what
to do, so no sentence opens with a command ("Ask", "Check", "Do not wait"),
even after an "If ..." clause. Safety pointers are plain statements: "Feeling
unwell is a reason to reach a care team or urgent care." The forbidden word
list and the command check live in `tool/validate_snacks.py`.

## Checks

```
python3 content/tool/validate_snacks.py          # schema, word counts, forbidden words, commands (every PR in CI)
python3 -m unittest discover -s content/tool     # validator tests
python3 content/tool/check_links.py              # needs network; weekly in CI (content-links.yml)
```

## Updates without an app release

The project's site publishes this file and `snacks.json.sig` (an Ed25519
signature by the maintainers) at
`https://steady-hq.github.io/steady/content/v1/`. The app checks there at
most once a day (Settings > Get new reads online, on by default; the
request carries nothing about the person) and uses newer reads only when
the signature matches a key in `contentSigners`
(`packages/steady_data/lib/src/remote_content.dart`), `contentVersion` is
higher, and the same safety rules pass in the app (`rules.json`, shared
with `tool/validate_snacks.py`). Otherwise it keeps what it has, and the
reads bundled here are always the fallback. Reads with a topic the app does
not know are left out, and unknown triggers are ignored, so add a topic or
trigger to the app before using it here. Changing the file's shape means a
new `v2` path, never an edit of `v1`.

A pull request that edits the reads must also update `snacks.json.sig`;
the checks verify it against the app's keys.
