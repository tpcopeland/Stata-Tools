* test_kmplot_v106.do
* Regression tests for kmplot 1.0.6: literal riskmask text, suboption-only
* xlabel() without tmax(), nonnegative timepoints(), risk-table title/separator
* geometry, and color opacity-before-intensity stripping
* Author: Timothy P Copeland, Karolinska Institutet
* Created: 2026-12-27

clear all
version 16.0
set varabbrev off
local qa_dir "`c(pwd)'"
quietly do "`qa_dir'/_kmplot_qa_common.do"
quietly do "`qa_dir'/_kmplot_qa_cifsupport.do"
_kmplot_qa_bootstrap
_kmqa_init
global TABTOOLS_set_smallcells ""

* Count SVG <text> elements matching global `global' (exact or substring).
capture program drop _v106_svgcount
program define _v106_svgcount, rclass
    version 16.0
    syntax using/, GLOBAL(name) [EXACT(integer 1)]
    mata: _v106_count(st_local("using"), st_global(st_local("global")), strtoreal(st_local("exact")))
    return scalar n = scalar(_v106_n)
end
capture mata: mata drop _v106_count()
mata:
void _v106_count(string scalar fn, string scalar want, real scalar exact)
{
    string colvector L
    string scalar s, t
    real scalar i, n, p, q
    L = cat(fn)
    n = 0
    want = subinstr(subinstr(subinstr(want, "&", "&amp;"), "<", "&lt;"), ">", "&gt;")
    for (i = 1; i <= rows(L); i++) {
        s = L[i]
        if (!strpos(s, "<text ")) continue
        p = strpos(s, ">")
        q = strpos(s, "</text>")
        if (p == 0 | q <= p) continue
        t = substr(s, p + 1, q - p - 1)
        if (exact) n = n + (t == want)
        else n = n + (strpos(t, want) > 0)
    }
    st_numscalar("_v106_n", n)
}
end

**## V106_1: riskmask(, text()) keeps macro characters, quotes, commas, spaces literal
capture noisily {
    sysuse cancer, clear
    quietly stset studytime, failure(died)
    global V106_G "EXPANDED"
    tempfile svgbase
    local svg "`svgbase'.svg"

    mata: st_local("m1", "x" + char(36) + "V106_G")
    kmplot, by(drug) risktable riskmask(5, text(`"`macval(m1)'"')) ///
        export("`svg'", replace) name(v106_m1, replace)
    mata: st_global("V106_S", "x" + char(36) + "V106_G")
    _v106_svgcount using "`svg'", global(V106_S)
    assert r(n) >= 1 & r(n) < .
    global V106_S "EXPANDED"
    _v106_svgcount using "`svg'", global(V106_S) exact(0)
    assert r(n) == 0

    mata: st_local("m2", "x" + char(96) + "tick")
    kmplot, by(drug) risktable riskmask(5, text(`"`macval(m2)'"')) ///
        export("`svg'", replace) name(v106_m2, replace)
    mata: st_global("V106_S", "x" + char(96) + "tick")
    _v106_svgcount using "`svg'", global(V106_S)
    assert r(n) >= 1 & r(n) < .

    mata: st_local("m3", "<5, n" + char(34) + "*")
    kmplot, by(drug) risktable riskmask(5, text(`"`macval(m3)'"')) ///
        export("`svg'", replace) name(v106_m3, replace)
    mata: st_global("V106_S", "<5, n" + char(34) + "*")
    _v106_svgcount using "`svg'", global(V106_S)
    assert r(n) >= 1 & r(n) < .

    capture erase "`svg'"
    macro drop V106_G V106_S
}
_kmqa_record, name("V106_1 riskmask(, text()) preserves $, backtick, quote, comma literally") rc(`=_rc')

**## V106_2: risktable + timepoints() + xlabel(, angle(45)) without tmax() aligns labels and drops duplicate ticks
capture noisily {
    sysuse cancer, clear
    quietly stset studytime, failure(died)
    tempfile svgbase
    local svg "`svgbase'.svg"

    kmplot, by(drug) risktable timepoints(0 6 12 18 24 30) xlabel(, angle(45)) ///
        export("`svg'", replace) name(v106_xl, replace)
    assert "`r(timepoints)'" == "0 6 12 18 24 30"

    preserve
    _kmqa_svgtext using "`svg'"
    * Visible rotated x-axis labels must be the exact timepoints (0 6 12 18 24 30)
    quietly keep if vis == 1 & rot == 1
    quietly gen double val = real(txt)
    quietly keep if !missing(val)
    sort val
    assert _N == 6
    local got ""
    forvalues i = 1/6 {
        local got "`got' `=val[`i']'"
    }
    assert strtrim("`got'") == "0 6 12 18 24 30"
    restore

    * Check that main panel invisible labels match the same 6 positions
    preserve
    _kmqa_svgtext using "`svg'"
    quietly keep if vis == 0 & rot == 1
    quietly gen double val = real(txt)
    quietly keep if !missing(val)
    sort val
    assert _N == 6
    restore

    capture erase "`svg'"
}
_kmqa_record, name("V106_2 risktable + timepoints() + xlabel(, angle(45)) without tmax() aligns") rc(`=_rc')

**## V106_3: risktable + xlabel(, angle(45)) without timepoints()/tmax() uses auto grid; #5/minmax/none still refused
capture noisily {
    sysuse cancer, clear
    quietly stset studytime, failure(died)
    kmplot, by(drug) risktable xlabel(, angle(45)) nodraw name(v106_xlauto, replace)
    assert r(n_timepoints) >= 2
    foreach bad in "#5" "minmax" "none" {
        _kmqa_expect, rc(198) cmd(kmplot, by(drug) risktable xlabel(`bad') nodraw) text("xlabel()")
    }
}
_kmqa_record, name("V106_3 risktable + xlabel(, subopts) uses auto grid; #5/minmax/none refused") rc(`=_rc')

**## V106_4: negative timepoints() and negative xlabel() with risktable/risksaving() refused (rc=198)
capture noisily {
    sysuse cancer, clear
    quietly stset studytime, failure(died)
    tempfile rf
    _kmqa_expect, rc(198) cmd(kmplot, by(drug) risktable timepoints(-5 0 10) nodraw) text("nonnegative")
    _kmqa_expect, rc(198) cmd(kmplot, by(drug) risksaving("`rf'", replace) timepoints(-1 0 5) nodraw) text("nonnegative")
    _kmqa_expect, rc(198) cmd(kmplot, by(drug) risktable xlabel(-5 0 10 20) nodraw) text("nonnegative")
}
_kmqa_record, name("V106_4 negative timepoints() and xlabel() refused with rc=198") rc(`=_rc')

**## V106_5: single-line xtitle() sits closer to x-axis labels than to separator rule
capture noisily {
    sysuse cancer, clear
    quietly stset studytime, failure(died)
    tempfile svgbase
    local svg "`svgbase'.svg"

    kmplot, by(drug) risktable timepoints(0 10 20 30) ///
        xlabel(0 "ZERO" 10 "TEN" 20 "TWENTY" 30 "THIRTY") ///
        export("`svg'", replace) name(v106_xt1, replace)

    local axis_y = .
    local title_y = .
    local title_fs = .
    local sep_y = .
    local risk_y = .
    tempname fh
    file open `fh' using "`svg'", read text
    file read `fh' line
    while r(eof) == 0 {
        if strpos(`"`line'"', ">ZERO</text>") & strpos(`"`line'"', "opacity:0.00") == 0 {
            if regexm(`"`line'"', `" y="([0-9.]+)""') local axis_y = real(regexs(1))
        }
        if strpos(`"`line'"', ">Analysis time</text>") {
            if regexm(`"`line'"', `" y="([0-9.]+)""') local title_y = real(regexs(1))
            if regexm(`"`line'"', "font-size:([0-9.]+)px") local title_fs = real(regexs(1))
        }
        if strpos(`"`line'"', "stroke:#808080") {
            if regexm(`"`line'"', `" y1="([0-9.]+)""') local sep_y = real(regexs(1))
        }
        if strpos(`"`line'"', ">20</text>") & strpos(`"`line'"', "opacity:0.00") == 0 {
            if regexm(`"`line'"', `" y="([0-9.]+)""') local risk_y = real(regexs(1))
        }
        file read `fh' line
    }
    file close `fh'

    assert !missing(`axis_y', `title_y', `title_fs', `sep_y', `risk_y')
    assert `axis_y' < `title_y' - 0.72 * `title_fs'
    assert `title_y' < `sep_y'
    assert `sep_y' < `risk_y'
    assert (`title_y' - 0.72 * `title_fs' - `axis_y') < (`sep_y' - `title_y')
    assert (`title_y' - `axis_y') < (`risk_y' - `title_y')
    capture erase "`svg'"
}
_kmqa_record, name("V106_5 single-line xtitle() closer to tick labels than separator") rc(`=_rc')

**## V106_6: multiline xtitle() clears the horizontal separator rule cleanly
capture noisily {
    sysuse cancer, clear
    quietly stset studytime, failure(died)
    tempfile svgbase
    local svg "`svgbase'.svg"

    kmplot, by(drug) risktable timepoints(0 10 20 30) ///
        xtitle("Analysis time" "(months)") ///
        export("`svg'", replace) name(v106_xt2, replace)

    local line1_y = .
    local line2_y = .
    local sep_y = .
    local fs2 = .
    tempname fh
    file open `fh' using "`svg'", read text
    file read `fh' line
    while r(eof) == 0 {
        if strpos(`"`line'"', ">Analysis time</text>") {
            if regexm(`"`line'"', `" y="([0-9.]+)""') local line1_y = real(regexs(1))
        }
        if strpos(`"`line'"', ">(months)</text>") {
            if regexm(`"`line'"', `" y="([0-9.]+)""') local line2_y = real(regexs(1))
            if regexm(`"`line'"', "font-size:([0-9.]+)px") local fs2 = real(regexs(1))
        }
        if strpos(`"`line'"', "stroke:#808080") {
            if regexm(`"`line'"', `" y1="([0-9.]+)""') local sep_y = real(regexs(1))
        }
        file read `fh' line
    }
    file close `fh'

    assert !missing(`line1_y', `line2_y', `sep_y', `fs2')
    assert `line1_y' < `line2_y'
    * Second line baseline sits cleanly above the separator rule
    assert `line2_y' + 0.20 * `fs2' < `sep_y'
    capture erase "`svg'"
}
_kmqa_record, name("V106_6 multiline xtitle() clears separator rule cleanly") rc(`=_rc')

**## V106_7: xtitle("") omits title and keeps separator between ticks and risk counts
capture noisily {
    sysuse cancer, clear
    quietly stset studytime, failure(died)
    tempfile svgbase
    local svg "`svgbase'.svg"

    kmplot, by(drug) risktable xtitle("") export("`svg'", replace) name(v106_xt0, replace)
    global V106_S "Analysis time"
    _v106_svgcount using "`svg'", global(V106_S)
    assert r(n) == 0
    macro drop V106_S

    local sep_y = .
    tempname fh
    file open `fh' using "`svg'", read text
    file read `fh' line
    while r(eof) == 0 {
        if strpos(`"`line'"', "stroke:#808080") {
            if regexm(`"`line'"', `" y1="([0-9.]+)""') local sep_y = real(regexs(1))
        }
        file read `fh' line
    }
    file close `fh'
    assert !missing(`sep_y')
    capture erase "`svg'"
}
_kmqa_record, name("V106_7 empty xtitle() suppresses title and keeps separator") rc(`=_rc')

**## V106_8: separator right endpoint matches main x-axis spine (no overhang into plot_margin_right)
capture noisily {
    sysuse cancer, clear
    quietly stset studytime, failure(died)
    tempfile svgbase
    local svg "`svgbase'.svg"

    kmplot, by(drug) risktable riskevents tmax(35) timepoints(0 5 10 15 20 25 30 35) ///
        export("`svg'", replace) name(v106_sep, replace)

    local sep_x1 = .
    local sep_x2 = .
    local xaxis_x2 = .
    local xaxis_len = 0
    tempname fh
    file open `fh' using "`svg'", read text
    file read `fh' line
    while r(eof) == 0 {
        if strpos(`"`line'"', "<line ") & ///
            regexm(`"`line'"', `"x1="([0-9.]+)" y1="([0-9.]+)" x2="([0-9.]+)" y2="([0-9.]+)""') {
            local lx1 = real(regexs(1))
            local ly1 = real(regexs(2))
            local lx2 = real(regexs(3))
            local ly2 = real(regexs(4))
            if strpos(`"`line'"', "stroke:#808080") & abs(`ly1' - `ly2') < 0.01 {
                local sep_x1 = `lx1'
                local sep_x2 = `lx2'
            }
            else if abs(`ly1' - `ly2') < 0.01 & (`lx2' - `lx1') > `xaxis_len' {
                local xaxis_len = `lx2' - `lx1'
                local xaxis_x2 = `lx2'
            }
        }
        file read `fh' line
    }
    file close `fh'

    assert !missing(`sep_x1', `sep_x2', `xaxis_x2')
    assert abs(`sep_x2' - `xaxis_x2') < 2
    capture erase "`svg'"
}
_kmqa_record, name("V106_8 separator right endpoint matches main x-axis spine") rc(`=_rc')

**## V106_9: colors() with opacity before intensity works with ci bands
capture noisily {
    sysuse cancer, clear
    quietly stset studytime, failure(died)
    kmplot, by(drug) ci colors("navy%50*0.8" "maroon" "black") nodraw name(v106_col, replace)
    assert r(ci) == 1
}
_kmqa_record, name("V106_9 colors() opacity-before-intensity stripped cleanly for ci bands") rc(`=_rc')

_kmqa_finish, suite("test_kmplot_v106")
