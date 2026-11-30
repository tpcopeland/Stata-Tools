* test_kmplot_byorder_exact.do
* byorder() maps each typed level to the by() level with exactly that value.
* numlist rounds what it returns (1.000000000000002 comes back as 1), so
* through 1.0.2 byorder(1.000000000000002) put level 1 first at rc 0, and two
* distinct double levels could not both be listed.
* Author: Timothy P Copeland, Karolinska Institutet
* Created: 2026-11-30
*
*   X1  byorder(1.000000000000002) puts that level first: label and landmark
*   X2  both near-equal double levels can be listed, in either order
*   X3  levels 1.000000000000001 and 1.000000000000002: exact request works;
*       an inexact one names the levels in full, and typing that works
*   X4  repeats of one exact level are refused
*   X5  positive controls: integer, float typed in decimal, ranges
*   X6  ranges must be whole numbers; double levels are not matched at
*       float precision

clear all
version 16.0
set varabbrev off
set linesize 255
local qa_dir "`c(pwd)'"
quietly do "`qa_dir'/_kmplot_qa_common.do"
quietly do "`qa_dir'/_kmplot_qa_cifsupport.do"
_kmplot_qa_bootstrap
_kmqa_init
global TABTOOLS_set_smallcells ""

* Two arms of four records.  The oracle S(2) per arm comes from sts.
capture program drop _kmbx_data
program define _kmbx_data
    version 16.0
    args lo hi
    clear
    quietly set obs 8
    quietly generate t = _n
    quietly generate d = mod(_n, 3) != 0
    quietly generate double arm = cond(_n <= 4, `lo', `hi')
    quietly stset t, failure(d)
end

* r(s_lo) and r(s_hi): Kaplan-Meier S(2) of the first and last four records
capture program drop _kmbx_oracle
program define _kmbx_oracle, rclass
    version 16.0
    tempvar s1 s2
    quietly sts generate `s1' = s if _n <= 4
    quietly sts generate `s2' = s if _n > 4
    quietly summarize `s1' if _t <= 2 & _n <= 4, meanonly
    return scalar s_lo = r(min)
    quietly summarize `s2' if _t <= 2 & _n > 4, meanonly
    return scalar s_hi = cond(r(N) == 0, 1, r(min))
end

**## X1 byorder(1.000000000000002) puts that level first: label and landmark together
capture noisily {
    _kmbx_data 1 1.000000000000002
    _kmbx_oracle
    local s_lo = r(s_lo)
    local s_hi = r(s_hi)
    assert abs(`s_lo' - .5) < 1e-12 & abs(`s_hi' - 1) < 1e-12
    kmplot, by(arm) byorder(1.000000000000002) landmark(2) nodraw
    local lbl `"`r(group_labels)'"'
    tempname L
    matrix `L' = r(landmarks)
    display `"labels: `lbl'"'
    matrix list `L'
    assert strpos(`"`lbl'"', "arm=1.000000000000002") == 1
    assert `L'[1, 1] == 1
    assert abs(`L'[1, 3] - `s_hi') < 1e-12
    assert abs(`L'[2, 3] - `s_lo') < 1e-12
    * the same request through the drawn data agrees
    kmplot, by(arm) byorder(1.000000000000002) landmark(2) nodraw ///
        saving("`c(tmpdir)'/kmbx_x1", replace)
    preserve
    use "`c(tmpdir)'/kmbx_x1", clear
    quietly summarize estimate if group == 1 & time <= 2, meanonly
    assert abs(r(min) - `s_hi') < 1e-12
    assert strpos(group_label, "1.000000000000002") > 0 if group == 1
    restore
}
_kmqa_record, name("X1 byorder(1.000000000000002): that arm is first in label and landmark") rc(`=_rc')

**## X2 both near-equal double levels can be listed, in either order
capture noisily {
    _kmbx_data 1 1.000000000000002
    _kmbx_oracle
    local s_lo = r(s_lo)
    local s_hi = r(s_hi)
    tempname L
    kmplot, by(arm) byorder(1 1.000000000000002) landmark(2) nodraw
    matrix `L' = r(landmarks)
    assert abs(`L'[1, 3] - `s_lo') < 1e-12 & abs(`L'[2, 3] - `s_hi') < 1e-12
    assert strpos(`"`r(group_labels)'"', "arm=1 ") == 1
    kmplot, by(arm) byorder(1.000000000000002 1) landmark(2) nodraw
    matrix `L' = r(landmarks)
    assert abs(`L'[1, 3] - `s_hi') < 1e-12 & abs(`L'[2, 3] - `s_lo') < 1e-12
    assert strpos(`"`r(group_labels)'"', "arm=1.000000000000002") == 1
}
_kmqa_record, name("X2 byorder() lists both near-equal double levels in either order") rc(`=_rc')

**## X3 levels 1.000000000000001 and 1.000000000000002
capture noisily {
    _kmbx_data 1.000000000000001 1.000000000000002
    _kmbx_oracle
    local s_lo = r(s_lo)
    local s_hi = r(s_hi)
    tempname L
    kmplot, by(arm) byorder(1.000000000000002) landmark(2) nodraw
    matrix `L' = r(landmarks)
    assert abs(`L'[1, 3] - `s_hi') < 1e-12 & abs(`L'[2, 3] - `s_lo') < 1e-12
    assert strpos(`"`r(group_labels)'"', "arm=1.000000000000002") == 1
    * 1 is neither level: refused, naming both levels in full
    _kmqa_expect, rc(198) cmd(kmplot, by(arm) byorder(1) landmark(2) nodraw) ///
        text("byorder(): 1 is not a level" "1.0000000000000011" "1.000000000000002")
    * typing the first named level as shown selects that level
    kmplot, by(arm) byorder(1.0000000000000011) landmark(2) nodraw
    matrix `L' = r(landmarks)
    assert abs(`L'[1, 3] - `s_lo') < 1e-12 & abs(`L'[2, 3] - `s_hi') < 1e-12
}
_kmqa_record, name("X3 exact request between 1.000000000000001 and ...002; inexact one names levels in full") rc(`=_rc')

**## X4 repeats of one exact level are refused
capture noisily {
    _kmbx_data 1 1.000000000000002
    _kmqa_expect, rc(198) cmd(kmplot, by(arm) byorder(1 1.0) nodraw) text("already listed")
    _kmqa_expect, rc(198) cmd(kmplot, by(arm) byorder(1.000000000000002 1.000000000000002) nodraw) ///
        text("already listed")
}
_kmqa_record, name("X4 a level listed twice is refused (r(198))") rc(`=_rc')

**## X5 positive controls: integer by(), float by() typed in decimal, ranges
capture noisily {
    sysuse cancer, clear
    quietly stset studytime, failure(died)
    kmplot, by(drug) nodraw
    local dflt `"`r(group_labels)'"'
    display `"default: `dflt'"'
    kmplot, by(drug) byorder(3 1 2) nodraw
    local plain `"`r(group_labels)'"'
    display `"3 1 2: `plain'"'
    assert `"`plain'"' != `"`dflt'"'
    * the same order through numlist ranges and commas
    kmplot, by(drug) byorder(3 1/2) nodraw
    assert `"`r(group_labels)'"' == `"`plain'"'
    kmplot, by(drug) byorder(3, 1, 2) nodraw
    assert `"`r(group_labels)'"' == `"`plain'"'
    kmplot, by(drug) byorder(3/1) nodraw
    local rev `"`r(group_labels)'"'
    kmplot, by(drug) byorder(3 2 1) nodraw
    assert `"`r(group_labels)'"' == `"`rev'"'
    * a float by() is matched at float precision when typed in decimal
    quietly generate float fv = cond(drug == 1, .1, cond(drug == 2, .2, .3))
    kmplot, by(fv) byorder(.2 .1) landmark(10) nodraw
    tempname L
    matrix `L' = r(landmarks)
    quietly sts generate s_fv = s if drug == 2
    quietly summarize s_fv if drug == 2 & _t <= 10, meanonly
    assert abs(`L'[1, 3] - r(min)) < 1e-12
}
_kmqa_record, name("X5 positive controls: integer, ranges, commas, float typed in decimal") rc(`=_rc')

**## X6 ranges must be whole numbers; double levels need the exact value
capture noisily {
    sysuse cancer, clear
    quietly stset studytime, failure(died)
    quietly generate double dv = cond(drug == 1, 1, cond(drug == 2, 1.000000000000002, 3))
    * a range read through numlist could be rounded: refused
    _kmqa_expect, rc(198) cmd(kmplot, by(dv) byorder(1.000000000000002 3/3) nodraw) text("whole number")
    _kmqa_expect, rc(198) cmd(kmplot, by(dv) byorder(.5(.5)1) nodraw) text("whole number")
    * whole-number ranges still work on the double variable
    kmplot, by(dv) byorder(3/3) nodraw
    assert strpos(`"`r(group_labels)'"', "dv=3") == 1
    * a double level is not matched at float precision
    quietly generate double d3 = cond(drug == 1, .1, cond(drug == 2, .1 * 3, .5))
    _kmqa_expect, rc(198) cmd(kmplot, by(d3) byorder(.3) nodraw) ///
        text("not a level" ".30000000000000004")
    kmplot, by(d3) byorder(0.30000000000000004) landmark(10) nodraw
    tempname L
    matrix `L' = r(landmarks)
    quietly sts generate s_d3 = s if drug == 2
    quietly summarize s_d3 if drug == 2 & _t <= 10, meanonly
    assert abs(`L'[1, 3] - r(min)) < 1e-12
    * an absent value names no level
    _kmqa_expect, rc(198) cmd(kmplot, by(drug) byorder(7) nodraw) text("is not a level")
}
_kmqa_record, name("X6 non-integer ranges refused; double levels need the exact value") rc(`=_rc')

capture erase "`c(tmpdir)'/kmbx_x1.dta"
_kmqa_finish, suite("test_kmplot_byorder_exact")
