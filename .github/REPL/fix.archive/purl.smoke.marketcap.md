# purl smoke test — "fastest-growing big tech, last year" (session 8fa15509, 2026-10-18)

A real user conversation used as an end-to-end smoke test of plan 106: purl fetches the data, then
`prg ask` / bin2md read it. This file records what worked, what failed, and the
measurements, so later tests can repeat the run.

## The conversation (4 user turns)

| # | user said | what ran | outcome |
|---|-----------|----------|---------|
| 1 | "market cap of the 7 biggest tech companies, monthly, last year" | `prg-ask.sh "question"` (1-arg form, 106 T) | intent found **no source**: the question names no site or recipe, so it asked only over local files. FAIL (expected) |
| 1b | (agent fallback) | `purl.sh web "<question>"` (Bing) | results were off topic (HR-software sites, a Japanese celebrity blog), so all were deleted. **Bing's relevance is the weak link** |
| 1c | (agent fallback) | per-company `companiesmarketcap.com/<slug>/marketcap/` page fetch | it worked. Calendar-2025 table; AAPL Nov-2025 spot check 4.10T (Yahoo close × SEC shares) vs site 4.12T, within 1% |
| 2 | "add duckduckgo" | probe, then plan update | DDG `html.duckduckgo.com` returned **202 + anomaly page from every Azure egress IP** (cj08 WSL, c07, c03). It returned 200 with 10 results via `/mnt/c/Windows/System32/curl.exe` (corp egress). Plan 106 G10 + Phase V `c17aff5f` |
| 3 | "find the fastest-growing corp; SpaceX should be in the top 7 after its IPO" | re-read the same pages | SpaceX IPO'd 2026-06-13; it is #7 today |
| 4 | "last year = 2025-10 → 2026-10, redo it **by purl in parallel**" | `purl.sh each`, PURL_JOBS=10 | **PASS**: 10/10 pages, rc 0, **1118 ms wall** |

## The parallel fetch (turn 4) — the run being tested

```bash
for s in nvidia apple alphabet-google microsoft amazon tsmc spacex meta-platforms broadcom tesla; do
  printf 'https://companiesmarketcap.com/%s/marketcap/\t\n' "$s"
done | PURL_JOBS=10 .github/skills/purl/purl.sh each
```

One dir per target under `<session>/files/marketcap_<hex8>/` (the `index.html` page plus a `purl.prg.jsonl`
manifest). Every manifest row has `src=page http=200`. All rows have the same timestamp, 2026-10-18T09:17:58Z, which
confirms that GNU parallel ran all ten at once:

| dir | slug | http | bytes | sha256[:12] |
|-----|------|------|-------|-------------|
| marketcap_450fba76 | nvidia | 200 | 70232 | e3007d82fe25 |
| marketcap_c18a002e | apple | 200 | 70672 | 77787da7b06c |
| marketcap_e715688d | alphabet-google | 200 | 63448 | 1520c67a4858 |
| marketcap_88113606 | microsoft | 200 | 68461 | 5c7799d94f01 |
| marketcap_338a8ff7 | amazon | 200 | 69683 | 0e74703aca34 |
| marketcap_e2bd8e5a | tsmc | 200 | 68281 | a84010ee598d |
| marketcap_cf051a37 | spacex | 200 | 41508 | edce978a41e4 |
| marketcap_a9424b98 | meta-platforms | 200 | 54265 | da3723d57b43 |
| marketcap_a94536c0 | broadcom | 200 | 61008 | d24677bdfe86 |
| marketcap_4f940f7d | tesla | 200 | 60024 | b688296c7782 |

Extraction: each page embeds `data = [{"d":<unix>,"m":<value>}, ...]`. `m` is in units of $100k, so `m/1e7` gives $T. Each monthly
column uses the month-end point, or the last weekly point on or before month end. The base date is 2025-10-18. SpaceX's base is its IPO day.
Output: `<session>/files/marketcap_last_year/top10_tech_marketcap_2025-10_to_2026-10_usd_trillion.csv`.

## Result (USD trillions, ranked by 1-year growth)

| company | Oct 25 | Nov | Dec | Jan 26 | Feb | Mar | Apr | May | Jun | Jul | Aug | Sep | 18 Oct 26 | growth |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| TSMC | 1.53 | 1.51 | 1.57 | 1.71 | 1.94 | 1.70 | 2.09 | 2.17 | 2.24 | 2.09 | 2.17 | 2.34 | 2.14 | +39.8% |
| Alphabet | 3.15 | 3.86 | 3.80 | 4.09 | 3.77 | 3.31 | 4.14 | 4.56 | 4.08 | 3.90 | 4.19 | 4.17 | 4.12 | +34.4% |
| Apple | 4.00 | 4.12 | 4.00 | 3.83 | 3.88 | 3.72 | 3.99 | 4.58 | 4.17 | 4.89 | 4.67 | 4.98 | 5.01 | +33.9% |
| Amazon | 2.39 | 2.49 | 2.49 | 2.56 | 2.25 | 2.14 | 2.84 | 2.91 | 2.50 | 2.50 | 2.87 | 2.69 | 2.70 | +18.7% |
| NVIDIA | 4.92 | 4.30 | 4.64 | 4.65 | 4.31 | 4.07 | 5.06 | 5.11 | 4.66 | 5.01 | 5.25 | 5.44 | 5.17 | +15.9% |
| Microsoft | 3.89 | 3.66 | 3.63 | 3.20 | 2.92 | 2.65 | 3.16 | 3.35 | 2.77 | 2.84 | 3.81 | 3.83 | 3.93 | +2.9% |
| Meta | 1.86 | 1.63 | 1.67 | 1.81 | 1.64 | 1.33 | 1.71 | 1.61 | 1.40 | 1.51 | 1.47 | 1.92 | 1.81 | +0.3% |
| Tesla | 1.44 | 1.43 | 1.58 | 1.62 | 1.51 | 1.36 | 1.41 | 1.64 | 1.43 | 1.24 | 1.38 | 1.47 | 1.40 | −4.1% |
| Broadcom | 1.67 | 1.90 | 1.67 | 1.57 | 1.52 | 1.43 | 2.00 | 2.12 | 1.74 | 1.82 | 1.76 | 1.68 | 1.57 | −4.9% |
| SpaceX | – | – | – | – | – | – | – | – | 2.02 | 1.52 | 1.87 | 1.96 | 1.92 | −8.6% (vs IPO 2.11) |

Top 7 by market value today: NVIDIA, Apple, Alphabet, Microsoft, Amazon, TSMC, **SpaceX (#7, 1.92T)**, ahead of Meta at 1.81T.
Fastest growth: **TSMC +39.8%**. companiesmarketcap.com is an aggregator, not an official source.

## Findings for plan 106

1. **`purl.sh each` fan-out works as designed.** 10 targets ran with PURL_JOBS=10 in 1.1 s, one dir and one manifest per target.
   This is the 106 T path; it was gated offline before, and this is its first live multi-URL run.
2. **Intent misses "implied" sources.** "Market cap of the biggest tech companies" names no site, so `purl.sh intent`
   emits nothing and `prg ask` reads only local files. That behaviour is correct by design (106 T: no named source means a local ask).
   It means a data question with no named source needs the *agent* to choose a source; the tool won't.
3. **Bing (`web`) gives poor results for finance/data questions.** Turn 1b returned only unrelated pages. This motivates G10 (DDG) and
   possibly a domain hint (`site:`) in the `web` recipe.
4. **DDG is blocked from Azure egress (202 anomaly page).** It returned 200 via Windows `curl.exe`. Phase V (V.1 recipe + one clear message
   on block, V.2 WSL `curl.exe` fallback) is planned in `106.purl.org.txt` @ `c17aff5f`, not built yet.
5. **HTML with embedded JSON series has no tabular form for bin2md.** The data is in a `<script>` array, so
   `prg ask` over these dirs sees prose, not a table. An extraction step (script JSON to csv) turned the pages
   into a CSV, and only then can `prg ask` query it. Candidate: a purl post-step that writes a `.csv` beside the page whenever it
   finds a `[{"d":..,"m":..}]`-style series.

## Evidence
- 10/10 pages fetched in parallel, rc 0, 1118 ms wall. [`purl.sh each` PURL_JOBS=10, 2026-10-18T09:17:58Z, manifests `marketcap_*/purl.prg.jsonl`]
- DDG blocked from Azure, reachable via corp egress. [`c17aff5f`]
- TSMC fastest-growing at +39.8%; SpaceX #7 at 1.924T. [`files/marketcap_last_year/top10_tech_marketcap_2025-10_to_2026-10_usd_trillion.csv` rows TSMC, SpaceX]
- AAPL spot check 4.10T vs 4.12T. [Yahoo AAPL 2025-11-28 close 271.86 × SEC 10-K share count]
