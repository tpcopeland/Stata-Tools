*! test_review_2026_11_30_datamap_outputs.do  2026/11/30
*! datamap: fixes from the 2026-11-30 external review (slice A: output
*! destinations)
*! Author: Timothy P Copeland, Karolinska Institutet
*
*   F1   a report destination that is a source dataset (single(), filelist(),
*        directory()) is refused before anything is written; the dataset is
*        read back intact; a distinct destination still works
*   F1b  the same through a different spelling of the source (./, ..)
*   F2   output(), saving() file and saving(, csv) file are one destination
*        when two spell the same path: refused (r(198)), nothing written;
*        distinct destinations write all three
*   F2b  a separate report and the saving() file collide the same way; a
*        saving() file that is a source dataset is refused, the dataset intact
*   F3   separate: a later destination that cannot be replaced (read-only)
*        leaves every earlier report as it was (r(608) or earlier refusal)
*   F3b  three reports, only the last read-only: both earlier ones survive
*   F3c  _datamap_stage commit rolls back earlier copies when a later copy
*        fails (past the preflight): restored, and a new file removed
*   F3d  output() plus a read-only saving() file: nothing replaced
*   F4   separate: sub/../a.dta and a.dta, or an absolute path and a relative
*        one, name one output and collide (r(198)); distinct directories
*        holding same-named datasets still write both
*   F8   saving("x,y.dta", replace) takes a quoted comma as part of the
*        filename; spaces and commas together, with csv; unquoted saving()
*        and unknown suboptions behave as before
version 16.0
clear all
set more off
set linesize 255
capture log close _all
log using "test_review_2026_11_30_datamap_outputs.log", replace text name(main)
local qa_dir "`c(pwd)'"
local pkg_dir = regexr("`qa_dir'", "/qa$", "")
* restored before the RESULT line so a runner's install sandbox stays in force
local _old_plus : sysdir PLUS
local _old_personal : sysdir PERSONAL
tempfile base
local W "`base'_r1130a"
capture mkdir "`W'"
capture mkdir "`W'/plus"
capture mkdir "`W'/personal"
mata: assert(direxists(st_local("W") + "/plus"))
sysdir set PLUS "`W'/plus"
sysdir set PERSONAL "`W'/personal"
capture ado uninstall datamap
quietly net install datamap, from("`pkg_dir'") replace
discard
macro drop DATAMAP_DQ
global TC 0
global PASS 0
global FAIL 0
capture program drop _ft
program define _ft
    args rc desc
    global TC = $TC + 1
    if `rc' == 0 {
        global PASS = $PASS + 1
        display as result "PASS: `desc'"
    }
    else {
        global FAIL = $FAIL + 1
        display as error "FAIL (rc `rc'): `desc'"
    }
end

**# Helpers

* _rv_first file: local _first = the first line of file
capture program drop _rv_first
program define _rv_first
    args f
    mata: st_local("_fl", (cat(st_local("f")) \ "")[1])
    c_local _first `"`_fl'"'
end

* _rv_fresh name: an empty scratch directory under the work dir, cd into it
capture program drop _rv_fresh
program define _rv_fresh
    args root name
    quietly cd "`root'"
    capture shell rm -rf "`name'"
    mkdir "`name'"
    quietly cd "`name'"
end

* _rv_mk file value: a small dataset saved to file
capture program drop _rv_mk
program define _rv_mk
    args f v
    preserve
    clear
    set obs 4
    generate double original = `v' + _n
    save `"`f'"', replace
    restore
end

local D "`W'/d"
capture mkdir "`D'"

**# F1 a report cannot overwrite a source dataset

capture noisily {
    _rv_fresh "`D'" f1
    _rv_mk source.dta 0
    clear
    set obs 2
    generate double other = _n
    capture noisily datamap, single(source.dta) output(source.dta)
    assert _rc != 0
    * the dataset is the dataset: it reopens with its own contents
    use source.dta, clear
    assert _N == 4
    confirm variable original
    assert original[1] == 1 & original[4] == 4
    * the extension is optional for single(): same file, same refusal
    capture noisily datamap, single(source) output(source.dta)
    assert _rc != 0
    use source.dta, clear
    assert _N == 4
    confirm variable original
    * positive control: a distinct destination writes the report
    datamap, single(source.dta) output(source_map.md)
    _rv_first source_map.md
    assert strpos(`"`_first'"', "source") > 0
    use source.dta, clear
    assert _N == 4
}
_ft `=_rc' "F1 output() equal to the single() dataset is refused and the dataset is intact; a distinct output writes"

capture noisily {
    _rv_fresh "`D'" f1b
    _rv_mk a.dta 0
    _rv_mk b.dta 10
    * filelist(): the report would replace the second input
    clear
    set obs 2
    generate double other = _n
    capture noisily datamap, filelist(a.dta b.dta) output(b.dta)
    assert _rc != 0
    use b.dta, clear
    assert _N == 4
    assert original[1] == 11
    * directory(): the report lands among the datasets it describes
    capture noisily datamap, directory(.) output(a.dta)
    assert _rc != 0
    use a.dta, clear
    assert _N == 4
    assert original[1] == 1
    * the same file spelled ./a.dta and via a parent directory
    mkdir sub
    capture noisily datamap, single(a.dta) output(./a.dta)
    assert _rc != 0
    capture noisily datamap, single(a.dta) output(sub/../a.dta)
    assert _rc != 0
    use a.dta, clear
    assert _N == 4
    assert original[1] == 1
    * the absolute spelling of the source
    local here "`c(pwd)'"
    capture noisily datamap, single(a.dta) output("`here'/a.dta")
    assert _rc != 0
    use a.dta, clear
    assert _N == 4
    assert original[1] == 1
}
_ft `=_rc' "F1b filelist()/directory() sources and ./, .. and absolute aliases of a source are refused as output(); datasets intact"

**# F2 report, metadata and csv destinations are one check

capture noisily {
    _rv_fresh "`D'" f2
    clear
    set obs 3
    generate x = _n
    * output == derived csv
    capture noisily datamap, output(tables.csv) saving(tables.dta, csv replace)
    assert _rc == 198
    capture confirm file tables.csv
    assert _rc == 601
    capture confirm file tables.dta
    assert _rc == 601
    * output == metadata file (suffix other than .dta is kept as typed)
    capture noisily datamap, output(m.csv) saving(m.csv, replace)
    assert _rc == 198
    capture confirm file m.csv
    assert _rc == 601
    * output == metadata .dta
    capture noisily datamap, output(m2.dta) saving(m2.dta, replace)
    assert _rc == 198
    capture confirm file m2.dta
    assert _rc == 601
    * alias spelling of the same destination
    capture noisily datamap, output(./t3.csv) saving(t3.dta, csv replace)
    assert _rc == 198
    capture confirm file t3.csv
    assert _rc == 601
    * positive control: three distinct destinations all write
    datamap, output(ok.md) saving(ok.dta, csv replace)
    confirm file ok.md
    confirm file ok.dta
    confirm file ok.csv
    _rv_first ok.md
    assert substr(`"`_first'"', 1, 1) == "#"
    _rv_first ok.csv
    assert substr(`"`_first'"', 1, 14) == "source_command"
    assert "`r(output)'" == "ok.md"
    assert "`r(metadata_csv)'" == "ok.csv"
}
_ft `=_rc' "F2 output equal to the saving() file or its csv is refused r(198) and nothing is written; distinct ones write all three"

capture noisily {
    _rv_fresh "`D'" f2b
    _rv_mk a.dta 0
    * the separate report a_map.md is also the saving() file
    capture noisily datamap, filelist(a.dta) separate saving(a_map.md, replace)
    assert _rc == 198
    capture confirm file a_map.md
    assert _rc == 601
    * a separate report always ends .md (suffix(_x.csv) names a_x.csv.md),
    * so the csv cannot meet it; the saving() file can meet a source: with
    * replace, saving(a) is a.dta, the dataset being documented
    capture noisily datamap, filelist(a.dta) separate saving(a, replace)
    assert _rc == 198
    capture confirm file a_map.md
    assert _rc == 601
    use a.dta, clear
    assert _N == 4
    confirm variable original
    assert original[1] == 1
    * and the csv suffix stays a separate .md name: no collision, both write
    datamap, filelist(a.dta) separate suffix(_x.csv) saving(a_x, csv replace)
    confirm file a_x.csv.md
    confirm file a_x.csv
    _rv_first a_x.csv
    assert substr(`"`_first'"', 1, 14) == "source_command"
    _rv_first a_x.csv.md
    assert substr(`"`_first'"', 1, 1) == "#"
    capture erase a_map.md
    * positive control
    datamap, filelist(a.dta) separate saving(meta.dta, replace)
    confirm file a_map.md
    confirm file meta.dta
}
_ft `=_rc' "F2b a separate report equal to the saving() file, or saving() equal to a source, is refused r(198), nothing written; distinct writes both"

**# F3 a failed multi-file run leaves earlier reports in place

capture noisily {
    _rv_fresh "`D'" f3
    mkdir ro
    _rv_mk ro/a.dta 0
    _rv_mk ro/b.dta 10
    shell echo ORIGINAL A > ro/a_map.md
    shell echo ORIGINAL B > ro/b_map.md
    shell chmod 444 ro/b_map.md
    * the permission change has to bite for this test to mean anything
    capture {
        tempname fh
        file open `fh' using "ro/b_map.md", write text append
        file close `fh'
    }
    assert _rc != 0
    clear
    set obs 2
    generate x = _n
    capture noisily datamap, directory(ro) separate
    local rc = _rc
    shell chmod 644 ro/b_map.md
    assert `rc' != 0
    _rv_first ro/a_map.md
    assert `"`_first'"' == "ORIGINAL A"
    _rv_first ro/b_map.md
    assert `"`_first'"' == "ORIGINAL B"
    * positive control: with b writable the same run writes both
    datamap, directory(ro) separate
    _rv_first ro/a_map.md
    assert substr(`"`_first'"', 1, 2) == "##"
    _rv_first ro/b_map.md
    assert substr(`"`_first'"', 1, 2) == "##"
}
_ft `=_rc' "F3 read-only second report: r(608)/refusal and both ORIGINAL A and ORIGINAL B survive; writable run writes both"

capture noisily {
    _rv_fresh "`D'" f3b
    mkdir ro
    _rv_mk ro/a.dta 0
    _rv_mk ro/b.dta 10
    _rv_mk ro/c.dta 20
    shell echo ORIGINAL A > ro/a_map.md
    shell echo ORIGINAL B > ro/b_map.md
    shell echo ORIGINAL C > ro/c_map.md
    shell chmod 444 ro/c_map.md
    clear
    set obs 2
    generate x = _n
    capture noisily datamap, directory(ro) separate
    local rc = _rc
    shell chmod 644 ro/c_map.md
    assert `rc' != 0
    _rv_first ro/a_map.md
    assert `"`_first'"' == "ORIGINAL A"
    _rv_first ro/b_map.md
    assert `"`_first'"' == "ORIGINAL B"
    _rv_first ro/c_map.md
    assert `"`_first'"' == "ORIGINAL C"
}
_ft `=_rc' "F3b three reports, only the last read-only: the two earlier reports survive"

capture noisily {
    _rv_fresh "`D'" f3c
    * the commit itself is all-or-nothing, even past the preflight: the
    * second copy fails, the first destination is put back and a new one
    * is removed
    shell echo STAGE ONE > s1.txt
    shell echo STAGE TWO > s2.txt
    shell echo STAGE THREE > s3.txt
    shell echo ORIGINAL ONE > d1.md
    shell echo ORIGINAL TWO > d2.md
    shell chmod 444 d2.md
    capture noisily _datamap_stage commit "s1.txt" "d1.md" "s3.txt" "d3.md" "s2.txt" "d2.md"
    local rc = _rc
    shell chmod 644 d2.md
    assert `rc' != 0
    _rv_first d1.md
    assert `"`_first'"' == "ORIGINAL ONE"
    _rv_first d2.md
    assert `"`_first'"' == "ORIGINAL TWO"
    capture confirm file d3.md
    assert _rc == 601
    * positive control: all writable, all three replaced
    _datamap_stage commit "s1.txt" "d1.md" "s3.txt" "d3.md" "s2.txt" "d2.md"
    _rv_first d1.md
    assert `"`_first'"' == "STAGE ONE"
    _rv_first d2.md
    assert `"`_first'"' == "STAGE TWO"
    _rv_first d3.md
    assert `"`_first'"' == "STAGE THREE"
}
_ft `=_rc' "F3c commit rollback: a failed later copy restores the earlier destination and removes a new one"

capture noisily {
    _rv_fresh "`D'" f3d
    * one report plus saving(): a read-only metadata file stops the run
    * before the report is replaced
    shell echo ORIGINAL REPORT > rep.md
    clear
    set obs 3
    generate x = _n
    save meta.dta
    shell chmod 444 meta.dta
    capture noisily datamap, output(rep.md) saving(meta.dta, replace)
    local rc = _rc
    shell chmod 644 meta.dta
    assert `rc' != 0
    _rv_first rep.md
    assert `"`_first'"' == "ORIGINAL REPORT"
    use meta.dta, clear
    assert _N == 3
    confirm variable x
    * positive control
    clear
    set obs 3
    generate x = _n
    datamap, output(rep.md) saving(meta.dta, replace)
    _rv_first rep.md
    assert substr(`"`_first'"', 1, 1) == "#"
    use meta.dta, clear
    confirm variable source_command
}
_ft `=_rc' "F3d output() with a read-only saving() file: refused, the report and the metadata file unchanged; writable run writes both"

**# F4 aliases of one destination collide

capture noisily {
    _rv_fresh "`D'" f4
    mkdir sub
    _rv_mk original.dta 0
    clear
    set obs 2
    generate x = _n
    capture noisily datamap, filelist(original.dta sub/../original.dta) separate
    assert _rc == 198
    capture confirm file original_map.md
    assert _rc == 601
    * absolute and relative spelling of the same dataset
    local here "`c(pwd)'"
    capture noisily datamap, filelist(original.dta "`here'/original.dta") separate
    assert _rc == 198
    capture confirm file original_map.md
    assert _rc == 601
    * absolute with an embedded .. and ./
    capture noisily datamap, filelist(original.dta "`here'/sub/../original.dta") separate
    assert _rc == 198
    capture noisily datamap, filelist(original.dta "`here'/./original.dta") separate
    assert _rc == 198
    capture confirm file original_map.md
    assert _rc == 601
    * positive control: same name in two real directories is two outputs
    mkdir d1
    mkdir d2
    _rv_mk d1/a.dta 0
    _rv_mk d2/a.dta 10
    datamap, filelist(d1/a.dta d2/a.dta) separate
    confirm file d1/a_map.md
    confirm file d2/a_map.md
    * and the same directory reached by .. is a different file when the
    * names differ
    _rv_mk sub/z.dta 0
    datamap, filelist(original.dta sub/../sub/z.dta) separate
    confirm file original_map.md
    confirm file sub/z_map.md
}
_ft `=_rc' "F4 .. and absolute aliases of one output collide r(198) with nothing written; distinct directories and names still write"

**# F8 a quoted comma in saving() belongs to the filename

capture noisily {
    _rv_fresh "`D'" f8
    clear
    set obs 3
    generate x = _n
    datamap, output(comma.md) saving("x,y.dta", replace)
    confirm file "x,y.dta"
    confirm file comma.md
    capture confirm file "x.dta"
    assert _rc == 601
    use "x,y.dta", clear
    assert _N > 0
    * spaces and commas together, with csv
    capture mkdir "sp dir"
    clear
    set obs 3
    generate x = _n
    datamap, output(c2.md) saving("sp dir/a, b.dta", replace csv)
    confirm file "sp dir/a, b.dta"
    confirm file "sp dir/a, b.csv"
    * a suboption after the quoted filename is still parsed
    capture noisily datamap, output(c3.md) saving("p,q.dta", replace bogus)
    assert _rc == 198
    capture confirm file "p,q.dta"
    assert _rc == 601
    * unquoted form unchanged
    datamap, output(c4.md) saving(plain.dta, replace csv)
    confirm file plain.dta
    confirm file plain.csv
    * without replace an existing quoted-comma file is refused
    capture noisily datamap, output(c5.md) saving("x,y.dta")
    assert _rc == 602
}
_ft `=_rc' "F8 a quoted comma in saving() keeps the comma in the name; spaces+commas with csv; bad suboption still r(198); unquoted unchanged"

**# Cleanup

cd "`qa_dir'"
capture shell chmod -R u+w "`D'"
macro drop DATAMAP_DQ
sysdir set PLUS `"`_old_plus'"'
sysdir set PERSONAL `"`_old_personal'"'
discard
display as result "Results: $PASS/$TC passed, $FAIL failed"
display "RESULT: test_review_2026_11_30_datamap_outputs tests=$TC pass=$PASS fail=$FAIL"
log close main
if $FAIL > 0 exit 1
