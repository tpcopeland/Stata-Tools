<p align="center"><img src="../_resources/logos/datamap_hex.svg" width="150" alt="datamap hex logo"></p>

# datamap — Describe and check data you can't share

**Version 2.1.5** | 2026-12-17

[![version](https://img.shields.io/badge/version-2.1.5-1a5f91?style=flat-square)](#version-history) [![Stata 16+](https://img.shields.io/badge/Stata-16%2B-1a5f91?style=flat-square)](#requirements) [![MIT license](https://img.shields.io/badge/license-MIT-1a5f91?style=flat-square)](../LICENSE) [![Part of Stata-Tools](https://img.shields.io/badge/part%20of-Stata--Tools-0e3a5a?style=flat-square)](../README.md)

**[Quick Start](#quick-start)** · **[Installation](#installation)** · **[Migrating from 1.x](#migrating-from-1x)** · **[Using datamap with a coding agent](#using-datamap-with-a-coding-agent)** · **[Worked Examples](#worked-examples)** · **[Key Options](#key-options)** · **[Stata-Tools](../README.md)** · **[Report a bug](https://github.com/tpcopeland/Stata-Tools/issues)**

`datamap` and its companion commands describe a dataset without exposing its rows, then check it as it changes: privacy-aware Markdown documentation that a person or a coding agent can read, snapshots and diffs that show what a data step did, merge preflight, QC gates that stop a do-file when an expectation fails, a QA ledger, and missing-value pattern tables. They are for analysts who must document, hand over, or work on data they cannot share.

## Quick Start

After [installing](#installation), document Stata's `auto` data:

```stata
sysuse auto, clear
datamap, output(auto_map.md)
```

`datamap` writes one Markdown file: a header for the dataset (source, label, observations, sort order, notes, data signature, and what was withheld) and a Variables table. Frequency cells below the default `mincell(5)` are suppressed. The Variables table, as written to the file:

<!-- demo-output:start quickstart -->
| Variable | Label | Type | Missing | Values/Statistics |
|---|---|---|---|---|
| `make` | Make and model | str18 | 0 (0.0%) | N=74; 74 distinct; max length 17 |
| `price` | Price | int | 0 (0.0%) | N=74; mean=6,165; SD=2,949; median=5,006; IQR=4,195-6,342; range=3,291-15,906 |
| `mpg` | Mileage (mpg) | int | 0 (0.0%) | 12: suppressed (<5)<br>14: 6 (8.1%)<br>15: suppressed (<5)<br>16: suppressed (<5)<br>17: suppressed (<5)<br>18: 9 (12.2%)<br>19: 8 (10.8%)<br>20: suppressed (<5)<br>21: 5 (6.8%)<br>22: 5 (6.8%)<br>23: suppressed (<5)<br>24: suppressed (<5)<br>25: 5 (6.8%)<br>26: suppressed (<5)<br>28: suppressed (<5)<br>29: suppressed (<5)<br>30: suppressed (<5)<br>31: suppressed (<5)<br>34: suppressed (<5)<br>35: suppressed (<5)<br>41: suppressed (<5) |
| `rep78` | Repair record 1978 | int | 5 (6.8%) | 1: suppressed (<5)<br>2: suppressed (complementary)<br>3: 30 (40.5%)<br>4: 18 (24.3%)<br>5: 11 (14.9%) |
| `headroom` | Headroom (in.) | float | 0 (0.0%) | 1.5: suppressed (<5)<br>2.0: 13 (17.6%)<br>2.5: 14 (18.9%)<br>3.0: 13 (17.6%)<br>3.5: 15 (20.3%)<br>4.0: 10 (13.5%)<br>4.5: suppressed (<5)<br>5.0: suppressed (<5) |
| `trunk` | Trunk space (cu. ft.) | int | 0 (0.0%) | 5: suppressed (<5)<br>6: suppressed (<5)<br>7: suppressed (<5)<br>8: 5 (6.8%)<br>9: suppressed (<5)<br>10: 5 (6.8%)<br>11: 8 (10.8%)<br>12: suppressed (<5)<br>13: suppressed (<5)<br>14: suppressed (<5)<br>15: 5 (6.8%)<br>16: 12 (16.2%)<br>17: 8 (10.8%)<br>18: suppressed (<5)<br>20: 6 (8.1%)<br>21: suppressed (<5)<br>22: suppressed (<5)<br>23: suppressed (<5) |
| `weight` | Weight (lbs.) | int | 0 (0.0%) | N=74; mean=3,019; SD=777; median=3,190; IQR=2,240-3,600; range=1,760-4,840 |
| `length` | Length (in.) | int | 0 (0.0%) | N=74; mean=188; SD=22.27; median=192; IQR=170-204; range=142-233 |
| `turn` | Turn circle (ft.) | int | 0 (0.0%) | 31: suppressed (<5)<br>32: suppressed (<5)<br>33: suppressed (<5)<br>34: 6 (8.1%)<br>35: 6 (8.1%)<br>36: 9 (12.2%)<br>37: suppressed (<5)<br>38: suppressed (<5)<br>39: suppressed (<5)<br>40: 6 (8.1%)<br>41: suppressed (<5)<br>42: 7 (9.5%)<br>43: 12 (16.2%)<br>44: suppressed (<5)<br>45: suppressed (<5)<br>46: suppressed (<5)<br>48: suppressed (<5)<br>51: suppressed (<5) |
| `displacement` | Displacement (cu. in.) | int | 0 (0.0%) | N=74; mean=197; SD=91.84; median=196; IQR=119-250; range=79.00-425.00 |
| `gear_ratio` | Gear ratio | float | 0 (0.0%) | N=74; mean=3.01; SD=0.456; median=2.96; IQR=2.73-3.37; range=2.19-3.89 |
| `foreign` | Car origin | byte | 0 (0.0%) | 0 Domestic: 52 (70.3%)<br>1 Foreign: 22 (29.7%) |
<!-- demo-output:end quickstart -->

## Features

- **Aggregate by default.** `datamap` writes class-level summaries, suppresses frequency cells below `mincell(5)`, and caps distinct-value counts at `uniqcap(1000)`; row-level sample values appear only when `samples()` asks for them, and `datesafe` withholds date values.
- **One document command, one collector.** The Markdown document and the `saving()` metadata table (37 columns, optional CSV copy) are built from the same frames, so the file and the table cannot disagree. Markdown is the only file format.
- **The facts code needs.** Each variable row shows its storage type and date family (`long`, `str12`, `strL`, `double %tc datetime`), its missing count with every extended-missing code (`276 (9.2%): . 51, .a Refused 145, .b Not asked 80`), and for text the numeric-parsable share, non-numeric tokens, padded values, and date-like pattern; the header shows declared `xtset`, `stset`, `svyset`, and `mi` settings; several files in one document get a Linkage block with type conflicts and the merge type each key implies.
- **What a data step changed.** `dataprobe, snapshot()` stores a profile and `dataprobe, diff()` prints the N change, key uniqueness before and after, and one line per variable that was added, dropped, retyped, or moved; `keyset()` reports a merge's key types, uniqueness, and matched counts before `merge` runs.
- **A safe preset for logs that leave the machine.** `safe` (or `dataqa set agent` for a session) applies small-cell masking, drops likely identifiers, and withholds exact dates on `datamap`, `dataprobe`, and `datamvp`; it covers printed output and written files, not stored results.
- **Gates that stop a do-file, and a record of them.** `dataprobe` invariants such as `expectn()`, `isid()`, `inrange()`, and `rule()` exit with return code 9; `dataqa` keeps a ledger row per gate entry and refuses a release copy that shows a small cell.
- **Missing-data patterns.** `datamvp` tabulates joint missingness, tests for monotone missingness, and draws bar, pattern, matrix, and correlation graphs.

## Requirements

- Stata 16 or later
- No external package dependencies for the four commands
- Pandoc is optional and is needed only when converting a `datamap` Markdown file to HTML, PDF, or Word

The repository demo uses the sibling `logdoc` and `tc_schemes` packages to regenerate console transcripts and the gallery graph. It installs them from the checkout when available and otherwise uses their public Stata-Tools sources.

## Installation

```stata
capture ado uninstall datamap
net install datamap, from("https://raw.githubusercontent.com/tpcopeland/Stata-Tools/main/datamap") replace
```

Upgrading from 1.x: run `ado uninstall datamap` first, then install. `net install, replace` alone leaves the removed `datadict.ado` and `datadict.sthlp` behind in PLUS, still runnable and now out of step with the new helpers, and registers `datamap` a second time, after which `ado uninstall datamap` stops with "criterion matches more than one package". To recover from an in-place upgrade, run `ado dir`, uninstall each `datamap` entry by its number, highest first (for example `ado uninstall [2]`, then `ado uninstall [1]`), and install again. After a clean install `datadict` is unrecognized (r(199)).

## Commands

| Command | Purpose |
|---------|---------|
| `datamap` | Write privacy-aware Markdown documentation for one dataset or a collection of `.dta` files, and a machine-readable variable table with `saving()` |
| `dataprobe` | Profile data in the console, enforce declared invariants and sanity bands, snapshot and diff a dataset, and preflight a merge key |
| `dataqa` | Set session QA defaults (including the agent-safe preset) and report, assert, compare, and export the ledger `dataprobe` writes |
| `datamvp` | Tabulate missing-value patterns, test monotone missingness, and draw missingness graphs |

## How It Works

`datamap` and `dataprobe` use the same classifier. It applies `exclude()` first, then explicit `continuous()`, `categorical()`, and `date()` overrides, followed by string type, date formats, value labels or low cardinality, and continuous fallback; `config()` can supply reusable settings. Categorical shares use N including missing as the denominator everywhere, so a variable's levels and its missing codes sum to 100%.

`datamap` collects each dataset once into three frames (datasets, variables, levels) and renders from them: the Markdown document and `saving()` read only those frames. `dataprobe` keeps its own profiler and shares the classifier, the `saving()` column schema, and the percent rule.

The default input is the dataset in memory. `single()` reads one `.dta` file, `directory()` scans a folder (add `recursive` for nested folders), `filelist()` reads a named list of files, and `manifest()` reads a text file naming one dataset per line. A varlist narrows the variables only with in-memory data or `single()`.

The document is one section per dataset: a header, the Variables table, flags and candidates under `quality`, and optional structure, missingness, and sample-row sections. The title block, contents, notes, change log, and footer are written only when a document option (`title()`, `subtitle()`, `version()`, `author()`, `docdate()`, `notes()`, `changelog()`) is given; the contents also appear with two or more datasets, followed by a Linkage block that lists each variable name shared by two or more files with its storage type per file, whether it is unique per file, the merge type it implies, and a flag for a numeric-versus-string conflict or a value label defined differently in two files. `separate` writes one document per dataset (`<dataset>_map.md`, or another `suffix()`, beside the dataset or in `outdir()`), and `append` adds dataset sections to an existing file.

The default Variables columns are Variable, Label, Type, Missing, and Values/Statistics. `columns()` chooses and orders `variable`, `label`, `type`, `class`, `format`, `vallabel`, `missing`, `values`, `notes`, `chars`, `unique`, and `position`; `compact` is the preset `variable type label missing unique`. The data signature is always printed. The Missing cell is masked like any other cell: below `mincell()` a count prints as `suppressed (<5)`, a code whose count would give a withheld count back is withheld too, and when the total is withheld every code is; a variable with only `.` missing has no breakdown. Settings read from the dataset (`xtset`, `tsset`, `stset`, `svyset`, `mi`) are printed as declared; structure found by `detect()` is labelled inferred. The placeholder candidates under `quality` are a heuristic (placeholder dates and values after the run date, plus the values you declare with `placeholders()`); they have no citable source, are listed as "Candidates (not applied)", and are never excluded or changed.

On successful in-memory runs, `datamap` leaves the caller's observations, variables, sort order, labels, characteristics, and data signature unchanged. File-based routes preserve and restore the caller's data; `dataprobe` always restores it, and `datamvp` is `sortpreserve`.

### Migrating from 1.x

`datadict`, the text layout, and `format(json)` are gone. The table lists every removed command, option, config key, and stored result. A removed option stops with r(198) and, for `format()`, `datevars()`, and `date()` holding a date string, a message that names the replacement; `datadict` itself is unrecognized (r(199)) after a clean install, so a stale call fails loudly rather than writing the wrong file.

| 1.x | 2.0.0 |
|---|---|
| `datadict, output(d.md) missing stats` | `datamap, output(d.md)`. The Missing column and the statistics are always written. |
| `datadict, output(d.md) detail` | `datamap, output(d.md) columns(variable label type format vallabel missing values notes chars)` |
| `datadict, ... datasignature` | `datamap, ...`. The data signature is always printed. |
| `datadict, ... date("2026-01-01")` | `datamap, ... docdate("2026-01-01")`. `date()` now takes a varlist and classifies variables as dates. |
| `datadict, ... datevars(v)` | `datamap, ... date(v)`. `datevars()` stops with r(198). |
| `datadict, directory(d) separate` | `datamap, directory(d) separate suffix(_dictionary)`. The default suffix is `_map`; files are named `<dataset><suffix>.md`. |
| `datadict` with no `output()` (`data_dictionary.md`) | `datamap` (`datamap.md`) |
| `datadict, manifest(f)`, `title()`, `subtitle()`, `version()`, `author()`, `notes()`, `changelog()`, `columns()`, `outdir()` | The same options on `datamap`. A document option adds the title block, contents, notes, change log, and footer. |
| `datamap` (text map, `datamap.txt`) | `datamap` writes Markdown to `datamap.md`; a `.txt` name still gets Markdown |
| `datamap, format(json)` or `format(text)` | `format()` stops with r(198). Use `saving(f, replace csv)` for a machine-readable table; it holds the 27 columns of 1.10.6 unchanged plus 10 new ones. |
| `datamap, noguidance` | Removed (r(198)). The guidance prose is gone from the output. |
| `datamap, compact` | `compact` is now the preset `variable type label missing unique`; `compact` with `columns()` stops with r(198). |
| `datamap, append` on a text file | `append` adds dataset sections to a Markdown file; it stops with r(198) with a document option or `separate`. |
| `datadict, ... missing`, `datamap, missing(detail)` | Bare `missing` and `stats` stop with r(198). `missing(detail)` and `missing(pattern)` still add the missingness section. |
| config key `format = json`, `missing = yes`, `stats`, `detail`, `datasignature`, `noguidance` | `format` and `missing = yes\|no` stop with r(198) naming the key. `stats`, `detail`, `datasignature`, and `noguidance` are ignored with a note, as is any key no command reads, a line with no `=` or `:`, and a switch whose value is not yes or no (1.x ignored all of these silently). The `datevars` key now sets `date()`; the `docdate` key sets the document date. |
| `saving(f, replace foo)` | A suboption other than `replace` or `csv` stops with r(198); 1.x ignored it. |
| `r(nobs_total)`, `r(nvars_total)` (`datadict`) | `r(nobs)` and `r(nvars)`, set only for a run on the data in memory or `single()` (not for `filelist()`, `directory()`, or `manifest()`, even when they name one file). |
| `r(format)` | Removed. |
| `r(output)` under `separate` | Unset under `separate`. Read `r(outputs)`, a `;`-separated list of the files written. |
| Categorical shares in `datadict` (of nonmissing) | Of N including missing, as `datamap` and `dataprobe` always did. |

`dataprobe` keeps its 1.x calls. Three behaviours changed. First, `saving()`, `compare()`, `diff()`, `snapshot()`, and `makespec()` targets are checked before any output (a missing folder is r(603), an existing target without `replace` is r(110) or r(602), and `compare()` or `diff()` naming the current frame is r(198)), second, a `keyset()` type conflict is a failed entry (return code 9, or a warning under `warn`) where 1.x stopped with an error; third, `compare()` prints one line per changed variable (`gear_ratio: dropped (float)`, `flag: added (byte, categorical)`) and `no changes`, in place of the aggregate `added:` and `dropped:` lines and `no schema drift detected`.

## Choosing a Workflow

| Goal | Command | Result |
|------|---------|--------|
| Give a person or a coding agent the structure of a dataset | `datamap` | Markdown header, variable table, flags, optional structure and missingness sections |
| Publish a readable variable reference | `datamap` with `title()`, `notes()`, `changelog()` | Title block, contents, notes, change log, footer |
| Hand a variable-level table to code | `datamap, saving()` | `.dta` (and `.csv` with `csv`) with 37 columns per variable |
| Document a collection and see how the files link | `datamap, directory()` or `filelist()` | One document with a Linkage block, or `separate` documents |
| See what a data step changed | `dataprobe, snapshot()` then `diff()` | N, key, and one line per changed variable |
| Check a merge before running it | `dataprobe, keyset()` | Types, uniqueness, merge type, matched and unmatched keys |
| Inspect or gate a dataset | `dataprobe` | Console profile, expectation verdict, optional profile or violation artifact |
| Keep a structured record of every gate run | `dataqa` | Ledger rows per gate entry, a register draft, and an assert that every expected dataset was checked |
| Understand joint missingness | `datamvp` | Pattern-frequency table, monotone test, generated indicators, or graph |

Start with one dataset and the default output. Add `exclude()` and `datesafe` (or `safe`) before sharing a map, then move to `directory()` plus `recursive` for nested collections.

### Using datamap with a coding agent

An agent that writes Stata code cannot look at the rows and cannot see what a data step did. Four situations, one command each; with `safe` on, each prints aggregates only.

| Situation | Command | What the agent learns |
|---|---|---|
| Before writing code | `datamap, safe output(map.md)` | Every variable's storage type, label, missing counts, levels or statistics, the declared panel and survival settings, and for several files which variables link them |
| After each data step | `dataprobe, diff(prev) snapshot(prev, replace) gatesonly` | N before and after, key uniqueness, and one line per added, dropped, retyped, or changed variable |
| Before a merge | `dataprobe, gatesonly keyset(<key> using <file>.dta)` | Key types, uniqueness on each side, the implied merge type, and matched, memory-only, and file-only key counts |
| When a result looks wrong | `dataprobe, brief` | One line per variable, flagged variables first, top levels for categoricals |

`dataqa set agent` switches `safe` on for `datamap`, `dataprobe`, and `datamvp` until `dataqa set clear`. Put this in the project's `CLAUDE.md` (or the equivalent instruction file for another agent):

````markdown
## Data checks (Stata, datamap package)

This project uses the Stata package `datamap` (`net install datamap, from("https://raw.githubusercontent.com/tpcopeland/Stata-Tools/main/datamap")`). Do not list, browse, or print rows of the data. Use these commands and read their output.

- Start each Stata session with `dataqa set agent`. Until `dataqa set clear`, `datamap`, `dataprobe`, and `datamvp` withhold small counts, likely identifiers, and exact dates from printed output and written files.
- Before writing code against a dataset, run `datamap, output(map.md)` (several files: `datamap, directory(<folder>) output(map.md)`) and read `map.md`.
- After every step that changes the data, run `dataprobe, diff(prev) snapshot(prev, replace) gatesonly` and read its lines before continuing. Start the chain once with `quietly dataprobe, snapshot(prev)`.
- Before every merge, run `dataprobe, gatesonly keyset(<key> using <file>.dta)`. Do not run `merge` while it reports a type conflict.
- When a result looks wrong, run `dataprobe, brief`.
- Stored results (`r()`) and `snapshot()` frames are not masked: do not print them. `safe` covers printed output and written files only.
````

## Worked Examples

The examples use Stata's built-in `auto` data, data the example creates, and temporary files. Run each example independently unless it says it carries state forward.

### 1. Withhold identifiers and flag placeholders

```stata
clear
set seed 20261110
set obs 400
generate long lopnr = 100000 + _n
generate byte sex = runiform() < .5
label define edul 1 "Primary" 2 "Secondary" 3 "Tertiary" .a "Refused" .b "Not asked"
generate byte edu = ceil(3*runiform())
replace edu = .a in 1/18
replace edu = .b in 19/30
replace edu = . in 31/45
label values edu edul
generate double bmi = 18 + 14*runiform()
replace bmi = 999 in 1/26
generate admit = mdy(1, 1, 2015) + floor(runiform()*700)
format admit %td
generate exit = admit + 100
replace exit = mdy(1, 1, 2070) in 1/7
format exit %td
datamap, exclude(auto) quality placeholders(999) output(person_map.md)
```

`exclude(auto)` withholds every variable `r(suggested_exclude)` would name (here `lopnr`); the document lists its structure and no values. `edu` reads `45 (11.3%): . 15, .a Refused 18, .b Not asked 12` in the Missing column, `admit` and `exit` read `float %td daily`, and the section "Candidates (not applied)" lists `bmi: 999: 26 rows` (declared with `placeholders(999)`) and the seven `exit` values after the run date. Without `quality` no candidates are listed.

### 2. Save the variable-level table

```stata
sysuse auto, clear
datamap, compact output(auto_compact.md) saving(auto_meta, replace csv)
import delimited using auto_meta.csv, clear varnames(1)
list variable storage_type missing unique key in 1/5, noobs
```

`saving()` keeps the 27 columns of 1.10.6 and adds `missing_codes`, `position`, `date_family`, `numeric_n`, `numeric_pct`, `padded_n`, `date_mask`, `is_strl`, `key`, and `candidates` (`missing_codes` and `candidates` are `strL`). `csv` also writes `auto_meta.csv`. In both files the new count columns (`numeric_n`, `numeric_pct`, `padded_n`) are `.s` wherever the document withholds them. The 1.10.6 count columns keep exact values except under `safe`, where `missing` and `missing_pct` are `.s` wherever the document withholds the Missing count; without `safe`, a document that prints `suppressed (<5)` sits beside files that hold the exact count. Even under `safe`, unique counts, minima, maxima, and quartiles are written as computed. `r(metadata)` and `r(metadata_csv)` name the files.

### 3. Write a publishable document

```stata
sysuse auto, clear
datamap, output(auto_dictionary.md) title("Auto data dictionary") subtitle("1978 models") ///
    author("Timothy P Copeland, Karolinska Institutet") version("1.0") docdate("2026-11-10") ///
    notes("Prices are in 1978 US dollars.") changelog("1.0: first release") ///
    columns(variable label type format vallabel missing values)
```

Any document option adds the title block, contents, `## Notes`, `## Change Log`, and a footer with the document version, author, and date; `notes()` and `changelog()` accept inline text or the path of a text file.

### 4. Document a saved dataset without changing the active data

```stata
sysuse auto, clear
quietly datasignature
local before "`r(datasignature)'"
tempfile auto_file
local auto_file "`auto_file'.dta"
save "`auto_file'", replace
datamap, single("`auto_file'") output(auto_from_file.md)
quietly datasignature
assert "`before'" == "`r(datasignature)'"
```

The `single()` route loads the file for processing and restores the caller's in-memory data afterward.

### 5. Document several files and read the Linkage block

```stata
tempfile marker
local dir "`marker'_link"
capture mkdir "`dir'"
clear
set obs 300
generate long lopnr = _n
generate byte sex = mod(_n, 2)
save "`dir'/person.dta", replace
clear
set obs 900
generate str12 lopnr = string(ceil(_n/3))
generate int drug = mod(_n, 7)
save "`dir'/rx.dta", replace
datamap, directory("`dir'") output(linked.md)
```

The Linkage block reads `lopnr | person, rx | person long; rx str12 | person yes; rx no | cannot merge: numeric and string | type conflict: numeric in person; string in rx`: `merge` on that key would stop with r(106). Add `separate` and `outdir()` (the folder must exist) to write `person_map.md` and `rx_map.md` instead; separate documents carry no Linkage block.

### 6. Profile data and enforce expectations

```stata
sysuse auto, clear
dataprobe price mpg weight, detail outliers(3)
dataprobe, expectn(74) isid(make) notmissing(price mpg weight) inrange(mpg 10 50)
```

Gate failures exit with return code 9; add `warn` when violations should be reported without stopping the do-file.

### 7. See what a data step changed

```stata
sysuse auto, clear
quietly dataprobe, snapshot(step)
tostring rep78, replace
replace price = . in 1/10
dataprobe, gatesonly diff(step) snapshot(step, replace)
```

The `DIFF` block prints, for this data:

```
DIFF
  baseline: frame step
  N: current 74, baseline 74, delta 0
  key make: unique before and after
  price: missing 0 -> 10 (+10); distinct 74 -> 64 (-10); mean 6165.26 -> 6266.48
  rep78: type int -> str1; class categorical -> string; missing 5 -> 0 (-5); distinct 5 -> 6 (+1)
```

`diff()` never stops the do-file; it prints one line per variable that moved beyond `tol()` and `no changes` when nothing did. `snapshot(step, replace)` in the same call rolls the baseline forward. `compare(name)` prints the same lines for a frame or a `.dta` baseline and keeps its 1.x role as a gate.

### 8. Preflight a merge and write the gates as code

```stata
sysuse auto, clear
dataprobe, makespec(auto_gates.do, replace) gatesonly
do auto_gates.do

tempfile marker
local dir "`marker'_merge"
capture mkdir "`dir'"
clear
set obs 300
generate long lopnr = _n
save "`dir'/person.dta", replace
clear
set obs 900
generate str12 lopnr = string(ceil(_n/3))
save "`dir'/rx.dta", replace
use "`dir'/person.dta", clear
dataprobe, gatesonly warn keyset(lopnr using "`dir'/rx.dta")
```

`makespec()` with a target ending in `.do` writes the equivalent `dataprobe, gatesonly ...` command, so the gates live in code an agent can read, edit, and diff; the do-file passes on the data it came from and exits 9 on data that breaks a gate. `keyset()` prints a preflight block before its verdict:

```
KEYSET PREFLIGHT: lopnr using rx
  types: lopnr long in memory, str12 in rx
  type conflict (numeric and string): merge would stop with r(106)
```

With compatible types it adds uniqueness on each side, the implied merge type, matched, memory-only, and file-only key counts, the rows `merge` would report, and the non-key variables present on both sides. Under `maskrare` a count that the others would give back prints as `all but <5`. An entry `makespec()` cannot write exactly (text holding a line break, a backtick, `$`, or a comment opener, or a string level with a space) is left out of the do-file with a comment saying so.

### 9. Save a profile and compare a refreshed dataset

```stata
sysuse auto, clear
tempfile baseline violations
local baseline "`baseline'.dta"
local violations "`violations'.dta"
dataprobe, saving("`baseline'", replace)
generate byte readme_added = 1
dataprobe, compare("`baseline'") violations("`violations'", replace) warn
```

`saving()`, `compare()`, `diff()`, `snapshot()`, and `makespec()` take a frame name or a file: a target ending in `.dta` (`.do` for `makespec()`) or holding a `/` or `\` is a file, and anything else is a frame. All targets are validated before any output. A plain dataset used as the baseline gives schema-only lines (N, added, dropped, type); a `snapshot()` frame or a `saving()` profile also gives missing, distinct, and mean lines.

### 10. Inspect missingness patterns and draw a graph

```stata
sysuse auto, clear
datamvp price mpg rep78, percent sort monotone
datamvp price mpg rep78, graph(bar) gname(auto_missing)
graph export auto_missing.png, as(png) replace
```

`datamvp` treats empty strings as missing, returns pattern counts and monotone status, and supports `generate()` or `save()` when the pattern data should be reused.

### 11. Record gate results in a QA ledger

```stata
tempfile ledger
dataqa set maskrare mincell(5) ledger("`ledger'") run(demo)
sysuse auto, clear
dataprobe, gatesonly isid(make) rule("heavy": weight > 1500) bands(expectn(70 80) stat(mean mpg 18 25)) name(auto_cars)
dataqa report
dataqa assert, expect(auto_cars)
dataqa set clear
```

Each gate entry, passed or failed, becomes one ledger row with its kind (invariant, band, or review), masked observation, and expectation. `dataqa assert` exits with return code 9 if any gate in the run failed (or an invariant only warned under bare `warn`), the run has no rows, or a named dataset has no rows; `dataqa report, markdown()` drafts register rows that list the dispositions each kind allows, and `dataqa report, bands` lists every declared band and `stat()` invariant beside its observed value. A `dataprobe` call that exits with any error other than a gate failure leaves a call-error row, so `dataqa assert` cannot pass over a call that never ran. Under `dataqa set ... collect` a failing gate records its rows and returns 0, leaving `dataqa assert` as the single halting point; `dataqa assert, baseline(label)` halts when a dataset of the baseline run has no rows now, unless it is listed in `optional()`; `dataqa set ... baseline()` stores the baseline so `compare` and `assert` need no arguments.

## Demo

<!-- demo-output: this section lists the files `demo/demo_datamap.do` writes; slice 3 owns the links and the figure and may rename them. -->

From a Stata-Tools repository checkout, run the named demo script from the repository root:

```bash
stata-mp -b do datamap/demo/demo_datamap.do
```

The script installs the local `datamap` source plus `logdoc` and `tc_schemes` from the checkout or their public Stata-Tools sources, writes reproducible assets under `datamap/demo/`, and removes its temporary logs at the end. The generated assets are checkout documentation, not files installed by `net install`.

- [Default map transcript](demo/console_datamap_map.md)
- [Compact map transcript](demo/console_datamap_compact.md)
- [Safe map transcript](demo/console_datamap_safe.md)
- [Console QC transcript](demo/console_dataprobe.md)
- [Snapshot and diff transcript](demo/console_dataprobe_diff.md)
- [Missingness-pattern transcript](demo/console_datamvp.md)
- [Clinical Markdown document](demo/datamap_clinical.md)
- [Agent-safe Markdown document](demo/datamap_agent.md)
- [Variable-level metadata table (CSV)](demo/datamap_vars.csv)

![Horizontal bar chart showing the percentage missing for Biomarker A, B, C, and D (variables x1 to x4) in the shipped demo dataset](demo/missingness_bar.png)

## Command Reference

### `datamap`

```stata
datamap [varlist] [, options]
```

See [datamap.sthlp](datamap.sthlp) for the full syntax, classification rules, output layout, privacy limits, removed options, and examples.

### `dataprobe`

```stata
dataprobe [varlist] [if] [in] [, options]
```

See [dataprobe.sthlp](dataprobe.sthlp) for profile fields, gate syntax, reusable `.dta` and `.do` check specifications, snapshots and diffs, comparison artifacts, and return codes.

### `dataqa`

```stata
dataqa set [agent] [options | clear]
dataqa report [using ledger] [, run() markdown() replace bands phase()]
dataqa assert [using ledger] [, run() expect() baseline() baseledger() optional() phase() pending()]
dataqa export [using ledger], saving() [run() replace threshold() phase()]
dataqa compare [using ledger] [, run() baseline() baseledger() ntol() stattol() phase()]
dataqa flow step <name> [, ledger() run() flow() id() label()]
dataqa flow report [, ledger() run() flow() mincell() poolsmall count() export() replace]
dataqa flow clear [, ledger() run() flow() all]
dataqa merge, into() [from() run() replace]
```

See [dataqa.sthlp](dataqa.sthlp) for the session defaults, the register grammar, and the dispositions each kind allows; the ledger columns are listed under `ledger()` in [dataprobe.sthlp](dataprobe.sthlp).

### `datamvp`

```stata
datamvp [varlist] [if] [in] [, options]
```

See [datamvp.sthlp](datamvp.sthlp) for pattern filters, monotone tests, generated indicators, graph options, and saved results.

## Key Options

### `datamap`

| Options | Purpose |
|-------|----------------------|
| `single()`, `directory()`, `filelist()`, `manifest()`, `recursive` | Input routes and nested-directory scanning; a varlist only with memory or `single()`. |
| `output()`, `separate`, `outdir()`, `suffix(_map)`, `append`, `saving()`, `config()` | Output routing (`datamap.md` by default), the metadata table (`saving(name[, replace csv])`), and reusable settings. |
| `title()`, `subtitle()`, `version()`, `author()`, `docdate()`, `notes()`, `changelog()` | Document options; any one adds the title block, contents, notes, change log, and footer. |
| `columns()`, `compact`, `nostats`, `nofreq`, `nolabels`, `maxfreq(25)`, `maxcat(25)`, `mincell(5)`, `uniqcap(1000)` | Table columns, summary detail, and thresholds. |
| `exclude()`, `datesafe`, `dateformat()`, `safe`, `samples()` | Privacy: `exclude(auto)` withholds the likely identifiers; `safe` is the agent-safe preset; `samples()` adds row-level values and is refused under `safe`. |
| `continuous()`, `categorical()`, `date()` | Classification overrides (`date()` is a varlist). |
| `detect()`, `autodetect`, `panelid()`, `survivalvars()` | Structure detection, labelled inferred. |
| `quality`, `quality2(strict)`, `missing(detail/pattern)`, `placeholders()` | Quality flags, candidate placeholder values and dates, and the missingness section. |
| `format()`, `datevars()` | Removed in 2.0.0; parsed only to stop with a pointer (r(198)). |

`exclude(auto)` may be combined with names (`exclude(auto ssn)`). `safe` raises `mincell()` to at least 5 (a larger value wins), turns on `datesafe` and `exclude(auto)`, lists no values for text above `maxcat()` distinct values or holding a digit, names no level held by fewer than `mincell()` rows (`other values: suppressed (<5 each)`), and refuses a typed `samples()`. It does not scan free text: the data label, dataset notes, variable and value labels, and (with `columns()` or `saving()`) variable notes and characteristics print as written, so read them before sharing.

### `dataprobe`

| Options | Purpose |
|-------|----------------------|
| `single()`, `id()`, `exclude()`, `continuous()`, `categorical()`, `date()`, `detail`, `maxfreq(20)`, `rare()`, `outliers(0)`, `mincell(0)`, `maskrare` | Profile variables, distributions, rare cells, and outliers. |
| `nomissing`, `patterns`, `brief`, `safe` | Missingness summaries and pattern analysis; `brief` prints one line per variable; `safe` is the agent-safe preset. |
| `expectn()`, `isid()`, `nodups`, `require()`, `notmissing()`, `inrange()`, `allowed()`, `forbid()`, `regex()`, `notvalues()`, `rule()`, `byrule()`, `stat()`, `binary()`, `events()`, `intervals()`, `keyset()`, `constant()`, `sets()`, `smallcells()` | Invariant gates. |
| `bands()`, `bandwarn`, `coverage()` | Sanity bands kept apart from invariants; `bandwarn` makes only bands warn. |
| `review()`, `heaping()`, `groupstat()`, `complete()`, `jumps()` | Review items that print and never halt (or gate with a threshold). |
| `warn`, `gatesonly`, `onlyflagged`, `show(flagged)`, `minversion()` | Halting behavior, display filters, and a version probe. |
| `snapshot()`, `diff()`, `tol()` | Store a profile in a frame; print what changed against a frame or file; the tolerances (default relative 1e-8 for moments, 0 for counts). |
| `by()`, `byfreq`, `over()`, `checks()`, `makespec()`, `compare()`, `saving()`, `violations()`, `ledger()`, `name()`, `signature`, `config()` | Grouped checks, reusable specs (`.dta`, or `.do` for `makespec()`), comparisons, artifacts, the QA ledger, and settings. |
| `topvalues()` | Disclosure-safe frequency view of a string or categorical variable: levels with at least m rows (and ids), the rest pooled, nothing recoverable by subtraction. |
| `reconcile()` | Row, distinct-id and total conservation against a saved checkpoint, overall or by group, with `expect(eq/le/ge)` and `tol()`. |
| `phase()`, `softcollect` | Tag ledger rows with a phase; record a data or spec error as an ERROR row and continue (`dataqa assert` still fails on it). |

`brief` runs the full profile quietly and prints one line per variable (name, class, type, missing share, distinct count, flag), flagged variables first, the top five levels of a categorical variable (a level held by fewer than the mask is not listed), and `all distinct, maxlen #` for text whose values are all distinct; the stored results are those of the full profile, and `brief` cannot be combined with `gatesonly`, `patterns`, or `byfreq`. `safe` is `maskrare` with `mincell(5)` or more, the likely identifiers excluded, no date printed (a date's p1 and p99 read `[withheld]`), and no levels for text above `maxcat()` distinct values, text holding a digit, or a date-formatted variable; it refuses `makespec()`, `nomaskrare`, and a `by()` or `over()` variable that is an identifier, a date, or text holding a digit.

`maskrare` masks every printed count below the threshold (gate messages, missingness and groupwise blocks, the `patterns` table), withholds percentages and complements that would recover one, and replaces minima and maxima with guarded p1 and p99. `stat()` accepts mean, sd, percentiles, `sum`, `n`, `distinct`, `pmiss`, `ess` (Kish effective sample size), and `ratio num den`, each with an optional `if` per entry. `events()` requires an event at every covariate level, `intervals()` checks overlap, gaps, order, and event placement on its own sort, `keyset()` compares keys with a saved file and prints a merge preflight, `constant()` requires time-fixed values within a key, `byrule()` evaluates a rule under `by byvars (sortvars):` so `_n`, `_N`, and `[_n-1]` count within groups, and `smallcells()` is a publication gate on a results table (no released count or difference such as `n1-e1` in 1 to m-1). `coverage()` takes `endq()` to test the delivery ends on quantiles rather than the raw extremes, and `gap(none)` to declare that no delivery lag was sourced; `groupstat(n mean p99: x, by(g))` prints several statistics in one table, and `by(g) byfreq` adds frequency tables within each group. Gates inside `bands()` are sanity bands: with `bandwarn` they warn while invariants still halt. Under `gatesonly` the profile is skipped and only the gate columns are kept. Gate failures exit with return code 9; a run where every gate passes prints a `PASS:` line naming the dataset and the active masking. A gate entry that names a variable `require()` reports missing is not run (a note says so) and `require()` fails.

### `datamvp`

| Options | Purpose |
|-------|----------------------|
| `minfreq(1)`, `notable`, `skip`, `sort`, `nodrop`, `percent`, `cumulative`, `ascending`, `minmissing()`, `maxmissing()`, `nosummary`, `wide` | Pattern table filters, ordering, and display. |
| `correlate`, `monotone`, `bytable()`, `generate()`, `save()` | Missingness analysis, percent missing by group, and reusable outputs. |
| `mincell()`, `maskrare`, `safe`, `top()` | Small-cell masking, pooling of rare patterns, the agent-safe preset, and a cap on the pattern table. |
| `graph(bar\|patterns\|matrix\|correlation)`, `scheme()`, `title()`, `subtitle()`, `gname()`, `gsaving()`, `nodraw`, `varlabels`, `horizontal`, `vertical`, `top()`, `barcolor()`, `misscolor()`, `obscolor()`, `textlabels`, `colorramp()`, `gby()`, `over()`, `stacked`, `groupgap()`, `legendopts()`, `graphoptions()` | Graph types, styling, grouping, and export. |

Under `mincell()` or `maskrare`, patterns below the threshold are pooled into one final row, so the displayed frequencies still sum to N. `top()` caps the pattern table (at 20 by default under masking) and pools the rest into the same row. `safe` also leaves likely identifiers out of the varlist and refuses an identifier, a date, or text holding a digit as a `bytable()`, `gby()`, `over()`, or `by` variable; `save()` then drops the patterns the table withholds and writes no `cumpct`. The default graph orientation for `graph(bar)` is horizontal. `matrix` graphs automatically sample up to 500 observations when the dataset is larger and accept only the documented `sample(#)` and `sort` suboptions. The command accepts at most 244 variables. `generate()` checks every output name before creating variables and refuses to overwrite existing targets.

## Stored Results

The help files document the complete stored-result contracts. The following tables list the results most useful in a pipeline.

### `datamap`

| Result | Meaning |
|--------|---------|
| `r(nfiles)`, `r(nobs)`, `r(nvars)` | Number of datasets; observations and variables, set only for a run on the data in memory or `single()`. |
| `r(output)`, `r(outputs)`, `r(files)`, `r(mode)`, `r(input_source)` | The document (unset under `separate`), every file written (`;`-separated), the input paths, and the input route. |
| `r(mincell)`, `r(safe)` | Effective small-cell threshold and whether `safe` applied. |
| `r(n_categorical)`, `r(n_continuous)`, `r(n_date)`, `r(n_string)` | Counts by classified variable type. |
| `r(n_excluded)`, `r(n_suggested_exclude)`, `r(excluded_vars)`, `r(suggested_exclude)` | Exclusions (including `exclude(auto)`) and identifier-like suggestions. |
| `r(categorical_vars)`, `r(continuous_vars)`, `r(date_vars)`, `r(string_vars)` | Classified variable lists. |
| `r(metadata)`, `r(metadata_csv)` | Saved metadata paths when `saving()` and `saving(, csv)` are used. |

### `dataprobe`

| Result | Meaning |
|--------|---------|
| `r(N)`, `r(complete_cases)`, `r(complete_pct)` | Profile denominator and complete-case summary. |
| `r(n_checks)`, `r(n_passed)`, `r(n_failed)`, `r(n_violations)`, `r(n_errors)`, `r(n_warnings)`, `r(n_reviews)` | Gate, violation, warning, and review counts. |
| `r(violations)`, `r(failed_checks)`, `r(checks_run)` | Families of failed entries and of the gates that ran. |
| `r(version)`, `r(dataset)`, `r(masked)`, `r(safe)`, `r(ledger)`, `r(ledger_seq)` | Installed version, dataset name, masking, the safe preset, and ledger position. |
| `r(singlelevel_vars)`, `r(n_singlelevel)` | Variables with exactly one observed nonmissing value (not set on the `gatesonly` fast path). |
| `r(compare_added)`, `r(compare_dropped)`, `r(compare_type_changed)`, `r(compare_class_changed)`, `r(compare_changed)` | Schema comparison counts. |
| `r(diff_added)`, `r(diff_dropped)`, `r(diff_type_changed)`, `r(diff_changed)`, `r(diff_n_lines)`, `r(diff_n_delta)`, `r(diff_base_N)`, `r(diff_schema_only)` | `diff()` and `compare()` counts: variables added, dropped, retyped, and changed; lines printed; the N change and baseline N; 1 when the baseline held only a schema. |
| `r(diff_key)`, `r(diff_key_before)`, `r(diff_key_after)`, `r(diff_key_surplus)` | The key `diff()` used, its uniqueness before and after, and the rows beyond one per key when it stopped being unique. |
| `r(diff_changed_vars)`, `r(diff_added_vars)`, `r(diff_dropped_vars)`, `r(diff_stat_changed_vars)`, `r(diff_unique_changed_vars)`, `r(diff_missing_changed_vars)`, `r(diff_baseline)`, `r(diff_tol)`, `r(diff_ctol)` | Variable lists by kind of change, the baseline, and the tolerances. |
| `r(snapshot)`, `r(snapshot_key)` | The frame `snapshot()` wrote and the key it recorded. |
| `r(keyset_only_master)`, `r(keyset_only_using)`, `r(keyset_matched)`, `r(keyset_merge)` | `keyset()` key counts and the implied merge type. |

### `dataqa`

| Result | Meaning |
|--------|---------|
| `r(defaults)` | `dataqa set`: the session-default option string. |
| `r(N)`, `r(n_datasets)`, `r(n_failed)`, `r(n_warned)`, `r(ledger)`, `r(run)` | `dataqa report`: rows read, datasets, failed and warned rows, and the ledger and run read; `r(markdown)` and `r(n_rows)` with `markdown()`; `r(n_bands)` with `bands`. |
| `r(N)`, `r(n_failed)`, `r(n_errors)`, `r(missing)`, `r(run)` | `dataqa assert`: rows, halting rows, call-error rows, and expected datasets without rows, set also when it halts with r(9); with `baseline()`, `r(baseline)`, `r(n_missing_base)`, `r(missing_base)`, `r(n_optional_absent)`, and `r(optional_absent)`. |
| `r(N)`, `r(n_scope_dropped)`, `r(saving)` | `dataqa export`: rows written, scope expressions blanked, and the release copy. |
| `r(n_flags)`, `r(baseline)`, `r(compared)` | `dataqa compare`: items to review, the baseline run, and whether baseline rows were compared (1) or none were found (0). |

### `datamvp`

| Result | Meaning |
|--------|---------|
| `r(N)`, `r(N_complete)`, `r(N_incomplete)`, `r(N_patterns)` | Observation, completeness, and pattern counts. |
| `r(N_vars)`, `r(max_miss)`, `r(mean_miss)`, `r(N_mv_total)` | Variable and missingness summaries. |
| `r(N_monotone)`, `r(pct_monotone)`, `r(monotone_status)` | Monotone-missingness results when `monotone` is requested. |
| `r(corr_miss)` | Missingness correlation matrix when `correlate` or a correlation graph is requested. |
| `r(N_patterns_pooled)`, `r(mincell)`, `r(masked)`, `r(miss_by)` | Pooled patterns, mask threshold, masking flag, and the `bytable()` matrix. |

## Assumptions and Limits

- `datamap` uses aggregate summaries by default; `samples()` is an explicit row-level export option and is refused under `safe`.
- `mincell()` suppresses categorical and binary frequency cells below the threshold, and `uniqcap()` reports a lower-bound count when the distinct-value cap is exceeded.
- `datamap` in-memory failures are not rolled back after partial processing; use file-based input or a copy when failure isolation is required.
- `outdir()` must name an existing folder for `separate` output, and `checks()` and file-based `violations()` routes use Stata datasets rather than text specifications.
- `dataprobe` treats `warn` as a non-halting gate mode for every gate and `bandwarn` as one for sanity bands only; without them, failed expectations exit with return code 9.
- Stored results are never masked; only printed output and written files are. The working `dataqa` ledger and `datamvp` `save()` files hold small cells and belong with the data; `dataqa export` writes the copy that may leave the server and refuses one that shows a small cell.
- `safe` covers printed output and written files only. `r()`, `snapshot()` frames, and `generate()` variables are not masked. Cross-output differencing is out of scope: `datamap` and `dataprobe` choose different complementary cells, so reading both outputs together can give back a rare count. Identifiers are recognised by variable name only, so an identifier under another name (such as `pnr`) is not excluded. Integer dates such as 20200115 with no date format are not recognised as dates and print as numbers. `saving()` under `safe` masks the missing counts only; the median, quartiles, and range print as computed. No sample rows are written under `safe`, and `datesafe` (which `safe` turns on) withholds the listed values of text that contains a digit.
- The placeholder candidates under `quality` are heuristic. Placeholder dates and values after the run date are listed as candidates and never applied; a numeric placeholder is listed only when you declare it with `placeholders()`.
- A `dataprobe` baseline that is a plain dataset (not a `snapshot()` frame or a `saving()` profile) supports only schema lines in `diff()` and `compare()`. For a `saving()` baseline the key before the step is "unknown" when it has more than 1,000 distinct values, because the profile caps distinct counts at `max(1000, maxcat())`; only `snapshot()` records the key.
- `diff()` and `keyset()` counts follow `maskrare` (a count below the mask prints as `<m` or `all but <m`); `mincell()` alone does not mask them. Under the mask a range change never prints values, and the mean of a categorical variable or of one with two or three distinct values prints only as `mean changed`, because it is a share that gives a count back.
- `r(masked)` after `quietly dataprobe, maskrare` equals its value on the printing call.
- A gate entry on a variable that `require()` reports missing is not run; the call notes it and `require()` fails (return code 9) instead of stopping with r(111).
- `datamvp` is limited to 244 analyzed variables, and generated indicator names are shortened and disambiguated to stay within Stata's name limit; reserved-name or existing-target collisions stop with an error before any output variable is created.

## References

`datamvp` is a fork of Jeroen Weesie's `mvpatterns` (STB-61: dm91); attribution and implementation notes are in [datamvp.sthlp](datamvp.sthlp).

`dataprobe`'s `stat(ess ...)` is the Kish effective sample size, (sum w)^2 / sum w^2: Kish, L. 1965. *Survey Sampling*. New York: Wiley.

## QA

QA suites and how to run them are documented in [`qa/README.md`](qa/README.md).

## Version History

### 2.1.5 (2026-12-17)

- An option that asks for a check now stops with `r(198)` when it is typed with empty parentheses, usually an unset macro; leaving the option out works as before. `dataprobe x, isid(`v')` with `v` unset used to report that every gate passed. This covers the `dataprobe` gate, band and review options (`isid()`, `require()`, `notmissing()`, `inrange()`, `allowed()`, `forbid()`, `regex()`, `notvalues()`, `rule()`, `byrule()`, `stat()`, `binary()`, `events()`, `intervals()`, `keyset()`, `reconcile()`, `constant()`, `sets()`, `smallcells()`, `bands()`, `coverage()`, `review()`, `heaping()`, `groupstat()`, `complete()`, `jumps()`), `by()`, `over()`, `checks()`, `compare()` and `diff()`; `reconcile()` `ids()`, `sum()` and `by()`; `intervals()` `event()`; `sets()` `index()`; `smallcells()` `id()`, `by()` and `margins()`; each entry of `bands()`; `dataqa assert` and `dataqa compare` `baseline()` and `baseledger()`, and `dataqa assert` `expect()`; `dataprobe` `config()` and `single()`; and `datamap` `placeholders()`, `detect()`, `quality()`, `config()`, `single()`, `directory()`, `filelist()` and `manifest()`. An empty `baseledger()` used to compare against the current ledger, an empty `config()` left the file's `exclude` list unapplied, and an empty input option documented the data in memory instead. Options whose omission has a documented meaning, such as `id()`, `exclude()` and `topvalues()` `id()`, are unchanged.
- A `config()` file line that gives a numeric key (`maxcat`, `maxfreq`, `mincell`, `rare`, `outliers`, `uniqcap`, `samples`), or `datamap`'s `detect`, no value now stops with `r(198)`, unless the command line sets that option. A blank `rare` or `outliers` line used to turn the flag off.

### 2.1.4 (2026-12-16)

- A numeric bound typed with empty parentheses, usually an unset macro, now stops with `r(198)`; leaving the option out still gives its default. `dataprobe g, maskrare mincell(`m')` with `m` unset masked at the default of 5 instead of the intended threshold, and an empty gate bound dropped the gate. This covers `dataprobe` `maxcat()`, `maxfreq()`, `rare()`, `mincell()`, `outliers()`, `expectn()` and `tol()`; `keyset()` `maxlag()`, `maxnone()`, `maxmulti()`, `maxties()` and `maxstale()`; `complete()` `min()`; `groupstat()` `min()` and `band()`; `heaping()` `max()`; `coverage()` `dropoff()` and `endq()`; and `mincell()` in `dataqa set` and `dataqa flow report`.

### 2.1.3 (2026-12-16)

- All four commands check for output paths that reach an input or a working file through a linked directory or filename.
- `datamap` applies small-cell suppression even when every observation has the same missing code or all values are present. The dataset total stays visible. Missing percentages use the same rounding in Markdown and metadata, and a low distinct-value cap no longer hides the mean and standard deviation of a variable with four or more distinct values.
- `dataprobe` distinguishes gate inputs, grouping, thresholds and reference files in the ledger. It rejects empty version requirements and invalid limits, flags matched sets with missing index dates, and refuses embedded double quotes that could redirect a file read or write.
- `dataqa` preserves the latest full-data result after a subset rerun, checks call order in worker shards, keeps flow labels intact after `compress` and limits release copies to ledger fields. Exported signatures respect the original masking threshold even when the release threshold is lower.
- `datamvp` counts overlapping variable selections once, breaks frequency ties consistently in tables and graphs, and reports masking in notes and graphs through `r(masked)`.

### 2.1.2 (2026-12-15)

- `datamap` protects the dataset in memory from accidental replacement, keeps long Unicode names distinct, and applies date and small-cell protection to text profiles, samples and quality checks. Placeholder codes that coincide at storage precision count once.
- `dataprobe` handles singleton groups with missing values, preserves precision at gate boundaries and in comparisons, and protects source and working files. Changing a threshold or grouping no longer lets a passing rerun clear an earlier failure.
- `dataqa` preserves caller objects, flags changes from zero and gates absent from the current run, checks ledger and flow fields, and protects working files when exporting or merging. Gate names containing tabs stay distinct.
- `datamvp` strips source metadata from safe exports, keeps pattern plots aligned with filtering and masking, and rejects grouped writes that could leave partial or overwritten results. Graphs and pattern files cannot replace each other, the input dataset or active working files.

### 2.1.1 (2026-11-30)

Fixes from two reviews of 2.1.0. Most calls that worked before produce the same output. The lines below describe the calls that changed. Code installed between 17 and 30 November 2026 also reported itself as 2.1.0. It already carried the first group of fixes below.

Hardening shipped on 17 November 2026:

- `$name` and backtick text in `config()` values and `filelist()` names is taken literally and refused by the path guard, never macro-expanded.
- `detect(panel)` withholds the rows-without-identifier count and rows per unit under `mincell()`, matching the Variables table. `detect(survival)` ranges respect `datesafe`.
- `dataprobe` changes: `groupstat(ess)` and `stat(ess)` refuse a negative weight with r(459), and `violations()` suboptions are strict. Under `safe`, likely identifiers are left out of gates and refused in `topvalues()`, and date extremes in `inrange()` are withheld. Under the mask, `reconcile()` failing-group counts are masked. A `.dta` name is read as given, never as `.dta.dta`.
- `datamvp` skips correlations on one observation, and `graph(correlation)` exits r(2001) there.
- `dataprobe` and `dataqa export` take `$` and backticks in `smallcells()`, `stat()`, `events()` and `allowed()`/`forbid()`/`notvalues()`/`regex()` text literally. `datamvp` handles quote-hostile `bytable()` labels and `graph(patterns) gby()` with user variables named like its scratch variables.

Files and outputs:

- `datamap`: a report could overwrite the dataset it documents. `output(source.dta)` replaced the dataset with Markdown at rc 0. An `output()`, separate report or `saving()` file that names an input dataset, or the `manifest()` or `config()` file, now stops with r(198) before anything is written, and the message names the option that produced the destination.
- `datamap`: `output()`, the separate reports, the `saving()` file and its csv were never checked against each other, so `output(tables.csv) saving(tables, csv)` kept only the metadata. They are now checked as one set. Spellings of one file (`sub/../a.dta`, an absolute path, `./`, `//`) are compared as resolved paths, case-insensitively on Windows and macOS. Two that name one file stop with r(198).
- `datamap`: a failed `separate` run could leave earlier reports replaced. A read-only second report gave r(608) after the first had been overwritten. An existing destination that cannot be replaced now stops with r(608) before any dataset is read. All outputs, the `saving()` file and csv included, are copied together. Earlier copies, and the one whose copy failed, are put back if a later copy fails.
- `datamap`: `saving("x,y.dta", replace)` cut the name at the quoted comma. A quoted `saving()` filename may now hold commas and spaces.
- `datamap`: `directory()` and `recursive` skipped `.Dta` and other mixed-case extensions on case-sensitive file systems. Every letter case of `.dta` is now found.
- `dataprobe`: `saving()`, `snapshot()` or `makespec()` could overwrite `violations()` when both named one frame, or one file spelled the same or differently (`./a.dta` and `a.dta`, `./a` and `a.dta`). The call now stops with r(198) before writing either.
- `dataqa set ... replace` deleted the run's ledger rows before it checked the flow file. An invalid flow file then failed with r(610) and the prior run was lost. Both files are now checked first, and the ledger is restored if the flow file cannot be written. `dataqa flow` and `set, replace` no longer fail with r(3203)/r(3301) on a flow file of exactly one row.

Disclosure control:

- `datamap, safe` (and `datesafe`): a date-formatted survey weight printed its exact range and mean as day numbers in Structure (`detect(survey)` or `autodetect`). The Structure line now reads `range and mean withheld (datesafe)`. Without `datesafe`, the range prints in the date format and the mean is omitted.
- `datamap, safe quality`: a placeholder candidate in a cell below `mincell()` was named (`97: suppressed (<5)`) in the Candidates section and the `saving()` candidates column, revealing which declared code occurs. It is now left out, just as the Values cell pools such levels.
- `datamvp, safe` under `by:`: a call on an identifier, date or digit-holding group variable printed the first group heading (e.g. `-> day = 12mar2019`) before refusing with r(198). The check now runs before any heading, including when `safe` comes from `dataqa set agent` or is combined with `nomaskrare`.
- `datamvp, safe save()` wrote patterns that the `top()` cut (or the default 20-pattern cut) had pooled out of the displayed table. The file now holds exactly the patterns the table names. The help now separates plain `maskrare`/`mincell()`, where `save()` holds every pattern, from `safe`.

Other:

- `datamap, samples()` printed extended missing values `.a`-`.z` as `.` in sample rows. They now print as stored.
- `dataqa compare` returns `r(compared)`: 1 when baseline rows were compared, 0 when there was no baseline or it had no rows. The new `strict` option turns a missing baseline into r(198) and an empty one into r(2000). Without `strict`, a missing baseline still gives a note and rc 0.

### 2.1.0 (2026-11-16)

Every new option is opt-in; calls that do not use one print, return and record what 2.0.0 did, except where noted below (the `inrange()` message, labels holding `$` or a backtick, and Markdown notes that start with a block marker). The ledger gains a `phase` column (a 2.0.0 ledger without it loads unchanged).

Speed:

- `dataprobe ..., by()` evaluates every gate in one pass over the groups instead of rescanning the data once per group: at 1M rows and 300 groups one gate went from 13 s to 1.2 s and three gates from 36 s to 1.6 s, with identical output.
- `dataqa report`, `assert`, `compare` and `export` read the ledger in Mata (`compare` on a 20,000-row ledger: 1.9 s to 0.6 s), and `coverage()` tallies years in one pass.

Disclosure control (rules from Hundepool et al. 2026 where the handbook states them; datamap's own conservative rules are documented as such in the help):

- `topvalues()`: a frequency view that never prints a level below the threshold and withholds the pool, k and totals whenever one could be recovered by subtraction. Use it in place of `tabulate` or `levelsof` on sensitive variables.
- `smallcells()` entries take `id()` (the threshold applies to distinct persons as well as rows), `by()` strata, and `margins`, an audit that fails when a small cell could be recovered from a margin (single small cell, two singletons, small sum, pinned or narrowed ranges).
- `stat()` on an expression gets the same `by()` complementary suppression as a variable, and a `groupstat()` or `stat()` sum (or pmiss) is withheld where, beside a printed mean (or n), it would give back a withheld count (also true of 2.0.0 output).

New checks:

- `coverage()`: `sides` (counts before and after the window, never a date), `dropoff(#)` (tail years below #% of the prior-years median), and `unit(year|yyyymmdd)` for integer years and YYYYMMDD numbers without changing the display format.
- `inrange()` reports how many values fall below and above the range (`r(inrange_n_below)`, `r(inrange_n_above)`); the failure line and the ledger `message` now end in `(N below, M above)` for every `inrange()` failure, under the same masking as the total (the ledger `observed` column is unchanged).
- `groupstat()` takes several variables and any number of statistics; `stat()` takes a parenthesised expression (`stat(mean (dx == 1) 0.1 0.3)`, the share among rows where the operands are known); `byrule()` takes group aggregates such as `total(w) == 1` and `spread(x) <= tol`.
- `keyset()` takes `asof()` and `window()` (rows with no, one or several matching file rows, as-of ties, `maxlag()` staleness, and the pairs a `joinby` would create, without running it) and fails a strL key the way it fails a type conflict; `reconcile()` checks row, id and total conservation against a checkpoint.

QA ledger:

- `phase()` on `dataqa set` and on a `dataprobe` call; `phase()` filters on `report`, `assert`, `compare` and `export`; `pending()` on `assert` reports gates of a later phase as pending instead of failing.
- `dataqa flow`: a cohort attrition tracker that checks rows and ids never increase, masks small steps, and with `poolsmall` merges small exclusions so no count can be recovered by differencing. The flow file beside the ledger holds exact counts for the report to work from; do not share it.
- Parallel workers: `dataqa set, worker()` writes each worker's rows to its own shard, and `dataqa merge` folds the shards into the ledger; a failure on one worker is never hidden by a pass on another. Until the shards in the ledger's folder are merged, `dataqa assert` fails, `report` warns and `export` refuses (shards written elsewhere with `sharddir()` are merged with `dataqa merge, from()`).
- `dataprobe ..., softcollect` records a data or spec error (missing variable, empty sample, bad gate spec) as an ERROR row and continues; `dataqa assert` still fails on it. Error rows carry the call's own `phase()` and go to the worker's shard.

Fixes:

- `dataqa compare` no longer fails on a gate label holding a quotation mark; labels, groups, expected values and run names holding `"`, `'`, `$`, a backtick or braces print and export literally in every `dataqa` subcommand.
- `rule()`, `review()` and `byrule()` expressions holding `$` or a backtick are evaluated literally (they were silently macro-expanded, which could turn a failing rule into a pass). A `rule()`, `review()` or `byrule()` label holding `$` or a backtick is now refused with r(198) instead of being expanded. `name()` and a data file name holding macro characters reach the ledger intact.
- `datamap` Markdown: table pipes, reference-style link definitions and leading block markers in labels, notes and titles are escaped, so a label can no longer break a table or form a link. A note starting with `#`, `>`, `-` and similar now carries a backslash before the marker (it renders the same).
- `groupstat()` with an explicit `min()` below the mask names a listed group of 1 to m-1 rows by its number (`group 3`), never by its value, which is a rare level (2.0.0 printed the value with the cells masked).
- The Hundepool et al. citation is corrected from 2025 to 2026 (the second edition is dated June 2026).

### 2.0.0 (2026-11-10)

Breaking changes (see [Migrating from 1.x](#migrating-from-1x) for each old call and its replacement):

- Removed `datadict`: one command, `datamap`, writes the document. `datadict.ado` and `datadict.sthlp` are deleted with no stub; the command is unrecognized after a clean install. Upgrade with `ado uninstall datamap` first, because an in-place `net install, replace` leaves a runnable stale `datadict` in PLUS.
- Markdown is the only file format. The text layout and `format(json)` are removed (`format()` stops with r(198) and points to `saving()`), as are `noguidance`, `datevars()`, `datasignature`, and the bare `missing`, `stats`, and `detail` options. The document date is `docdate()`; `date()` is the classifier's varlist. `separate` defaults to the suffix `_map`; `datamap` writes `datamap.md`.
- Categorical shares divide by N including missing in every command, so levels and missing codes sum to 100%.
- Returns: `r(format)`, `r(nobs_total)`, and `r(nvars_total)` are gone, `r(output)` is unset under `separate` (`r(outputs)` lists the files), and `r(nobs)` and `r(nvars)` are set only for a run on the data in memory or `single()` (a `filelist()` naming one file leaves them unset). `config()` stops on the keys `format` and `missing = yes|no`; the `datevars` key sets `date()`. `saving()` stops on an unknown suboption.
- `dataprobe`: targets of `saving()`, `compare()`, `diff()`, `snapshot()`, and `makespec()` are validated before any output (r(603) for a missing folder, r(110) or r(602) for an existing target without `replace`, r(198) for `compare()` or `diff()` naming the current frame); a `keyset()` type conflict is a failed entry rather than an error; `compare()` prints one line per changed variable and `no changes` in place of the 1.x aggregate lines; a gate entry on a variable that `require()` reports missing is skipped with a note.

New in `datamap`:

- Collect once, render once: the document and `saving()` read the same frames. The document is a dense per-dataset section (header, Variables table, flags) with no repeated blocks, guidance prose, or per-variable privacy notes.
- State header: source file and whether it changed, sort order, declared `xtset`, `tsset`, `stset`, `svyset`, and `mi` settings, and dataset notes. Structure found by `detect()` is labelled inferred.
- Type column with the storage type and date family (`long`, `str12`, `strL`, `double %td daily`, `double %tc datetime`), `columns()` fields `unique` and `position`, and `compact` as the preset `variable type label missing unique`.
- Missing cell with the count of every extended-missing code (`276 (9.2%): . 51, .a Refused 145, .b Not asked 80`), masked with the table's other cells.
- String profile: the share that `real()` reads as numeric, the top non-numeric tokens, values with leading or trailing blanks, a date-mask guess (`YMD`, `DMY`, `MDY`, when at least 95% parse), and the `strL` flag.
- `exclude(auto)` withholds the variables `r(suggested_exclude)` names; names may stand beside `auto`.
- `quality` lists placeholder candidates (heuristic; never applied) and `placeholders(numlist)` declares numeric ones.
- A Linkage block for two or more datasets in one document: shared names, storage type per file, uniqueness, the implied merge type, and flags for a numeric-versus-string conflict and for value labels with the same name and different definitions.
- `saving(, csv)` writes a delimited copy and `r(metadata_csv)` names it; `saving()` keeps the 27 columns of 1.10.6 and adds `missing_codes`, `position`, `date_family`, `numeric_n`, `numeric_pct`, `padded_n`, `date_mask`, `is_strl`, `key`, and `candidates`.
- `safe`: `mincell(5)` or more, `datesafe`, `exclude(auto)`, and no listed values for text above `maxcat()` distinct values or holding a digit; `samples()` is refused. `r(safe)` reports it.

New in the other commands:

- `dataprobe, snapshot()`, `diff()`, and `tol()`: store a profile in a frame and print the N change, key uniqueness before and after, and one line per added, dropped, retyped, or moved variable (`r(diff_*)`, `r(snapshot)`, `r(snapshot_key)`). `compare()` and `saving()` take a frame name or a file.
- `dataprobe, brief`: one line per variable, flagged first, the top five levels of a categorical variable, and `all distinct, maxlen #` for identifier-like text.
- `dataprobe, keyset()` prints a merge preflight (key types, uniqueness on each side, implied merge type, matched and unmatched key counts, shared non-key names) before its verdict; the preflight counts are masked against the totals they add up to under `maskrare`.
- `dataprobe, makespec(file.do)` writes the equivalent `dataprobe, gatesonly ...` command as a do-file; entries it cannot write exactly are left out with a comment.
- `dataprobe, safe`, `datamvp, safe`, and `dataqa set agent`: the agent-safe preset for printed output and written files (stored results are not masked).

Fixes:

- `dataprobe, maskrare byfreq by()` with groups smaller than the mask no longer runs for minutes on a many-level text variable.
- `r(masked)` under `quietly` equals its value on the printing call.
- The Linkage block names a file listed twice, and two files with the same stem, truthfully.

### 1.10.6 (2026-10-21)

- Fix: `dataprobe, by() maskrare` no longer hangs on outputs with many small groups and linked counts (a 3,000-row profile in 40 groups with `byfreq` and gates ran past 12 minutes in 1.10.5; `auto` `by(foreign) byfreq` past 10). The check that protects linked counts has one budget per call, shared by its repeats and by its linear programs; when the budget runs out before every count is shown safe, every group is pooled, a note says so, and `r(linkaudit_capped)` is 1. Output within the budget is unchanged, and the budget counts work, not time, so the same data and call always give the same output. Change: a few slow outputs that 1.10.5 finished now fall back to the pooled output (`nlsw88` `by(race) byfreq`: 198 s with groups in 1.10.5, 62 s pooled in 1.10.6).
- Fix: `datamap` and `datadict` with `directory()` refuse a file whose name holds `$`, a backtick, or a double quote, naming it, before writing anything (1.10.5 read `a$b.dta` as `a.dta` and stopped with r(601)); under `recursive` a subdirectory with such a name is refused the same way.
- Fix: `dataprobe, by() maskrare byfreq` no longer stops with r(3301) when a group's frequency table has one nonempty level that is withheld.
- Fix: `review()` counts printed per `by()` group under `maskrare` are protected with the other linked counts when the condition's total prints elsewhere (its rows are one level of a profiled variable's frequency table, or a profiled variable's missing rows): two groups printing <5 beside a level count of 8 were each 4. Such a condition's line prints 0 or [suppressed] in a pooled group, as the other gates do; a condition whose total prints nowhere is shown as in 1.10.5.
- Fix: `datadict` prints values from 1e6 to below 1e15 with every digit (`10,032,845`, not `1.00e+07`), and larger ones in `%21.0g`.
- Fix: when a rerun on `(modified)` data leaves both its row and a full-data row of the same gate standing, `dataqa compare` reads the row with the worst status (then the unmodified row), so it flags a failure that `report` and `assert` count; it used the later row.
- Faster, same output (one core, measured against 1.10.5): `dataprobe` builds each `byfreq` variable's group tables from one table, reuses the CONTINUOUS block's summaries under `maskrare`, and does less work per step of the linked-count check (`byfreq` profiles 2-4x faster); `datadict` builds only the columns it prints or saves (default columns 1.6x on 100,000 x 100, 6.6x on 1,000,000 x 20); `datamap ... saving()` writes its metadata from the report pass instead of a second pass (about 2x); `datamvp` computes missing counts, patterns, the monotone test, `bytable()` cells, and `graph(bar)` `gby()`/`over()` cells in one pass (1.8-4x); `dataqa report` counts every dataset in one pass (4-5x with `markdown()`, 10x without, on a 98,000-row ledger); distinct counts of variables with few levels use one `tabulate`.

### 1.10.5 (2026-10-21)

- Fix: under `maskrare` with `by()`, a count withheld in one block can no longer be recalculated from the others in the same output. The counts a profile prints per group (missing counts, complete cases, MissVars, `byfreq` cells, the per-group gate counts of `notmissing()`, `complete()`, `stat()` n/pmiss/0-1 sum, `binary()`, `inrange()` on a profiled date, `allowed()`/`forbid()`/`notvalues()`, and the `groupstat()` n and 0/1 sum cells with the call's `by()`) are checked together against every relation among them and the totals printed elsewhere (a count from 1 to m-1 must keep two possible values); a group whose count would be pinned joins the pooled groups. In 1.10.4 a variable missing 48 of 50 rows in group 1 and never in groups 2 and 3 gave back group 1's 2 nonmissing rows (MISSINGNESS 48 beside MissVars 0), and two groups printing <5 beside a total of 8 were each 4.
- Change: a pooled group's linked gate count prints `[suppressed]` whenever it is nonzero (no longer `<5`), and `groupstat()` with the call's `by()` pools the groups the profile pools.
- Fix: without the mask, a failing `stat()` mean or percentile of a date that its date does not show exactly (a fraction of a day, milliseconds under a `%tc` format that shows seconds) prints at full precision beside the date (`874.5125 (24may1962)`), as do a failing `inrange()`'s minimum and maximum on a date and the date tested by a failing `coverage()` early_start or late_end; a `%tc` value prints all 13 digits, in `groupstat()` band failures too, which now add the number only when the date is not exact. Under the mask they stay at month precision.
- Docs: `dataprobe` help states the by() masking guarantee, its relations, and what it does not cover.

### 1.10.4 (2026-10-21)

- Fix: under `maskrare` with `by()`, a group printed "all but <m" beside a group printed exactly no longer gives its small count back as the total minus the exact count (MISSINGNESS 58 minus a group's 10 was 48, the masked group's 50 rows minus 2); every per-group count with a total printed elsewhere is tested on its complement as well, in the GROUPWISE blocks and the per-group gates.
- Fix: `groupstat(n)` cells are tested against the call's N when only a `review()` or `complete()` item prints it, and against the cells' own total over the entry's `if` rows, so a printed scope count minus the shown cells no longer gives back a pooled-away group; a 0/1 `sum` column follows the same test in profile mode.
- Fix: `datamap` and `datadict` withhold the mean, SD, and skewness of a `continuous()` variable with three distinct values under `mincell()`, as for two (mean and SD with N gave back each value's count), in text, JSON, `saving()`, and the `stats` column.
- Fix: `dataqa` again lets a file fixed on disk, reloaded, and rerun supersede its earlier failure (1.10.3 required the same `n_scope`); only a rerun on `(modified)` data cannot supersede a row of the unmodified data.
- Fix: every `groupstat()` cell fits its column: a withheld pooled `sd` reads `[suppr.]`, and a long date format or a `%tc` value prints as a `%td` date; a small cell keeps `<m` rather than `[suppr.]`, which stands only for an exact count of the mask or more.
- Fix: an unmasked `groupstat()` band failure on a date prints the value beside the date (`1865.5 (08feb1965)`), so a value just outside the band cannot read as the bound; under the mask it stays at month precision.
- Docs: `datamap` help describes what `compact` writes and leaves out.

### 1.10.3 (2026-10-20)

- Fix: distinct counts on data with more than 50,000 rows skipped rows 50,001-200,000, so `datamap` and `datadict` could report a variable as constant (Unique 1) or misclassify it; every row is now read.
- Fix: `datamap` and `datadict` documenting the data in memory no longer reset `c(changed)` or point `c(filename)` at a temporary file (a later `use` without `clear` silently discarded unsaved edits); they no longer write a full copy of the data either. Zero-observation data in memory are documented instead of refused.
- Fix: `dataprobe` `groupstat()` leaves rows with a missing group out of the pooled value, so the pool matches its groups; a masked `groupstat()` table now sets `r(masked)` and the ledger's `obs_masked`.
- Fix: under `maskrare`, `stat()` and `groupstat()` withhold `sd`, `ess`, and `ratio` when they would give back a small count (the `ess` of a 0/1 weight is its number of ones), and KEY STRUCTURE withholds a median held by few keys.
- Fix: `datamap, detect(binary)` never lists a date variable, and a date forced into `categorical()` gets no frequency table under `datesafe`; `saving()` leaves categorical summaries missing while `mincell()` is above 0 and continuous and categorical summaries missing under `nostats`.
- Fix: a `continuous()`, `categorical()`, `date()`, or `datevars()` name matching no variable is r(111) instead of being ignored (one bad name had also disabled every wildcard in the list), and a string variable in `continuous()` or `date()` is r(109).
- Fix: `dataprobe` refuses `expectn()` with reversed bounds and a range bound that refers to a variable inside an expression (`ub*1` read the first observation); a missing `stat()` lower bound is reported as missing; `allowed()`, `forbid()`, and `notvalues()` match a value holding a double quote.
- Fix: a variable named `nomask` no longer switches a session's `maskrare` off in `datamvp` and `dataprobe`.
- Fix: `datadict` prints dataset labels in file modes, survives notes holding a backtick or `"'`, calls a variable a "Unique identifier" or "Year of observation" only when its values agree, no longer prints `3=3` for an unlabelled value, writes "No observations" for an empty file, and writes `IQR=-224 to -73.50` rather than `IQR=-224--73.50`.
- Fix: `datamvp` string `gby()`/`over()` levels holding a quote or backtick keep every group, a label holding `"'` prints, `generate()` names and truncated text stay valid UTF-8, `wide` prints patterns wider than the line in full, and notes say when `gby()`/`over()` drop rows or when no missing values leave requested outputs unproduced.
- Fix: `datamap` keeps the previous output when a later dataset fails, refuses `append` with `separate` and `recursive` without `directory()`, finds `.DTA` files, stops a symbolic-link loop, prints `%tc`/`%tC` dates with `dateformat(%d...)`, reports panel structure from `panelid()` alone, checks `single()` paths, and keeps long dataset names in `saving()`.
- Fix: `datamap` VALUE LABEL DEFINITIONS lists the values each label defines (with `.a`-style codes) instead of every data value, which printed exact dates under `datesafe` and unique values past `maxfreq()` and `mincell()`.
- Fix: under `datesafe`, a date-formatted variable forced into `continuous()` prints no mean, quantiles, or range in text, JSON, or `saving()`, and `samples()` suppresses every date-formatted variable.
- Fix: while `mincell()` is above 0, `datamap` and `datadict` withhold the mean and SD of a two-valued variable forced into `continuous()` and the mean of a categorical survey weight; `datadict, saving()` leaves categorical summaries missing, as `datamap` does.
- Fix: `datamap` writes the Sort Order (text and JSON), keeps a failing dataset's previous output under `separate`, records each dataset's own `_map` file in `saving()` under `separate`, and writes `samples()`, `quality`, and `detect(binary)` under `compact`.
- Fix: `datadict` replaces its dictionary only when every dataset was documented; `config()` `missing = no` leaves the Missing column off; a manifest or config file with a byte-order mark is read; a repeated varlist name is documented once; `Filename` keeps the file's own extension; a categorical date follows `dateformat()`; labelled extended missing codes are listed; non-ASCII dataset names get correct headings and working anchors; a backslash before a pipe survives; e-notation ranges read "a to b".
- Fix: a reversed range in `continuous()`, `categorical()`, `date()`, or `datevars()` is r(111) instead of being ignored; a `saving()` name without `.dta` is checked before any output is written; a non-integer threshold from `config()` is r(198) naming the option.
- Fix: `dataqa` gate key includes the kind, and a rerun supersedes only when it tested the same rows, so neither a `bands()` band nor a subset rerun clears an earlier failure; `expect()` matches the exact name; `export` blanks the signature of a dataset below `threshold()` rows and literal values in value-gate text, and refuses the session's ledger as `saving()`; `report` prints ledger text literally; `compare` names the `by()` group, reads ledgers without a signature column, and `dataqa set mincell(-1)` is r(198).
- Fix: under `maskrare`, `dataprobe` `stat(sum)` and `groupstat(sum)` cells are suppressed when their nonmissing rows, nonzero rows, or either value of a two-valued variable number 1..m-1.
- Fix: under `maskrare`, `dataprobe` GROUPWISE SUMMARY, MISSINGNESS, and FREQUENCIES withhold a cell when the total printed elsewhere minus the exactly printed cells is 1..m-1, and `groupstat(n)` does the same against the printed N; in a `by()` group whose size is withheld, every count of m or more prints `[suppressed]`; Unique, `unique=`, and level counts are masked when N minus unique is 1..m-1.
- Fix: under `maskrare`, in a `dataprobe` profile with `by()`, a count printed per group can no longer be set against its total printed elsewhere in the same output to give back 1..m-1 (GROUPWISE blocks, `byfreq`, `notmissing()`, `binary()`, `complete()`, `stat(n/pmiss/sum)`, `inrange()` on a date, `allowed()`/`forbid()`/`notvalues()`, `groupstat(n/sum)`); every block withholds the same group.
- Fix: under `maskrare`, the `dataprobe` heaping 1st-of-month share is masked when the other 1sts are 1..m-1; `sd` needs m rows of each value for variables with two or three values; `groupstat` band failures name a withheld group by number, and date cells print as dates.
- Fix: `dataprobe` sets `r(masked)` when only frequency cells were suppressed; `exclude()` withholds variable values in `stat()`, `coverage()`, `events()`, and `groupstat()`; `saving()` writes the loaded data's datasignature; a `stat()` upper bound of `.` is open for dates too and `coverage()` names a missing bound; `compare()` with a varlist no longer reports out-of-varlist variables as dropped.

### 1.10.2 (2026-10-20)

- Cleanup steps that run on the way out no longer fail silently. `dataqa` reports when it cannot restore the session's `matastrict` setting, `dataprobe byrule()` reports when it cannot restore the caller's row order after an error, and `dataprobe` reports when the error row cannot be written to the ledger. A cleanup failure on an otherwise successful call now sets the return code.

### 1.10.1 (2026-10-13)

- `datadict` no longer prints a stray space in the heading and table-of-contents entry of a dataset whose file name begins with an underscore (`_demo_cohort.dta` gave `## 1.` followed by two spaces and `Demo Cohort`, with anchor `#1--demo-cohort`; now `## 1. Demo Cohort` and `#1-demo-cohort`).

### 1.10.0 (2026-10-12)

- Fix: `datamvp` graph `title()` and `subtitle()` no longer print their own quote marks: `title("Missingness by variable")` drew `"Missingness by variable"`. Each quoted string is now one line, as in Stata's `title()`; text with no quotes is one line; `title("")` draws no title; quotes, dollar signs, and backticks inside the text still print as written. Affected every graph type.
- Fix: `datamvp` `title()` and `subtitle()` suboptions after a comma (`size()`, `color()`, `position()`, `ring()`, `span`, ...) are passed to the graph instead of being drawn as text; `title(, ring(0))` restyles the default title.
- `datamvp, graph(bar) gby()` draws its default title once over the facets instead of once per facet, as `graph(patterns) gby()` already did.
- Fix: `datamvp, graph(bar) gby()` and `over()` keep a value label written with compound quotes literally instead of stripping them.
- New: `datamvp, varlabels` labels the variable axis of `graph(bar)` and `graph(matrix)`, both axes of `graph(correlation)`, and the `stacked` legend with variable labels; variables without a label keep their name.

### 1.9.3 (2026-10-12)

- **Renamed: `datacheck` is now `dataprobe`.** The old name collided with the SSC package `datacheck` (Bhaskaran, 2011): either install blocked the other, and `net install, replace` overwrote one package's `datacheck.ado` with the other's. Replace `datacheck` with `dataprobe` in do-files; syntax, options, stored results, and the `help dataprobe` file are otherwise unchanged. Ledgers and `makespec()` spec files written by `datacheck` are read unchanged. Uninstall the old version first (`ado uninstall datamap`) so the old `datacheck.ado` does not linger. Version-history entries below 1.9.3 keep the old name.
- Fix: `dataprobe` `inrange()`, `stat()`, and `makespec()` bounds are compared at full double precision, so a `makespec()` spec passes `checks()` on the data it was written from.
- Fix: `groupstat()` under `maskrare` masks a count cell whose complement in the group's rows or nonmissing rows is a small cell, masks a `pmiss` cell when the group's missing or nonmissing count is small, and withholds the pooled `pmiss` value when any group cell is masked.
- Fix: `datamap, missing(pattern)` reports "Observations with complete data" as suppressed (complementary) when the all-observed pattern is masked.
- Fix: `dataqa report`, `assert`, `export`, and `compare` refuse (r(610)) a ledger whose `status` is not a string or holds a value other than pass, fail, warn, review, or error; `dataqa assert` matches dataset names containing spaces.
- Fix: `datamvp, graph(patterns)` no longer fails when the data hold variables named `patid` or `patorder`.
- Fix: the dataset date span is computed within one date format family; `%th` and `%ty` are no longer mixed.
- Fix: `nofreq` also suppresses the value frequencies in the `detect(binary)` section.

### 1.9.2 (2026-10-05)

- `help datamap` opens with a Package commands section linking the help files for `datadict`, `datacheck`, `dataqa`, and `datamvp`.

<details>
<summary>Earlier versions</summary>

### 1.9.1 (2026-10-04)

- `dataqa assert, optional()` with no baseline set (neither `baseline()` nor `dataqa set baseline()`) is ignored with a note instead of stopping with r(198), so a study do-file can carry `optional()` before its first baseline run exists. `baseledger()` without a baseline is still r(198).

### 1.9.0 (2026-10-04)

- Fix: `datacheck varname, by()` on one variable with no missing values stopped with r(3202) in the GROUPWISE MISSINGNESS block.
- `datacheck` calls that fail to run no longer vanish from the QA ledger: any exit other than a gate failure (a parse error, a misspelled option, a bad expression, a missing variable) appends a call-error row carrying the return code, and `dataqa assert` halts on it. Error rows are never superseded by a later call; `dataqa export` refuses a run that holds one.
- `dataqa set ... collect`: under a ledger, a failing gate prints its block, writes its rows, and returns 0 with `r(n_failed)` set, so `capture noisily` is no longer needed around gate calls; `dataqa assert` is the halting point. Without a ledger, or when the ledger append fails, the call still exits 9.
- `dataqa assert, baseline(label) [baseledger() optional()]` halts when a named dataset with rows in the baseline run has none now, unless it is listed in `optional()`.
- `dataqa report, bands` lists each band and `stat()` invariant of the run, passing or failing, with its declared range and observed value as the ledger stores them (masked values stay masked); with `markdown()` the table is added as its own section.
- `datacheck byrule(byvars (sortvars): "label": exp)`: a rule evaluated under `by byvars (sortvars):` on datacheck's copy, so `_n`, `_N`, and subscripts count within groups; the caller's data and sort order are unchanged. `rule()` and `review()` print a note when a subscripted expression runs on data with no sort order.
- `datacheck smallcells(countexp ... [if exp])`: a publication gate on a results table; no released count, and no difference written as an expression such as `n1-e1`, may lie in 1 to m-1 on rows in scope, where m is the call's `mincell()` threshold. Negative and non-integer counts fail; missing values count as suppressed.
- `coverage(..., endq(#))` tests early_start and late_end on the # and 1-# quantiles, so one stray record cannot hide a truncated delivery; `coverage(..., gap(none))` declares that no delivery lag was sourced and drops the two end checks.
- `groupstat(stat stat ...: var, by())` prints several statistics in one table, one column per statistic, with the same ledger rows as the single-statistic entries.
- `dataqa set ... baseline(label) [baseledger(file)]` stores the baseline with the session defaults, so `dataqa compare` and `dataqa assert` need no arguments; an explicit option still wins. `dataqa.sthlp` gains an end-to-end pipeline example (version probe, synthetic switch, `dataqa set ... collect baseline() replace`, named gates, compare, report, export, assert).
- A failing `groupstat(..., band())` reports how many groups, and how many of their rows, lie above and below the band (masked under `maskrare`); the summary is added to the failing rows' message and `observed` text, and `observed_num` is unchanged.
- `datacheck ..., by(g) byfreq` prints the categorical and string frequency tables within each group, masked cell by cell.
- The ledger `grp` column records a `by()` group by its values (`by(site year | site=3 year=2015)`), and `dataqa compare` pairs groups on them, so a level added between extracts no longer shifts every later group; a compare of an old-format baseline against a new-format run is flagged rather than paired by number. Under `maskrare` a withheld group keeps its number.
- Fix: a blank string `by()` group printed its group number as its label; blank and missing groups now print as `(blank)` or their missing code. `dataqa` readers resolve a ledger path with the same rule as the writers (`.dta` added only to a name without a suffix), so a stray file without a suffix is no longer read in place of the ledger.
- Fix: a data value or value label holding a backtick, a quote followed by an apostrophe, `$`, or SMCL braces broke `datacheck` tables and gate messages (display text leaked into the line) and stopped `datamap` text and JSON output, `datadict`, and `saving()` with r(132) or r(198); such values now print and write literally.
- Under `maskrare`, the above/below summary of a failing `groupstat()` band withholds a direction's row count when one of its groups is below the mask. `smallcells()` refuses a threshold below 2, and `dataqa assert` accepts compound-quoted dataset names with spaces in `optional()` and `expect()`. A non-integer `by()` value is recorded as its shortest exact decimal text.
- Fix: a failing `datacheck` call whose command line held a compound quote (`` ledger(`"file"') ``, `` name(`"a b"') ``, a compound-quoted `rule()`) wrote no call-error row (r(132) in the writer), so `dataqa assert` could pass over it; the row is now written for every quoting form.
- Fix: a `rule()`, `review()`, or `byrule()` value written in compound quotes, `` rule(`"label: make != """') ``, stopped with r(132) or r(109); it is unwrapped and parsed like the plain form. A `byrule()` spec quoted as a whole is refused with a message naming the form.
- Fix: a line break in a variable label, value label, dataset label, or sample value broke the line structure of `datamap` text output; it is written as a space, as string levels already were. `dataqa assert` prints ledger messages with quote, macro, and SMCL characters as text, and `dataqa compare` its gate labels, as `datacheck` does.
- `datacheck.sthlp` gains a registry delivery-checks table (which gate catches dates outside the window, truncation, a missing year, or a share outside the window) and an idiom map from hand-written patterns to gate families.

### 1.8.2 (2026-10-01)

- Faster on large files, with identical output: `datacheck, by()` counts group sizes, complete cases, and per-variable missingness in one pass rather than one pass per group and variable; `datadict` reuses the classifier's missing and distinct counts, and computes percentiles only for the rows that report or save them; `datamvp, correlate` fits the tetrachoric correlations on the distinct missingness patterns with frequency weights (the same estimates).
- `datacheck` frequency tables and `datamvp` pattern graphs order tied counts by value and pattern, so which levels show and which fall past `maxfreq()`/`top()` or into a masked pool no longer varies between runs.
- `datamap`, `datadict`, and `datacheck` put the caller's `S_1`, `S_FN`, and `S_FNDATE` globals back exactly as they were; a value holding `$name` or `` `name' `` came back rewritten. All four commands (with `datamvp`) no longer stop with r(132) when one of those globals ends in an unmatched backtick.
- `datamap, saving()` and `datacheck, saving()` record a variable's first note and characteristic literally; `$name` and `` `name' `` inside them were expanded.

### 1.8.1 (2026-09-30)

- `datamvp` preserves the caller’s exact native reshape globals across matrix graphs and graph refusals, including opaque existing values and initially absent aliases.

- `datacheck` preserves embedded filename quotes until ledger-path validation so its existing quote restriction refuses the actual path before output work.

- `datamvp` refuses ordinary and extended missing `groupgap()` values before graph work instead of silently using native default spacing.

- `dataqa` restores the caller's exact `matastrict` setting on success and refusal, including the first native frame-link initialization.
- `dataqa`: `dataqa set ..., replace` removes the rows already under `run()` from the ledger (a note is printed when a run already has rows); `report`, `assert`, and `export` read only the latest call of each gate, so a fixed failure no longer halts a same-run rerun (`r(n_superseded)`), while a rerun with changed bounds is a new gate and leaves the old failure visible; `compare` keys entries the same way; `export` refuses a `saving()` path that resolves to the ledger it reads (r(602)).
- Disclosure: `datamap` and `datadict` withhold a complementary cell when a lone suppressed cell could be recovered from N and the missing count, and apply `mincell()` to the survival event rate and the complete-case count; `datesafe` withholds date-class survival time ranges; `saving()` rows of excluded variables carry no value-label name, notes, or characteristics. `datacheck` masks a small complement in `stat()` `n`/`sum`/`distinct`/`pmiss`, `sets(values)`, the DATE window, and KEY STRUCTURE, and withholds an excluded variable's Miss% and `inrange()` extremes. `datamvp` graphs follow the table's mask: `graph(bar)` withholds masked bars, `graph(patterns)` draws only table-shown patterns, and `graph(matrix)`, which plots individual observations, is refused under masking.
- Display: a masked share prints as `[masked]` (or `n/a` for an empty denominator) rather than `.%`, and an excluded variable's share as `[excluded]`, which widens the `datacheck` QUICK REFERENCE Miss% column; `groupstat()` columns stay separated for 12-character names, a failing band value prints at full precision, and with `relative` the cells show the group-to-pooled ratio that the band tests.
- `exclude()` in `datamap` and `datadict` expands wildcards and ranges; a range that cannot be resolved in a file is an error (r(111)) before any output is written, and a token matching no variable prints a note. `filelist()` keeps quoted names with spaces; a quoted whole list is split into names only when the words cannot be one path (bare names, or every word written with `.dta` or a path), so a mixed form such as `filelist("sub/a b")` must list each name separately. Zero-observation files are documented. String `unique` counts exclude the empty string in every command.
- `datacheck`: `checks()` `isid`/`expectn` rows add gates instead of replacing the command-line ones, and `isid()` takes `\`-separated keys; `forbid()`/`notvalues()` with an explicit missing code (`.`, `.a`-`.z`) now match that code, so a call that passed can halt; `regex()` on a numeric variable matches integers in full and other values at `%16.0g`; `makespec()` writes specs that read back as passing on the same data (a string variable with a level containing `$`, a quote, a backtick, or `\` gets no allowed row); `keyset()` accepts quoted filenames with commas or spaces; `heaping()` and `coverage()` explain how to give a date variable a daily display format when they refuse it.
- Gates that passed on data they did not test now fail: `events()` with an all-missing covariate, `groupstat()` bands with an empty scope or no group tested, and `intervals()` rows with a missing id; float values are compared at float precision at `intervals()` `tol()`, `jumps()` `ratio()`, and `groupstat()` percentile bounds.
- `datamvp` restores the random-number state after sampling for `graph(matrix)`, and preserves an existing or absent `S_2` legacy global on success, the no-missing shortcut, and refusal.

### 1.8.0 (2026-09-30)

- Disclosure: under `maskrare`, `datacheck` masks every printed count below the threshold, including failing-row counts in gate messages and in `violations()`, the MISSINGNESS and GROUPWISE blocks (small groups pooled), key structure, and profile counts, and never prints a percentage or complement that would recover one; `isid()` reports only the masked number of duplicated rows. `datamvp` gains `mincell()` and `maskrare`, pooling patterns below the threshold into one row, and `datacheck, patterns maskrare` passes the masking on. `r(masked)` reports whether anything was masked.
- Speed: `gatesonly` without `compare()`, `saving()`, or `makespec()` skips classification and the profile and keeps only the gate columns (a 44-column, 1M-row gate call fell from 39 s to under 1 s), no longer scans groupwise missingness, and tags `isid()`/`nodups` keys once per call instead of once per `by()` group.
- New invariant gates: `events()`, `intervals()`, `keyset()`, `constant()`, and `sets()`; `stat()` adds `sum`, `n`, `distinct`, `pmiss`, `ess`, and `ratio` with an optional `if` per entry; `inrange()` takes several variables per bound pair and open bounds.
- `bands()` and `bandwarn` keep sanity bands apart from invariants in one call; new `coverage()` band and `review()`, `heaping()`, `groupstat()`, `complete()`, and `jumps()` review items.
- The verdict names the dataset (or `name()`) and the active masking; `minversion()` and `r(version)`; `signature`; `ledger()` appends one row per gate entry, passed or failed.
- New command `dataqa`: `set` (session defaults read by `datacheck` and `datamvp`), `report` (register draft with the dispositions each kind allows), `assert`, `export` (a release copy that refuses small cells), and `compare` (drift against a baseline run).
- `datamvp` also adds `bytable()`, applies `top()` to the pattern table, and sizes the Obs and Miss columns from the largest count with comma format throughout.
- Fixed: range bounds written as date strings (`inrange(dt 01jan2020 31dec2020)`) failed with r(198) instead of being parsed as dates; ISO and slash dates (`2020-01-01`) are read as dates rather than as arithmetic, `%tc` bounds in milliseconds, and a bound naming a variable is refused.

### 1.7.1 (2026-09-29)

- Apply `datesafe` to saved metadata as well as reports.
- Preserve exact double category membership in dictionary frequencies and reject colliding separate dictionary destinations before writing.
- Resolve file-owned grouping variables after loading `single()` inputs; accept the documented config display flags and avoid caller-variable frequency collisions.
- Preserve the caller’s active estimation sample and legacy Stata globals during documentation and profiling.
- Handle complete-data sorting and pattern-table name collisions in `datamvp`; report the tetrachoric failure code when using Pearson fallback.

### 1.7.0 (2026-09-29)

Added three `datacheck` gates: `rule("label": expression)` for labelled row-level rules evaluated in the data's sort order, `stat()` for a mean, sd, median, or percentile band, and `binary()` for 0/1 flags that must show both levels. Added `r(singlelevel_vars)` and `r(n_singlelevel)` for variables with one observed nonmissing value, and a `PASS:` line when every gate passes. `rule`, `stat`, and `binary` rows are accepted in `checks()` files. Under `maskrare`, the continuous and date profiles and `inrange()` violation messages report guarded p1/p99 instead of minima and maxima, and dates at month precision. Fixed profile lines ("single level (constant)", outlier and max-category notes, and blank lines from frequency tables) that printed under `quietly`; `violations()` and `makespec()` with `replace` now create a frame that does not yet exist instead of failing with r(111); `rule()` expressions containing string literals print and save intact in violation messages; and `nodups` compares only the dataset's own columns.

### 1.6.9 (2026-09-29)

Stopped `exclude()` variables from leaking through the dataset description's date range and the panel, survival, and survey detectors; made `survivalvars()` select the survival variables it names; reported event rates only for 0/1 indicators and ignored missing IDs in panel detection; classified left-justified date formats (`%-td`, `%-tc`) as dates in all four commands; escaped control characters in JSON; kept caller matrices named `vals`/`freqs` intact; printed small continuous statistics and float category levels without rounding to zero or IEEE noise; counted `strL` variables exactly under `uniqcap(0)` and `panelid()`; applied `maxcat()`/`uniqcap()` to `saving()` metadata; counted `datadict` string levels containing quotes or backticks exactly; compared float variables at float precision in `datacheck` value and range gates and reported date spans in their own time units; kept `datamvp, sort` ties in input order with a private matrix-graph label; drew `datamvp` `gby()`/`over()` bar and pattern graphs correctly for non-integer (float) group levels, which had produced empty bars or r(198); kept excluded variables out of `datacheck`'s `r(missing_vars)`, `r(flagged_vars)`, and `patterns` table; made `format(json)` refuse `detect()`, `autodetect`, `panelid()`, `survivalvars()`, `samples()`, `quality`, and `missing()` (r(198)) instead of silently dropping them; implemented `missing(pattern)`'s joint missing-value pattern table (previously identical to `missing(detail)`); and wrote frequency tables for string variables forced into the categorical class in text and JSON output.

### 1.6.8 (2026-08-30)

Preserved quoted text, dollar signs, backticks, pipes, and angle brackets in `datadict` labels and document metadata and in `datamvp` labels and graph titles; restored pattern-graph facet labels and `varabbrev` on the in-memory file-list path; and repaired Viewer-width help tables.

### 1.6.7 (2026-08-19)

Formatted numeric dictionary categories with their Stata display formats, preventing binary floating-point artifacts from appearing in Markdown output while retaining exact values for frequency counts.

### 1.6.6 (2026-08-11)

Prevented generated-variable and stored-result name collisions, tightened matrix graph parsing, preserved analytical returns after graph failures, repaired separate in-memory output, preserved quoted text and apostrophes in dictionaries and paths, and replaced temporary in-memory identities with stable `memory` labels.

### 1.6.5 (2026-08-09)

Preserved closing parentheses in `saving()` metadata paths across `datamap`, `datadict`, and `datacheck`; expanded path and return-contract QA.

### 1.6.4 (2026-08-05)

Corrected input-mode, successful-state, stored-result, and generated-name help contracts.

### 1.6.3 (2026-08-05)

Fixed Viewer-width rendering in the command help files and corrected the documented in-memory rollback behavior.

### 1.6.2 (2026-07-27)

Made shipped help self-contained by removing contributor-only references.

### 1.6.1 (2026-07-15)

Reduced peak memory for exact distinct counts without changing user-visible counts or output.

### 1.6.0 (2026-07-14)

Added capped distinct-value counts, `unique_values_capped` metadata, and frame-based report processing for lower memory use.

### 1.5.4 (2026-07-10)

Restored the documented dictionary privacy default, rejected negative thresholds, and tightened `datamvp` option validation.

### 1.5.3 (2026-07-10)

Completed the `datacheck` option and return contract and improved help-file rendering.

### 1.5.2 (2026-07-09)

Fixed negative fractional values in JSON output and replaced high-cardinality distinct counting with the shared counter.

### 1.5.1 (2026-07-08)

Fixed long-name, high-cardinality, privacy, generated-name, and state-restoration edge cases.

### 1.5.0 (2026-06-19)

Added shared classifier overrides, project `config()`, metadata exports, and `datacheck compare()`.

### 1.4.1 (2026-06-19)

Fixed floating-point formatting in text output, summaries, detection, missingness, and sample rows.

</details>

## Author

Timothy P Copeland, Karolinska Institutet

Questions and bug reports: [GitHub issues](https://github.com/tpcopeland/Stata-Tools/issues). Please include the first line of `which datamap` and your Stata version.

To cite: Copeland TP. *datamap: Document and check data without exposing it*. Stata-Tools, https://github.com/tpcopeland/Stata-Tools/tree/main/datamap. Please give the version you used (`which datamap` prints it).

## License

MIT (see [LICENSE](../LICENSE))
