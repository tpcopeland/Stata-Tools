*! test_review_2026_11_30_followup.do  2026/11/30
*! datamap: residues of the 2026-11-30 review cycle's independent verifiers
*! Author: Timothy P Copeland, Karolinska Institutet
*
*   R1   dataprobe's same-target check compares resolved file paths:
*        saving() and violations() spelled ./a.dta and a.dta, ./a and a.dta,
*        sub/../a.dta and an absolute path, are one file (r(198), nothing
*        written); makespec() and saving() the same; distinct targets still
*        write both; two frames still collide by name
*   R2   _datamap_stage commit restores the destination whose own copy
*        failed (a copy that truncated it before erroring), erases it when
*        it was new, and does not call an untouched read-only destination
*        unrestorable
*   R3   datamap names the option whose destination is an input dataset:
*        saving() and output() each by name
*   R5   datamap refuses an output() that names its manifest() or config()
*        file (r(198), the file intact, the message naming it); a distinct
*        output() still writes (final cross-slice review)
*   R4   dataqa report, assert, compare and export on ledgers holding
*        exactly one row (and one row per run): pass, fail, call error,
*        changed N and signature, a one-row baseline with pending(), a
*        masked export; each result read back from its artifact
version 16.0
clear all
set more off
set linesize 255
capture log close _all
log using "test_review_2026_11_30_followup.log", replace text name(main)
local qa_dir "`c(pwd)'"
local pkg_dir = regexr("`qa_dir'", "/qa$", "")
* restored before the RESULT line so a runner's install sandbox stays in force
local _old_plus : sysdir PLUS
local _old_personal : sysdir PERSONAL
tempfile base
local W "`base'_r1130f"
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

* _rv_fresh root name: an empty scratch directory under root, cd into it
capture program drop _rv_fresh
program define _rv_fresh
    args root name
    quietly cd "`root'"
    capture shell rm -rf "`name'"
    mkdir "`name'"
    quietly cd "`name'"
end

* _rv_has file text: local _has = 1 when text occurs in file (any line)
capture program drop _rv_has
program define _rv_has
    args f text
    mata: st_local("_h", strofreal(strpos(invtokens(cat(st_local("f"))', " "), st_local("text")) > 0))
    c_local _has `_h'
end

* _rv_logcall logfile command: run command logged; local _crc its rc, r() kept
capture program drop _rv_logcall
program define _rv_logcall
    gettoken lf 0 : 0
    capture log close _rvl
    quietly log using `"`lf'"', replace text name(_rvl)
    capture noisily `0'
    local crc = _rc
    * log close clears r(): held across it
    tempname h
    _return hold `h'
    capture log close _rvl
    _return restore `h'
    c_local _crc `crc'
end

* _rv_one: five rows, unique id
capture program drop _rv_one
program define _rv_one
    clear
    quietly set obs 5
    generate id = _n
    generate x = _n
end

local D "`W'/d"
capture mkdir "`D'"

**# R1 dataprobe same-target check on resolved file paths

capture noisily {
    _rv_fresh "`D'" r1a
    sysuse auto, clear
    * ./twice.dta and twice.dta
    _rv_logcall r1a.log dataprobe price, inrange(price 1 1) warn saving("./twice.dta", replace) violations("twice.dta", replace)
    assert `_crc' == 198
    _rv_has r1a.log "violations() and saving() name the same file"
    assert `_has' == 1
    capture confirm file twice.dta
    assert _rc == 601
    * twice2 (save adds .dta) and twice2.dta
    capture noisily dataprobe price, inrange(price 1 1) warn saving("./twice2", replace) violations("twice2.dta", replace)
    assert _rc == 198
    capture confirm file twice2.dta
    assert _rc == 601
    * sub/../t3.dta and the absolute path
    mkdir sub
    local here "`c(pwd)'"
    capture noisily dataprobe price, inrange(price 1 1) warn saving("sub/../t3.dta", replace) violations("`here'/t3.dta", replace)
    assert _rc == 198
    capture confirm file t3.dta
    assert _rc == 601
    * makespec() and saving(): .//m.dta and m.dta
    capture noisily dataprobe price, makespec(".//m.dta", replace) saving("m.dta", replace)
    assert _rc == 198
    capture confirm file m.dta
    assert _rc == 601
}
_ft `=_rc' "R1 saving()/violations()/makespec() spelling one file differently are refused (r(198)); nothing written"

capture noisily {
    _rv_fresh "`D'" r1b
    sysuse auto, clear
    * positive control: distinct files both written, each the right artifact
    dataprobe price, inrange(price 1 1) warn saving("./a.dta", replace) violations("b.dta", replace)
    use a.dta, clear
    confirm variable varname
    assert _N >= 1
    use b.dta, clear
    confirm variable check
    assert _N == 1
    assert severity[1] == "warning"
    * an existing file survives a refused call unchanged
    sysuse auto, clear
    mkdir sub2
    capture noisily dataprobe price, inrange(price 1 1) warn saving("./sub2/../a.dta", replace) violations("a.dta", replace)
    assert _rc == 198
    use a.dta, clear
    confirm variable varname
    * two frames still collide by name, with the 2.0.0 message
    sysuse auto, clear
    capture frame drop fu1
    _rv_logcall r1b.log dataprobe price, saving(fu1) snapshot(fu1)
    assert `_crc' == 198
    _rv_has r1b.log "saving() and snapshot() name the same frame fu1"
    assert `_has' == 1
    capture frame fu1: describe
    assert _rc != 0
    * a frame and a file of one name are not one target
    dataprobe price, inrange(price 1 1) warn saving(fu2, replace) violations("./fu2.dta", replace)
    frame fu2: confirm variable varname
    use fu2.dta, clear
    confirm variable check
    capture frame drop fu2
}
_ft `=_rc' "R1 distinct targets write both artifacts; a refused call leaves an existing file intact; frames compare by name"

**# R2 _datamap_stage commit restores the destination whose copy failed

capture noisily {
    _rv_fresh "`D'" r2a
    * a directory as the stage: copy opens (and truncates) the destination,
    * then fails to read the source
    mkdir srcdir
    shell echo STAGE ONE > s1.txt
    shell echo ORIGINAL ONE > d1.md
    shell echo ORIGINAL TWO LONGER > d2.md
    capture noisily _datamap_stage commit "s1.txt" "d1.md" "srcdir" "d2.md"
    assert _rc != 0
    _rv_first d1.md
    assert `"`_first'"' == "ORIGINAL ONE"
    _rv_first d2.md
    assert `"`_first'"' == "ORIGINAL TWO LONGER"
    checksum d2.md
    assert !missing(r(filelen)) & r(filelen) == strlen("ORIGINAL TWO LONGER") + 1
    * the failed destination was new: it is erased, not left empty
    capture noisily _datamap_stage commit "s1.txt" "d1.md" "srcdir" "d3.md"
    assert _rc != 0
    capture confirm file d3.md
    assert _rc == 601
    _rv_first d1.md
    assert `"`_first'"' == "ORIGINAL ONE"
}
_ft `=_rc' "R2 a failed copy that truncated its destination is restored from the backup; a new one is erased"

capture noisily {
    _rv_fresh "`D'" r2b
    * a read-only failed destination was never touched: restored as it was,
    * and not reported as unrestorable
    shell echo STAGE ONE > s1.txt
    shell echo STAGE TWO > s2.txt
    shell echo ORIGINAL ONE > d1.md
    shell echo ORIGINAL TWO > d2.md
    shell chmod 444 d2.md
    _rv_logcall r2b.log _datamap_stage commit "s1.txt" "d1.md" "s2.txt" "d2.md"
    shell chmod 644 d2.md
    assert `_crc' != 0
    _rv_has r2b.log "could not restore"
    assert `_has' == 0
    _rv_first d1.md
    assert `"`_first'"' == "ORIGINAL ONE"
    _rv_first d2.md
    assert `"`_first'"' == "ORIGINAL TWO"
}
_ft `=_rc' "R2 an untouched read-only destination is not reported as unrestorable; the earlier one is restored"

**# R3 datamap names the option whose destination is an input

capture noisily {
    _rv_fresh "`D'" r3
    sysuse auto, clear
    save m1.dta
    _rv_logcall r3a.log datamap, single(m1.dta) output(rep.md) saving(m1.dta, replace)
    assert `_crc' == 198
    _rv_has r3a.log "saving() destination m1.dta is the input dataset m1.dta"
    assert `_has' == 1
    _rv_has r3a.log "output m1.dta"
    assert `_has' == 0
    capture confirm file rep.md
    assert _rc == 601
    _rv_logcall r3b.log datamap, single(m1.dta) output(m1.dta)
    assert `_crc' == 198
    _rv_has r3b.log "output() destination m1.dta is the input dataset m1.dta"
    assert `_has' == 1
    * the dataset is intact
    use m1.dta, clear
    assert _N == 74
    confirm variable make
}
_ft `=_rc' "R3 a saving() or output() destination equal to the input names its option; the dataset is intact"

**# R5 datamap output() naming the manifest() or config() file

capture noisily {
    _rv_fresh "`D'" r5
    sysuse auto, clear
    save m1.dta
    file open _r5f using m.txt, write text replace
    file write _r5f "m1.dta" _n
    file close _r5f
    _rv_logcall r5a.log datamap, manifest(m.txt) output(m.txt)
    assert `_crc' == 198
    _rv_has r5a.log "output() destination m.txt is the input manifest() file m.txt"
    assert `_has' == 1
    _rv_first m.txt
    assert `"`_first'"' == "m1.dta"
    * control: a distinct output() still writes
    datamap, manifest(m.txt) output(rep5.md)
    confirm file rep5.md
    file open _r5f using cfg.txt, write text replace
    file write _r5f "title = T" _n
    file close _r5f
    use m1.dta, clear
    _rv_logcall r5b.log datamap, config(cfg.txt) output(./cfg.txt)
    assert `_crc' == 198
    _rv_has r5b.log "is the input config() file cfg.txt"
    assert `_has' == 1
    _rv_first cfg.txt
    assert `"`_first'"' == "title = T"
    datamap, config(cfg.txt) output(rep5b.md)
    confirm file rep5b.md
}
_ft `=_rc' "R5 an output() naming the manifest() or config() file is refused r(198) and the file is intact; a distinct output() writes"

**# R4 dataqa on one-row ledgers

capture noisily {
    _rv_fresh "`D'" r4a
    local L "`c(pwd)'/led1.dta"
    _rv_one
    dataqa set ledger("`L'") run(r1)
    dataprobe, gatesonly isid(id) name(alpha)
    dataqa set clear
    preserve
    use "`L'", clear
    assert _N == 1
    assert status[1] == "pass"
    restore
    * report: the register draft holds the one clean row
    dataqa report using "`L'", run(r1) markdown("rep1.md")
    assert !missing(r(N)) & r(N) == 1
    assert !missing(r(n_rows)) & r(n_rows) == 1
    assert r(n_failed) == 0
    _rv_has rep1.md "all gates passed: isid"
    assert `_has' == 1
    * assert: passes; an expected dataset with no row halts
    dataqa assert using "`L'", run(r1) expect(alpha)
    assert !missing(r(N)) & r(N) == 1
    assert r(n_failed) == 0
    capture noisily dataqa assert using "`L'", run(r1) expect(alpha beta)
    assert _rc == 9
    * export without the mask is refused (small cell); nothing written
    capture noisily dataqa export using "`L'", run(r1) saving("ex1.dta")
    assert _rc == 459
    capture confirm file ex1.dta
    assert _rc == 601
}
_ft `=_rc' "R4 one-row passing ledger: report draft, assert and export refusal read back"

capture noisily {
    _rv_fresh "`D'" r4b
    local L "`c(pwd)'/led2.dta"
    _rv_one
    quietly replace id = 1
    dataqa set ledger("`L'") run(f1)
    capture dataprobe, gatesonly isid(id) name(beta)
    dataqa set clear
    * a failing one-row ledger: the open row reaches the draft, assert halts
    dataqa report using "`L'", run(f1) markdown("rep2.md")
    assert !missing(r(n_failed)) & r(n_failed) == 1
    _rv_has rep2.md "open (invariant failed"
    assert `_has' == 1
    capture noisily dataqa assert using "`L'", run(f1)
    assert _rc == 9
    * a call-error row, alone in its ledger
    local E "`c(pwd)'/led3.dta"
    dataqa set ledger("`E'") run(e1)
    capture noisily dataprobe nosuchvar, gatesonly isid(nosuchvar) name(err) softcollect
    dataqa set clear
    preserve
    use "`E'", clear
    assert _N == 1
    assert status[1] == "error"
    restore
    dataqa report using "`E'", run(e1) markdown("rep3.md")
    _rv_has rep3.md "call error, rc 111"
    assert `_has' == 1
    capture noisily dataqa assert using "`E'", run(e1)
    assert _rc == 9
}
_ft `=_rc' "R4 one-row failing and call-error ledgers: open rows in the draft, assert halts"

capture noisily {
    _rv_fresh "`D'" r4c
    local C "`c(pwd)'/cmp.dta"
    * one row per run: N changes 5 -> 9, then the data change (signature)
    _rv_one
    dataqa set ledger("`C'") run(c1) signature
    dataprobe, gatesonly isid(id) name(alpha)
    clear
    quietly set obs 9
    generate id = _n
    dataqa set ledger("`C'") run(c2) signature
    dataprobe, gatesonly isid(id) name(alpha)
    dataqa set clear
    _rv_logcall c2.log dataqa compare using "`C'", run(c2) baseline(c1)
    assert `_crc' == 0
    assert !missing(r(n_flags)) & r(n_flags) >= 1
    assert r(compared) == 1
    _rv_has c2.log "signature  alpha"
    assert `_has' == 1
    * the same comparison read the other way, and a run with no change
    dataqa compare using "`C'", run(c1) baseline(c2)
    assert !missing(r(n_flags)) & r(n_flags) >= 1
    dataqa compare using "`C'", run(c2) baseline(c2)
    assert !missing(r(n_flags)) & r(n_flags) == 0
    * a one-row baseline in another ledger, absent now
    local L "`c(pwd)'/now.dta"
    _rv_one
    dataqa set ledger("`L'") run(n1)
    dataprobe, gatesonly isid(x) name(other)
    dataqa set clear
    _rv_logcall c3.log dataqa compare using "`L'", run(n1) baseline(c1) baseledger("`C'")
    assert `_crc' == 0
    _rv_has c3.log "absent  alpha"
    assert `_has' == 1
}
_ft `=_rc' "R4 compare with one row per run: N and signature flagged, no-change run clean, absent gate listed"

capture noisily {
    _rv_fresh "`D'" r4d
    * a one-row baseline of phase p1: its gate is pending in a dataset
    * that has rows now; an unnamed baseline dataset is not counted missing
    local B "`c(pwd)'/base.dta"
    local L "`c(pwd)'/now.dta"
    _rv_one
    dataqa set ledger("`B'") run(b1)
    dataprobe, gatesonly isid(id) name(alpha) phase(p1)
    dataqa set clear
    dataqa set ledger("`L'") run(n1)
    dataprobe, gatesonly isid(x) name(alpha) phase(p0)
    dataqa set clear
    dataqa assert using "`L'", run(n1) baseline(b1) baseledger("`B'") pending(p1)
    assert !missing(r(n_pending_gates)) & r(n_pending_gates) == 1
    assert r(n_missing_base) == 0
    local U "`c(pwd)'/unnamed.dta"
    dataqa set ledger("`U'") run(u1)
    dataprobe, gatesonly isid(id) phase(p1)
    dataqa set clear
    dataqa assert using "`L'", run(n1) baseline(u1) baseledger("`U'") pending(p1)
    assert !missing(r(n_missing_base)) & r(n_missing_base) == 0
    * export of a masked one-row run: one row in the release copy
    local M "`c(pwd)'/mask.dta"
    dataqa set ledger("`M'") run(m1) maskrare mincell(5)
    dataprobe, gatesonly isid(id) name(alpha)
    dataqa set clear
    dataqa export using "`M'", run(m1) saving("ex.dta") replace
    use ex.dta, clear
    assert _N == 1
    assert dataset[1] == "alpha"
}
_ft `=_rc' "R4 one-row baseline: pending gate counted, unnamed baseline not missing; masked one-row export reopens with one row"

**# Cleanup

cd "`qa_dir'"
capture shell chmod -R u+w "`D'"
macro drop DATAMAP_DQ
sysdir set PLUS `"`_old_plus'"'
sysdir set PERSONAL `"`_old_personal'"'
discard
display as result "Results: $PASS/$TC passed, $FAIL failed"
display "RESULT: test_review_2026_11_30_followup tests=$TC pass=$PASS fail=$FAIL"
log close main
if $FAIL > 0 exit 1
