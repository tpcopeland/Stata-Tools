*! test_audit_2026_12_27_fixes.do -- Regression QA for 2026-12-27 skill-free audit fixes (v1.2.6)
*! Author: Timothy P Copeland, Karolinska Institutet
version 17.0
clear all
set more off
set varabbrev off
capture log close _all
log using "test_audit_2026_12_27_fixes.log", text replace name(_audit_2026_12_27)

if substr("`c(pwd)'", -3, .) != "/qa" {
    log close _audit_2026_12_27
    exit 198
}
local pkg_dir = substr("`c(pwd)'", 1, strlen("`c(pwd)'") - 3)
adopath ++ "`pkg_dir'"

local tests 0
local pass 0
local fail 0

tempfile _tmp_base
local _out_dir "`_tmp_base'_audit261227"
capture mkdir "`_out_dir'"

**# 1. tabcell: nlcom df(), lincom omitted/zero-SE, lincom small-SE eform detection
local ++tests
capture noisily {
    sysuse auto, clear
    quietly regress price mpg weight in 1/15
    quietly nlcom _b[mpg] / _b[weight], df(12)
    tempname T
    matrix `T' = r(table)
    local ll_ref = `T'[5, 1]
    local ul_ref = `T'[6, 1]
    tabcell est, nlcom digits(4)
    assert !missing(r(lb), r(ub), `ll_ref', `ul_ref')
    assert reldif(r(lb), `ll_ref') < 1e-9
    assert reldif(r(ub), `ul_ref') < 1e-9

    * lincom on omitted/base term must not fabricate 0.00 (0.00, 0.00)
    quietly regress price i.foreign mpg
    quietly lincom 0b.foreign
    capture tabcell est, lincom
    assert _rc == 459

    * lincom, or with tiny SE must still detect exponentiated scale
    clear
    set obs 20000
    set seed 12345
    gen byte x = mod(_n, 2)
    gen double p = invlogit(-6 + 0.1 * x)
    gen byte y = (runiform() < p)
    quietly logit y x
    quietly lincom _cons, or
    capture tabcell est, lincom eform
    assert _rc == 198
}
if _rc {
    local ++fail
    display as error "FAIL: 1. tabcell nlcom/lincom (rc=`=_rc')"
}
else {
    local ++pass
    display as result "PASS: 1. tabcell nlcom/lincom"
}

**# 2. effecttab: long models()/effect(), default frame refusal, multi-word frame, ologit margins, teffects no-space, addrow, cformat refcat
local ++tests
capture noisily {
    sysuse auto, clear
    quietly regress price i.foreign
    collect clear
    quietly collect: margins foreign
    tempname ef1
    local long_mdl "Unadjusted Mean Price Model Across Domestic and Foreign Cars"
    effecttab, models("`long_mdl'") frame(`ef1', replace)
    frame `ef1': assert c1[2] == "`long_mdl'"
    frame drop `ef1'

    * frame(default, replace) refused from non-default frame; default stays intact
    tempname workf
    frame copy default `workf'
    frame `workf' {
        capture effecttab, frame(default, replace)
        assert _rc == 198
        capture effecttab, eplotframe(default, replace)
        assert _rc == 198
    }
    frame default: assert _N == 74
    frame drop `workf'

    * multi-word frame(res replace) refused before writing files
    local f_bad "`_out_dir'/et_badframe.xlsx"
    capture erase "`f_bad'"
    capture effecttab, xlsx("`f_bad'") frame(res replace)
    assert _rc == 198
    capture confirm file "`f_bad'"
    assert _rc != 0

    * multi-equation margins after ologit succeeds without full
    sysuse auto, clear
    quietly ologit rep78 mpg foreign
    collect clear
    quietly collect: margins, dydx(mpg foreign)
    tempname ef2
    effecttab, frame(`ef2', replace)
    frame `ef2': assert _N >= 5
    frame drop `ef2'

    * teffects with no space between )( and abbreviated tvar
    clear
    set obs 100
    set seed 54321
    gen double x = rnormal()
    gen byte treatvar = (runiform() < invlogit(0.5 * x))
    gen double y = 1 + 2 * treatvar + 0.5 * x + rnormal()
    collect clear
    set varabbrev on
    quietly collect: teffects ipw (y)(treatv x)
    set varabbrev off
    tempname ef3
    effecttab, frame(`ef3', replace)
    frame `ef3': assert _N >= 3
    frame drop `ef3'

    * addrow extra values refused (r(198)), and $word preserved
    sysuse auto, clear
    quietly regress price i.foreign
    collect clear
    quietly collect: margins foreign
    capture effecttab, addrow("P trend" 0.03 0.05)
    assert _rc == 198
    tempname ef4
    effecttab, addrow("Cost (\$100)" 0.05) frame(`ef4', replace)
    frame `ef4': assert A[_N] == "Cost (\$100)"
    frame drop `ef4'
}
if _rc {
    local ++fail
    display as error "FAIL: 2. effecttab fixes (rc=`=_rc')"
}
else {
    local ++pass
    display as result "PASS: 2. effecttab fixes"
}

**# 3. regtab: prefix eform(OR)/level(), bootstrap eform regress, meglm ICC, coef quotes, cdisc, multi-word frame, long RE slope
local ++tests
capture noisily {
    sysuse auto, clear
    collect clear
    quietly collect: bootstrap, reps(10) seed(1) eform(OR) level(90): logit foreign mpg
    local b_or = exp(_b[mpg])
    tempname rf1 ep1
    regtab, frame(`rf1', replace) eplotframe(`ep1', replace)
    assert r(ci_level) == 90
    frame `ep1' {
        quietly summarize estimate if rowtype == "effect" & strpos(lower(label), "mileage") > 0
        assert r(N) == 1 & !missing(r(mean), `b_or')
        * Must NOT be double-exponentiated exp(OR)
        assert reldif(r(mean), `b_or') < 1e-6
    }
    frame drop `rf1' `ep1'

    * bootstrap, eform: regress -> labeled exp(b)
    collect clear
    quietly collect: bootstrap, reps(10) seed(1) eform: regress price mpg
    tempname rf2
    regtab, frame(`rf2', replace)
    frame `rf2': assert c1[3] == "exp(b)"
    frame drop `rf2'

    * meglm gaussian stats(icc)
    clear
    set obs 120
    set seed 777
    gen int grp = ceil(_n / 10)
    gen double u = rnormal() if mod(_n - 1, 10) == 0
    bysort grp (u): replace u = u[1]
    gen double x = rnormal()
    gen double y = 1 + 0.5 * x + u + rnormal()
    collect clear
    quietly collect: meglm y x || grp:
    quietly estat icc
    local icc_ref = r(icc2)
    tempname rf3
    regtab, stats(icc) frame(`rf3', replace)
    frame `rf3' {
        quietly count if strpos(lower(A), "icc") > 0 & strtrim(c1) != ""
        assert r(N) == 1
    }
    frame drop `rf3'

    * coef() with embedded double quotes, cdisc digits(2) and stats(e(N))
    sysuse auto, clear
    collect clear
    quietly collect: regress price mpg
    tempname rf4 rf5
    regtab, coef(`"Est "adj""') frame(`rf4', replace)
    frame `rf4': assert c1[3] == `"Est "adj""'
    frame drop `rf4'

    regtab, cdisc digits(2) stats(e(N)) frame(`rf5', replace)
    frame `rf5' {
        * 2 decimals, not 4, and only one N row (not duplicated)
        quietly count if strpos(c1, ".") > 0 & _n >= 4
        assert !missing(r(N)) & r(N) >= 1
        quietly count if inlist(strtrim(A), "N", "Observations")
        assert r(N) <= 1
    }
    frame drop `rf5'

    * multi-word frame(res flat) refused before file write
    local f_rbad "`_out_dir'/rt_badframe.xlsx"
    capture erase "`f_rbad'"
    capture regtab, xlsx("`f_rbad'") frame(res flat)
    assert _rc == 198
    capture confirm file "`f_rbad'"
    assert _rc != 0
}
if _rc {
    local ++fail
    display as error "FAIL: 3. regtab fixes (rc=`=_rc')"
}
else {
    local ++pass
    display as result "PASS: 3. regtab fixes"
}

**# 4. desctab: catrowperc+varlabplus, wtcompare alignment & missingsummary, N/ESS vars, smdpair comma, unquoted sdleft/iqrmiddle, csv+title, encode leak, headerperc, degenerate tests, cellreplace $
local ++tests
capture noisily {
    * catrowperc + varlabplus swap
    sysuse auto, clear
    gen byte highmpg = mpg > 20
    tempname df1
    desctab, by(foreign) vars(highmpg bin \ rep78 cat) catrowperc varlabplus frame(`df1', replace)
    frame `df1' {
        quietly count if strpos(factor, "highmpg") > 0 & strpos(factor, "column %") > 0
        assert r(N) == 1
        quietly count if strpos(factor, "Repair") > 0 & strpos(factor, "row %") > 0
        assert r(N) == 1
    }
    frame drop `df1'

    * wtcompare with wt==0 on middle category (no row shift) + missingsummary
    clear
    set obs 30
    gen byte grp = _n > 15
    gen byte stage = 1 if mod(_n, 3) == 1
    replace stage = 2 if mod(_n, 3) == 2
    replace stage = 3 if mod(_n, 3) == 0
    label define stglbl 1 "Early" 2 "Mid" 3 "Late"
    label values stage stglbl
    gen double w = cond(stage == 2, 0, 1)
    gen double x = _n
    replace x = . if _n == 2   // missing ONLY in w==0 row
    tempname df2
    desctab, by(grp) vars(stage cat \ x contn) wt(w) wtcompare wtn missingsummary frame(`df2', replace)
    frame `df2' {
        * Late row must keep Late crude counts (not shifted Mid counts)
        quietly count if strtrim(factor) == "Mid"
        assert r(N) == 1
        quietly count if strtrim(factor) == "Late"
        assert r(N) == 1
        * Missing row must appear because crude has 1 missing in grp 0
        quietly count if strtrim(factor) == "Missing"
        assert r(N) == 1
        gen long _ridx = _n
        quietly summarize _ridx if strtrim(factor) == "Missing"
        local mrow = r(min)
        drop _ridx
        assert strpos(Cr_0[`mrow'], "1") > 0
        assert Wt_0[`mrow'] == "0"
    }
    frame drop `df2'

    * Variables named N and ESS survive in r(table) and keep labels
    clear
    set obs 20
    gen byte grp = _n > 10
    gen double N = _n
    gen double ESS = _n * 2
    tempname df3 T3
    desctab, by(grp) vars(N contn \ ESS contn) frame(`df3', replace)
    matrix `T3' = r(table)
    assert rowsof(`T3') == 2
    frame `df3' {
        quietly count if factor == "N"
        assert r(N) == 1
        quietly count if factor == "ESS"
        assert r(N) == 1
    }
    frame drop `df3'

    * smdpair() with comma in quoted label, unquoted sdleft/iqrmiddle, csv+title, headerperc N= in label
    clear
    set obs 30
    gen byte arm = cond(_n <= 10, 1, cond(_n <= 20, 2, 3))
    label define armlbl 1 "Drug A, high (N=high)" 2 "Drug B" 3 "Placebo"
    label values arm armlbl
    gen double y = _n + arm
    local f_dcsv "`_out_dir'/dt_title.csv"
    capture erase "`f_dcsv'"
    tempname df4
    desctab y, by(arm) smd smdpair("Drug A, high (N=high)" "Placebo") ///
        sdleft(+/-) iqrmiddle(-) headerperc csv("`f_dcsv'") title("My CSV Title") ///
        frame(`df4', replace)
    confirm file "`f_dcsv'"
    frame `df4' {
        assert strpos(arm_1[1], "N=high") > 0
    }
    frame drop `df4'

    * encode must not leak __00000* value labels
    clear
    set obs 10
    gen str6 gstr = cond(_n <= 5, "Alpha", "Beta")
    gen str6 cstr = cond(mod(_n, 2) == 0, "Yes", "No")
    quietly label dir
    local lbl_before "`r(names)'"
    tempname df5
    desctab, by(gstr) vars(cstr cat) frame(`df5', replace)
    quietly label dir
    assert "`r(names)'" == "`lbl_before'"
    frame drop `df5'

    * degenerate constant y must not print "t(18)=     ." or "Chi2(2)=     ."
    clear
    set obs 18
    gen byte g3 = ceil(_n / 6)
    gen double consty = 5
    tempname df6
    desctab, by(g3) vars(consty contn \ consty conts) test statistic frame(`df6', replace)
    frame `df6' {
        quietly count if strpos(statistic, ".") > 0 & strpos(statistic, "= ") > 0
        assert r(N) == 0
    }
    frame drop `df6'

    * cellreplace() preserves $word
    sysuse auto, clear
    label var price "Income (\$USD)"
    tempname df7
    desctab price, by(foreign) cellreplace("Income (\$USD)" 1 "\$0") frame(`df7', replace)
    frame `df7' {
        quietly count if foreign_0 == "\$0"
        assert r(N) == 1
    }
    frame drop `df7'
}
if _rc {
    local ++fail
    display as error "FAIL: 4. desctab fixes (rc=`=_rc')"
}
else {
    local ++pass
    display as result "PASS: 4. desctab fixes"
}

**# 5. outtab: modellabels("$cost") and vce(cluster id) with missing id
local ++tests
capture noisily {
    clear
    set obs 80
    set seed 101
    gen int cid = ceil(_n / 4)
    replace cid = . in 1/2
    gen byte expo = mod(_n, 2)
    gen byte y = (runiform() < invlogit(-0.5 + 0.8 * expo))
    tempname of1
    outtab y, exposure(expo) estimator(poisson, irr vce(cluster cid)) ///
        modellabels("\$cost") frame(`of1', replace)
    frame `of1' {
        local _c3lab : variable label c3
        assert strpos(`"`macval(_c3lab)'"', "\$cost") == 1
        assert strpos(lower(c3[1]), "sample reduced") == 0
    }
    frame drop `of1'
}
if _rc {
    local ++fail
    display as error "FAIL: 5. outtab fixes (rc=`=_rc')"
}
else {
    local ++pass
    display as result "PASS: 5. outtab fixes"
}

**# 6. comptab: compact frame stat_ids, rownames quoted multi-word, relabel validation, forest pre-write check, >2045 footnote
local ++tests
capture noisily {
    sysuse auto, clear
    label var mpg "Low dose"
    label var weight "High dose"
    collect clear
    quietly collect: regress price mpg weight
    tempname r1 e1 c1 c2
    regtab, frame(`r1', replace) eplotframe(`e1', replace)
    comptab `r1', rows(1 2) compact frame(`c1', replace)
    frame `c1': local sids : char _dta[tabtools_statistic_ids]
    assert "`sids'" == "estimate_ci pvalue"

    * rownames() with quoted multi-word patterns in vertical mode
    comptab `r1', rownames(`""Low dose" "High dose""') frame(`c2', replace)
    frame `c2' {
        assert _N == 5
        assert strpos(A[4], "Low dose") > 0 & strpos(A[5], "High dose") > 0
    }
    frame drop `c2'

    * relabel non-integer / non-numeric refused with r(198)
    capture comptab `r1', rows(1) relabel(1.5 "X")
    assert _rc == 198
    capture comptab `r1', rows(1) relabel(foo "X")
    assert _rc == 198

    * forest with zero effect rows refused before writing csv
    local f_ctcsv "`_out_dir'/ct_noeff.csv"
    capture erase "`f_ctcsv'"
    collect clear
    quietly collect: regress price i.foreign
    tempname r2 e2
    regtab, frame(`r2', replace) eplotframe(`e2', replace)
    * row 1 is the factor heading (no effect row)
    capture comptab `r2', rows(1) csv("`f_ctcsv'") forest
    assert _rc == 2000
    capture confirm file "`f_ctcsv'"
    assert _rc != 0

    * multi-paragraph footnote > 2045 bytes preserved in CSV
    mata: st_local("bigp", 2200 * "a")
    local f_ctfn "`_out_dir'/ct_bigfn.csv"
    comptab `r1', rows(1) csv("`f_ctfn'") footnote("Para 1 \ `bigp'")
    python:
from pathlib import Path
from sfi import Macro
txt = Path(Macro.getLocal("f_ctfn")).read_text()
assert "a" * 2200 in txt
end
    frame drop `r1' `e1' `c1' `r2' `e2'
}
if _rc {
    local ++fail
    display as error "FAIL: 6. comptab fixes (rc=`=_rc')"
}
else {
    local ++pass
    display as result "PASS: 6. comptab fixes"
}

**# 7. stacktab: frames() digits(1), frames(\ f1) rc 198, title("High" vs "Low"), padded csv()
local ++tests
capture noisily {
    tempname sf1
    frame create `sf1'
    frame `sf1' {
        set obs 2
        gen str8 item = cond(_n == 1, "A", "B")
        gen double val = cond(_n == 1, 1.23456, 2.78912)
    }
    local f_st1 "`_out_dir'/st_digits.xlsx"
    local f_stcsv "`_out_dir'/st_digits.csv"
    stacktab using "`f_st1'", frames(`sf1' "Panel 1") sheet("S1") digits(1) ///
        csv("`f_stcsv'") title(`""High" vs "Low""')
    python:
import csv
from pathlib import Path
from sfi import Macro
txt = Path(Macro.getLocal("f_stcsv")).read_text()
assert "1.2" in txt and "1.23456" not in txt
rows = list(csv.reader(txt.splitlines()))
assert rows[0][0] == '"High" vs "Low"'
end
    capture stacktab using "`f_st1'", frames(\ `sf1') sheet("S2")
    assert _rc == 198
    frame drop `sf1'
}
if _rc {
    local ++fail
    display as error "FAIL: 7. stacktab fixes (rc=`=_rc')"
}
else {
    local ++pass
    display as result "PASS: 7. stacktab fixes"
}

**# 8. puttab: session workbook not erased on oversize refusal, boldrows in Markdown, zebra+headershade+no _tt_zr clobber, totalrow $, nformat/frame validation
local ++tests
capture noisily {
    * boldrows in Markdown
    clear
    set obs 3
    gen str6 item = "Row" + string(_n)
    gen double val = _n * 10
    local f_pmd "`_out_dir'/pt_bold.md"
    puttab item val, markdown("`f_pmd'") boldrows(2)
    python:
from pathlib import Path
from sfi import Macro
txt = Path(Macro.getLocal("f_pmd")).read_text()
assert "**Row2**" in txt
end

    * nformat(%12.50f) and multi-word frame(f1 f2) refused
    local f_px "`_out_dir'/pt_val.xlsx"
    capture puttab item val using "`f_px'", nformat(%12.50f)
    assert _rc == 198
    tempname pf1 pf2
    frame create `pf1'
    frame create `pf2'
    capture puttab using "`f_px'", frame(`pf1' `pf2')
    assert _rc == 198
    frame drop `pf1' `pf2'

    * zebra must not overwrite caller Mata _tt_zr
    mata: _tt_zr = 42
    puttab item val using "`f_px'", sheet("Z1") zebra headershade
    mata: assert(_tt_zr == 42)
    mata: mata drop _tt_zr

    * session workbook not erased when oversize cell is refused
    local f_sess "`_out_dir'/pt_sess.xlsx"
    puttab item val using "`f_sess'", sheet("Orig")
    tabtools set workbook "`f_sess'"
    clear
    set obs 1
    gen strL big = ""
    mata: st_sstore(1, "big", 33000 * "x")
    capture puttab big, sheet("Bad")
    assert _rc == 198
    confirm file "`f_sess'"
    tabtools set workbook clear
}
if _rc {
    local ++fail
    display as error "FAIL: 8. puttab fixes (rc=`=_rc')"
}
else {
    local ++pass
    display as result "PASS: 8. puttab fixes"
}

**# 9. survtab: decimal/scientific times(), string by() no label leak, addrow $, export-fail preserves e(sample) & r(ci_level) & frame
local ++tests
capture noisily {
    clear
    set obs 40
    set seed 202
    gen double t = -ln(runiform()) * 2 + 0.05
    gen byte d = (runiform() < 0.7)
    gen str6 arm = cond(_n <= 20, "Drug", "Ctrl")
    gen double x = rnormal()
    gen double y = 1 + x + rnormal()
    quietly regress y x
    quietly stset t, failure(d)
    quietly label dir
    local lbl_b "`r(names)'"
    tempname sf_out
    survtab, times(0.5 1.5 1e-2) by(arm) addrow("Cost (\$USD)" "\$1" "\$2") frame(`sf_out', replace)
    assert r(ci_level) == c(level)
    quietly label dir
    assert "`r(names)'" == "`lbl_b'"
    frame `sf_out': assert c1[_N] == "Cost (\$USD)"
    * Export failure must not overwrite existing frame and must keep e(sample)
    frame `sf_out': local orig_N = _N
    capture survtab, times(0.5 1.5) frame(`sf_out', replace) xlsx("/nonexistent_dir_xyz/no.xlsx")
    assert _rc != 0
    assert r(ci_level) == c(level)
    frame `sf_out': assert _N == `orig_N'
    quietly count if e(sample)
    assert r(N) == 40
    frame drop `sf_out'
}
if _rc {
    local ++fail
    display as error "FAIL: 9. survtab fixes (rc=`=_rc')"
}
else {
    local ++pass
    display as result "PASS: 9. survtab fixes"
}

**# 10. ratetab & stratetab: saving() $ label, title()rateratio refusal, unitlabel quotes, stratetab outlabels(\ \) & system missing .
local ++tests
capture noisily {
    clear
    set obs 20
    gen byte grp = mod(_n, 2)
    label define glbl 0 "Ctrl (\$0)" 1 "Trt (\$100)"
    label values grp glbl
    gen byte ev = mod(_n, 3) == 0
    gen double pt = 2.5
    local f_rsav "`_out_dir'/rt_save.dta"
    ratetab grp, events(ev) exposure(pt) unitlabel(`"1,000 "PY""') saving("`f_rsav'", replace)
    tempname rf_chk
    frame create `rf_chk'
    frame `rf_chk' {
        use "`f_rsav'", clear
        local l0 : label glbl 0
        local l1 : label glbl 1
        assert `"`macval(l0)'"' == "Ctrl (\$0)"
        assert `"`macval(l1)'"' == "Trt (\$100)"
    }
    frame drop `rf_chk'

    * title(Rates)rateratio must be refused
    capture ratetab grp, events(ev) exposure(pt) title(Rates)rateratio
    assert _rc == 198

    * stratetab refuses outlabels("A \ \ B") and handles unitlabel quotes in xlsx and system missing .
    clear
    set obs 3
    gen byte cat = _n
    replace cat = . in 3
    label define clbl 1 "Low" 2 "High"
    label values cat clbl
    gen double _D = 5
    gen double _Y = 100
    gen double _Rate = 0.05
    gen double _Lower = 0.02
    gen double _Upper = 0.11
    local f_stf_base "`_out_dir'/st_in"
    save "`f_stf_base'.dta", replace
    capture stratetab, using("`f_stf_base'") outcomes(1) outlabels("A \ \ B")
    assert _rc == 198
    local f_stx "`_out_dir'/st_q.xlsx"
    stratetab, using("`f_stf_base'") outcomes(1) level(95) unitlabel(`"1,000 "PY""') xlsx("`f_stx'") sheet("Rates")
    confirm file "`f_stx'"
}
if _rc {
    local ++fail
    display as error "FAIL: 10. ratetab & stratetab fixes (rc=`=_rc')"
}
else {
    local ++pass
    display as result "PASS: 10. ratetab & stratetab fixes"
}

**# 11. Core helpers & writers: csv r() + "', latex "' + \\%, markdown blank footnote + trailing #, collect_render suffix/multi-word/decimal/order, texopts preamble, dp comma, fvterm_atrow
local ++tests
capture noisily {
    * _tabtools_csv_write preserves caller r() and handles "' in title
    clear
    set obs 2
    gen str10 a = "Row" + string(_n)
    gen double b = _n
    quietly summarize b
    local r_mean_before = r(mean)
    local f_cw "`_out_dir'/cw_test.csv"
    mata: st_local("_t_q", "Drug A" + char(39) + "s " + char(34) + "high" + char(34) + " dose")
    _tabtools_csv_write using "`f_cw'", title(`"`macval(_t_q)'"')
    assert r(mean) == `r_mean_before'

    * _tabtools_latex_write handles quotes in title and \\% comments in preamble
    local f_lw "`_out_dir'/lw_test.tex"
    _tabtools_latex_write using "`f_lw'", title(`"`macval(_t_q)'"') headerstart(1) datastart(2)
    confirm file "`f_lw'"
    local f_lw2 "`_out_dir'/lw_bs_comment.tex"
    python:
from pathlib import Path
from sfi import Macro
Path(Macro.getLocal("f_lw2")).write_text(
    "\\documentclass{article}\n"
    "\\usepackage{array}\\\\% \\usepackage{booktabs}\n"
    "\\begin{document}\n"
    "Hello\n"
    "\\end{document}\n"
)
end
    _tabtools_latex_write using "`f_lw2'", append headerstart(1) datastart(2)
    python:
from pathlib import Path
from sfi import Macro
txt = Path(Macro.getLocal("f_lw2")).read_text()
assert "\n\\usepackage{booktabs}\n" in txt
end

    * _tabtools_markdown_write suppresses whitespace-only footnote and escapes trailing # in title
    local f_mw "`_out_dir'/mw_test.md"
    _tabtools_markdown_write using "`f_mw'", title("Model #") footnote("   ") headerstart(1) datastart(2)
    python:
from pathlib import Path
from sfi import Macro
txt = Path(Macro.getLocal("f_mw")).read_text()
assert "### Model \\#" in txt
assert "\n**\n" not in txt and not txt.rstrip().endswith("**")
end

    * _tabtools_texopts accepts preamble() containing centering/none
    _tabtools_texopts `"preamble("\setlength{\tabcolsep}{4pt} % centering none")"'
    assert r(npreamble) == 1

    * _tabtools_levels under set dp comma
    clear
    set obs 2
    gen double x = cond(_n == 1, 1.0000000000001, 2.5)
    set dp comma
    capture noisily _tabtools_levels x, local(_lv_dp)
    local dp_rc = _rc
    set dp period
    assert `dp_rc' == 0
    assert strpos("`_lv_dp'", "p+") == 0

    * _tabtools_collect_render: suffix-colliding dims, multi-word levels, decimal level 0.5, explicit rowlevels order
    clear
    set obs 6
    gen byte age_grp = cond(_n <= 3, 1, 2)
    gen byte grp = mod(_n, 3) + 1
    gen double dec = cond(mod(_n, 2) == 0, 0.5, 1.5)
    gen str12 mword = cond(_n <= 3, "AMC Concord", "AMC Pacer")
    collect clear
    quietly collect: table age_grp grp
    preserve
    _tabtools_collect_render, type(desctab) rowdim(age_grp) coldim(grp) results(frequency)
    assert _N >= 6
    restore
    collect clear
    quietly collect: table dec
    preserve
    _tabtools_collect_render, type(desctab) rowdim(dec) results(frequency)
    assert _N == 5
    restore
    collect clear
    quietly collect: table mword
    preserve
    _tabtools_collect_render, type(desctab) rowdim(mword) results(frequency)
    assert _N == 5
    assert A[3] == "AMC Concord" & A[4] == "AMC Pacer"
    restore
    collect clear
    quietly collect: table grp
    preserve
    _tabtools_collect_render, type(desctab) rowdim(grp) rowlevels(3 1 2) results(frequency)
    assert A[3] == "3" & A[4] == "1" & A[5] == "2"
    restore
}
if _rc {
    local ++fail
    display as error "FAIL: 11. core helpers & writers (rc=`=_rc')"
}
else {
    local ++pass
    display as result "PASS: 11. core helpers & writers"
}

capture shell rm -rf "`_out_dir'"
display "RESULT: test_audit_2026_12_27_fixes tests=`tests' pass=`pass' fail=`fail'"
log close _audit_2026_12_27
if `fail' exit 1
