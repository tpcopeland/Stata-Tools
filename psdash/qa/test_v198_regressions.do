* test_v198_regressions.do -- v1.9.8 bug fixes and visual/layout contracts
* Author: Timothy P Copeland, Karolinska Institutet
*
* Covers:
*   T1: Excel decimal number formats (balance, weights, overlap, support, report)
*       and infinite VR (.a -> "inf") preservation
*   T2: Quiet _psdash_export_kv export (no "file ... saved" console spam)
*   T3: strategies() folds [pweight=]/[iweight=] from logit/teffects and refuses [fweight=]
*   T4: matched Love plot labels its legend "Matched" instead of "Unadjusted"
*   T5: _psdash_pstyles rightmost scheme() precedence in graphoptions()
*   T6: Aligned weight histogram bins across arms (binary and multi-group)
*   T7: Constant weights histogram centers bar at w=1 inside labelled x-axis
*   T8: Dashboard and multi-group graph layout contracts (colfirst, small/vsmall
*       notes, wrapped y-titles, Observed arm / GPS:, outer > panel title size,
*       dodged strategies() markers)
*   T9: Multi-group balance N (Group ...): header alignment

version 16.0
clear all
capture log close _all
log using test_v198_regressions.log, replace nomsg
do "`c(pwd)'/_psdash_bootstrap.do"

local tests = 0
local pass = 0
local fail = 0
local failed ""

local outdir "`_qa_sysroot'/v198"
capture mkdir "`outdir'"

local sch "s2color"
capture findfile scheme-white_tableau.scheme
if _rc {
    local tc_dir = substr("`c(pwd)'", 1, strlen("`c(pwd)'") - 3) + "/../tc_schemes"
    capture quietly net install tc_schemes, from("`tc_dir'") replace
    capture findfile scheme-white_tableau.scheme
}
if _rc == 0 local sch "white_tableau"

capture mata: mata drop _v198_title_fs()
mata:
// Return font-size (px) of the first <text> matching regex re in SVG file f.
real scalar _v198_title_fs(string scalar f, string scalar re)
{
    string colvector L
    real scalar i
    L = cat(f)
    for (i = 1; i <= rows(L); i++) {
        if (regexm(L[i], ">([^<]*)</text>")) {
            if (regexm(regexs(1), re)) {
                if (regexm(L[i], "font-size:([0-9.]+)px")) {
                    return(strtoreal(regexs(1)))
                }
            }
        }
    }
    return(.)
}
end

capture program drop _v198_ser
program define _v198_ser, rclass
    args g p
    local s = `.`g'.plotregion1.plot`p'.serset.id'
    local iy = `.`g'.plotregion1.plot`p'.yvar'
    local ix = `.`g'.plotregion1.plot`p'.xvar'
    preserve
    serset set `s'
    serset use, clear
    quietly ds
    local vy : word `iy' of `r(varlist)'
    local vx : word `ix' of `r(varlist)'
    keep `vy' `vx'
    rename `vy' h
    rename `vx' x
    quietly drop if missing(h) & missing(x)
    quietly summarize h
    return scalar hsum = r(sum)
    quietly summarize x
    return scalar xmin = r(min)
    return scalar xmax = r(max)
    restore
end

**# T1: Excel decimal number formats (balance, kv, combined report, inf VR)
capture noisily {
    clear
    set seed 1981
    set obs 200
    gen double x1 = rnormal(50, 10)
    gen double x2 = rnormal(25, 5)
    gen byte t = runiform() < invlogit(-2.5 + 0.04 * x1 + 0.02 * x2)
    gen double x_inf = cond(t == 1, rnormal(), 5)
    quietly logit t x1 x2
    predict double ps, pr
    gen double w = cond(t, 1 / ps, 1 / (1 - ps))

    local rep "`outdir'/report_v198.xlsx"
    local bal "`outdir'/bal_inf_v198.xlsx"
    capture erase "`rep'"
    capture erase "`bal'"

    quietly psdash combined t ps, covariates(x1 x2) wvar(w) report("`rep'")
    quietly psdash balance t ps, covariates(x1 x_inf) wvar(w) xlsx("`bal'")
    capture graph drop _all

    local py "`outdir'/check_nf.py"
    local res "`outdir'/check_nf.txt"
    tempname fh
    file open `fh' using "`py'", write text replace
    file write `fh' "import openpyxl, sys" _n
    file write `fh' "wb = openpyxl.load_workbook(sys.argv[1])" _n
    file write `fh' "ws_b = wb['Balance']" _n
    file write `fh' "assert ws_b['D3'].number_format == '0.000', ws_b['D3'].number_format" _n
    file write `fh' "assert ws_b['E3'].number_format == '0.00', ws_b['E3'].number_format" _n
    file write `fh' "assert ws_b['F3'].number_format == '0.000', ws_b['F3'].number_format" _n
    file write `fh' "assert ws_b['I3'].number_format == '0.000', ws_b['I3'].number_format" _n
    file write `fh' "assert ws_b['J3'].number_format == '0.00', ws_b['J3'].number_format" _n
    file write `fh' "assert isinstance(ws_b['D3'].value, (int, float))" _n
    file write `fh' "ws_o = wb['Overlap']" _n
    file write `fh' "kv_o = {ws_o.cell(r,1).value: (ws_o.cell(r,2).value, ws_o.cell(r,2).number_format) for r in range(3, ws_o.max_row+1)}" _n
    file write `fh' "assert kv_o['Total N'][1] == '0', kv_o['Total N']" _n
    file write `fh' "assert kv_o['Mean PS (treated)'][1] == '0.0000', kv_o['Mean PS (treated)']" _n
    file write `fh' "assert kv_o['Outside support (%)'][1] == '0.00', kv_o['Outside support (%)']" _n
    file write `fh' "assert isinstance(kv_o['Mean PS (treated)'][0], (int, float))" _n
    file write `fh' "ws_w = wb['Weights']" _n
    file write `fh' "kv_w = {ws_w.cell(r,1).value: (ws_w.cell(r,2).value, ws_w.cell(r,2).number_format) for r in range(3, ws_w.max_row+1)}" _n
    file write `fh' "assert kv_w['Total N'][1] == '0', kv_w['Total N']" _n
    file write `fh' "assert kv_w['Mean weight'][1] == '0.0000', kv_w['Mean weight']" _n
    file write `fh' "assert kv_w['CV'][1] == '0.000', kv_w['CV']" _n
    file write `fh' "assert kv_w['ESS'][1] == '0.0', kv_w['ESS']" _n
    file write `fh' "ws_s = wb['Support']" _n
    file write `fh' "kv_s = {ws_s.cell(r,1).value: (ws_s.cell(r,2).value, ws_s.cell(r,2).number_format) for r in range(3, ws_s.max_row+1)}" _n
    file write `fh' "assert kv_s['Lower bound'][1] == '0.0000', kv_s['Lower bound']" _n
    file write `fh' "wb2 = openpyxl.load_workbook(sys.argv[2])" _n
    file write `fh' "ws2 = wb2['Balance']" _n
    file write `fh' "assert ws2['E4'].value == 'inf', ws2['E4'].value" _n
    file write `fh' "with open(sys.argv[3], 'w') as out: out.write('PASS\n')" _n
    file close `fh'

    shell python3 "`py'" "`rep'" "`bal'" "`res'"
    file open `fh' using "`res'", read text
    file read `fh' line
    file close `fh'
    assert "`line'" == "PASS"
}
local rc = _rc
local ++tests
if `rc' {
    local ++fail
    local failed "`failed' excel_decimal_nformat"
}
else local ++pass

**# T2: Quiet _psdash_export_kv export (no "file ... saved" spam)
capture noisily {
    clear
    set seed 1982
    set obs 120
    gen double x1 = rnormal()
    gen byte t = runiform() < invlogit(0.4 * x1)
    quietly logit t x1
    predict double ps, pr
    gen double w = cond(t, 1 / ps, 1 / (1 - ps))

    local wxl "`outdir'/quiet_w.xlsx"
    local rxl "`outdir'/quiet_rep.xlsx"
    local qlog "`outdir'/quiet_export.log"
    capture erase "`wxl'"
    capture erase "`rxl'"
    log using "`qlog'", text replace name(v198q) nomsg
    psdash weights t ps, wvar(w) xlsx("`wxl'")
    psdash combined t ps, covariates(x1) wvar(w) report("`rxl'")
    log close v198q
    capture graph drop _all

    mata: st_numscalar("v198_spam", sum(strpos(cat("`qlog'"), " saved") :> 0))
    assert scalar(v198_spam) == 0
    scalar drop v198_spam
}
local rc = _rc
capture log close v198q
local ++tests
if `rc' {
    local ++fail
    local failed "`failed' quiet_kv_export"
}
else local ++pass

**# T3: strategies() folds [pweight=] from logit/teffects and refuses [fweight=]
capture noisily {
    clear
    set seed 1983
    set obs 400
    gen double x1 = rnormal()
    gen double x2 = rnormal()
    gen double pw = 1 + 4 * runiform()
    gen byte fw = 1 + floor(3 * runiform())
    gen byte t = runiform() < invlogit(-0.2 + 0.8 * x1 - 0.5 * x2)
    gen double y = 1 + 2 * t + x1 + rnormal()

    * logit with [pw=pw]
    quietly logit t x1 x2 [pw=pw]
    predict double ps, pr
    graph drop _all
    quietly psdash balance ps, covariates(x1 x2) strategies(raw ate) name(v198_s1)
    matrix B = r(balance)
    local s = `.v198_s1.plotregion1.plot3.serset.id'
    preserve
    serset set `s'
    serset use, clear
    * rows sorted by abs_smd_max; match by raw SMD to B rows
    quietly count if !missing(smd_2)
    assert r(N) == 2
    forvalues r = 1/2 {
        local plotted_raw = smd_1[`r']
        local plotted_ate = smd_2[`r']
        if abs(`plotted_raw' - B[1, 3]) < 1e-8 {
            assert !missing(`plotted_ate', B[1, 8])
            assert abs(`plotted_ate' - B[1, 8]) < 1e-10
        }
        else {
            assert !missing(`plotted_ate', B[2, 8])
            assert abs(`plotted_ate' - B[2, 8]) < 1e-10
        }
    }
    restore

    * teffects ipw with [pw=pw]
    quietly teffects ipw (y) (t x1 x2) [pw=pw]
    graph drop _all
    quietly psdash balance, strategies(raw ate) name(v198_s2)
    matrix B2 = r(balance)
    local s2 = `.v198_s2.plotregion1.plot3.serset.id'
    preserve
    serset set `s2'
    serset use, clear
    forvalues r = 1/2 {
        local plotted_raw = smd_1[`r']
        local plotted_ate = smd_2[`r']
        if abs(`plotted_raw' - B2[1, 3]) < 1e-8 {
            assert !missing(`plotted_ate', B2[1, 8])
            assert abs(`plotted_ate' - B2[1, 8]) < 1e-10
        }
        else {
            assert !missing(`plotted_ate', B2[2, 8])
            assert abs(`plotted_ate' - B2[2, 8]) < 1e-10
        }
    }
    restore

    * logit with [fw=fw] + wvar() + strategies() must be refused (r(198))
    quietly logit t x1 x2 [fw=fw]
    predict double ps_fw, pr
    gen double w1 = 1
    capture psdash balance ps_fw, covariates(x1 x2) wvar(w1) strategies(raw ate)
    assert _rc == 198
}
local rc = _rc
local ++tests
if `rc' {
    local ++fail
    local failed "`failed' strategies_sampling_weights"
}
else local ++pass

**# T4: matched Love plot legend says "Matched", not "Unadjusted"
capture noisily {
    clear
    set seed 1984
    set obs 200
    gen double x1 = rnormal()
    gen double x2 = rnormal()
    gen byte t = mod(_n, 2)
    graph drop _all
    quietly psdash balance t, covariates(x1 x2) matched loveplot name(v198_m)
    graph describe v198_m
    assert strpos(`"`r(command)'"', `""Matched""') > 0
    assert strpos(`"`r(command)'"', `""Unadjusted""') == 0
}
local rc = _rc
local ++tests
if `rc' {
    local ++fail
    local failed "`failed' matched_loveplot_legend"
}
else local ++pass

**# T5: _psdash_pstyles rightmost scheme() precedence
capture noisily {
    if "`sch'" == "white_tableau" {
        _psdash_pstyles, scheme(white_tableau) graphopts(scheme(white_viridis))
        assert substr("`s(order)'", 1, 5) == "1 6 2"
        _psdash_pstyles, graphopts(scheme(white_tableau) scheme(white_viridis))
        assert substr("`s(order)'", 1, 5) == "1 6 2"
        _psdash_pstyles, scheme(white_viridis) graphopts(scheme(white_tableau))
        assert substr("`s(order)'", 1, 5) == "1 2 3"

        clear
        set seed 1985
        set obs 200
        gen double ps = 0.2 + 0.6 * runiform()
        gen byte t = runiform() < ps
        local _old_sch "`c(scheme)'"
        set scheme white_tableau
        graph drop _all
        quietly psdash overlap t ps, ///
            graphoptions(scheme(white_viridis)) name(v198_ps)
        set scheme `_old_sch'
        graph describe v198_ps
        assert strpos(`"`r(command)'"', "pstyle(p6)") > 0
        assert strpos(`"`r(command)'"', "pstyle(p2)") == 0
    }
    else {
        _psdash_pstyles, scheme(s2color) graphopts(scheme(s1mono))
        assert substr("`s(order)'", 1, 5) == "1 6 2"
        _psdash_pstyles, graphopts(scheme(s2color) scheme(s1mono))
        assert substr("`s(order)'", 1, 5) == "1 6 2"
    }
}
local rc = _rc
local ++tests
if `rc' {
    local ++fail
    local failed "`failed' pstyles_rightmost_scheme"
}
else local ++pass

**# T6: Aligned weight histogram bins across arms (binary and multi-group)
capture noisily {
    clear
    set seed 1986
    set obs 600
    gen byte t = runiform() < 0.4
    gen double ps = 0.5
    gen double w = cond(t, 1.05 + 2 * runiform(), 1.37 + 4 * runiform())
    graph drop _all
    quietly psdash weights t ps, wvar(w) graph name(v198_wb)
    local bw = `.v198_wb.plotregion1.plot1.bar_size'
    assert `bw' > 0 & !missing(`bw')
    _v198_ser v198_wb 1
    local m1 = r(xmin)
    _v198_ser v198_wb 2
    local m2 = r(xmin)
    local off = abs(`m1' - `m2') / `bw'
    assert abs(`off' - round(`off')) < 1e-6

    clear
    set seed 1987
    set obs 600
    gen byte arm = mod(_n - 1, 3)
    gen double p0 = 1/3
    gen double p1 = 1/3
    gen double p2 = 1/3
    gen double w = cond(arm == 0, 1.11 + 2 * runiform(), ///
        cond(arm == 1, 1.43 + 3 * runiform(), 1.89 + 4 * runiform()))
    graph drop _all
    quietly psdash weights arm, psvars(p0 p1 p2) wvar(w) graph name(v198_wm)
    local bw = `.v198_wm.plotregion1.plot1.bar_size'
    _v198_ser v198_wm 1
    local m1 = r(xmin)
    forvalues p = 2/3 {
        _v198_ser v198_wm `p'
        local off = abs(`m1' - r(xmin)) / `bw'
        assert abs(`off' - round(`off')) < 1e-6
    }
}
local rc = _rc
local ++tests
if `rc' {
    local ++fail
    local failed "`failed' weights_hist_bins_aligned"
}
else local ++pass

**# T7: Constant weights histogram centers bar at w=1 inside x-axis
capture noisily {
    clear
    set obs 100
    gen byte t = _n > 50
    gen double ps = 0.5
    gen double w = 1
    graph drop _all
    quietly psdash weights t ps, wvar(w) graph name(v198_cw)
    graph describe v198_cw
    local cmd `"`r(command)'"'
    assert regexm(`"`cmd'"', "xlabel\(0\(([0-9.]+)\)([0-9.]+)\)")
    assert real(regexs(2)) >= 1.05
    _v198_ser v198_cw 1
    assert abs(r(xmin) - 1) < 1e-6 & abs(r(xmax) - 1) < 1e-6
    assert abs(r(hsum) - 1) < 1e-6
}
local rc = _rc
local ++tests
if `rc' {
    local ++fail
    local failed "`failed' weights_constant_centered"
}
else local ++pass

**# T8: Dashboard and multi-group graph layout contracts
capture noisily {
    * Binary dashboard: colfirst overlap legend + small weights note
    clear
    set seed 1988
    set obs 400
    gen double x1 = rnormal()
    gen double x2 = rnormal()
    gen byte t = runiform() < invlogit(0.5 * x1 - 0.3 * x2)
    quietly logit t x1 x2
    predict double ps, pr
    gen double w = cond(t, 1 / ps, 1 / (1 - ps))
    graph drop _all
    quietly psdash combined t ps, covariates(x1 x2) wvar(w) scheme(`sch')
    graph describe psdash_c_overlap
    assert strpos(`"`r(command)'"', "colfirst") > 0
    graph describe psdash_c_weights
    assert strpos(`"`r(command)'"', "size(small)") > 0
    assert regexm(`"`r(command)'"', "note\(.*, size\(small\)\)")

    * strategies() vertical dodging
    graph drop _all
    quietly psdash balance t ps, covariates(x1 x2) strategies(raw ate att) name(v198_st)
    local s = `.v198_st.plotregion1.plot2.serset.id'
    preserve
    serset set `s'
    serset use, clear
    assert abs(ypos_1[1] - ypos_2[1]) > 0.1
    assert abs(ypos_2[1] - ypos_3[1]) > 0.1
    restore

    * Multi-group dashboard & standalone density title hierarchy
    clear
    set seed 1989
    set obs 600
    gen double x1 = rnormal()
    gen double x2 = rnormal()
    gen byte arm = floor(3 * runiform())
    label define v198arm 0 "Placebo" 1 "Low dose" 2 "High dose"
    label values arm v198arm
    quietly mlogit arm x1 x2
    predict double p0 p1 p2, pr
    gen double gw = cond(arm == 0, 1/p0, cond(arm == 1, 1/p1, 1/p2))

    graph drop _all
    quietly psdash combined arm, psvars(p0 p1 p2) covariates(x1 x2) wvar(gw) scheme(`sch')
    graph describe psdash_c_overlap
    assert strpos(`"`r(command)'"', `"b1title("Observed arm""') > 0
    assert strpos(`"`r(command)'"', `"title("GPS:""') > 0
    assert strpos(`"`r(command)'"', `""Generalized" "propensity score""') > 0
    graph describe psdash_c_support
    assert strpos(`"`r(command)'"', `"b1title("Observed arm""') > 0
    assert strpos(`"`r(command)'"', `""Minimum GPS" "component""') > 0
    graph describe psdash_c_balance
    assert strpos(`"`r(command)'"', "size(vsmall) margin(zero)") > 0

    * Standalone mg_overlap_density: outer title strictly larger than panel title
    graph drop _all
    local svg "`outdir'/mg_ov_v198.svg"
    quietly psdash overlap arm, psvars(p0 p1 p2) scheme(`sch') name(v198_mgo)
    quietly graph export "`svg'", name(v198_mgo) replace
    mata: st_numscalar("v198_fs_main", _v198_title_fs("`svg'", "^Propensity Score Overlap$"))
    mata: st_numscalar("v198_fs_sub", _v198_title_fs("`svg'", "^Pr\(A=Placebo \| X\)$"))
    assert !missing(scalar(v198_fs_main), scalar(v198_fs_sub))
    assert scalar(v198_fs_main) > scalar(v198_fs_sub)
    scalar drop v198_fs_main v198_fs_sub
}
local rc = _rc
local ++tests
if `rc' {
    local ++fail
    local failed "`failed' dashboard_and_graph_layouts"
}
else local ++pass

**# T9: Multi-group balance N (Group ...): header alignment
capture noisily {
    clear
    set seed 1990
    set obs 300
    gen double x1 = rnormal()
    gen byte arm = mod(_n - 1, 3)
    label define v198hdr 0 "A" 1 "Medium arm" 2 "Very long treatment arm"
    label values arm v198hdr
    gen double p0 = 1/3
    gen double p1 = 1/3
    gen double p2 = 1/3
    local hlog "`outdir'/mg_hdr.log"
    log using "`hlog'", text replace name(v198h) nomsg
    psdash balance arm, psvars(p0 p1 p2) covariates(x1) nowvar
    log close v198h

    mata:
    L = cat("`hlog'")
    pos = J(0, 1, .)
    for (i = 1; i <= rows(L); i++) {
        if (strpos(L[i], "N (Group ") == 1) {
            pos = pos \ strlen(strrtrim(L[i]))
        }
    }
    st_numscalar("v198_nrows", rows(pos))
    st_numscalar("v198_aligned", rows(pos) == 3 ? (pos[1] == pos[2] & pos[2] == pos[3]) : 0)
    end
    assert scalar(v198_nrows) == 3
    assert scalar(v198_aligned) == 1
    scalar drop v198_nrows v198_aligned
}
local rc = _rc
capture log close v198h
local ++tests
if `rc' {
    local ++fail
    local failed "`failed' multigroup_n_header_aligned"
}
else local ++pass

graph drop _all
display "RESULT: test_v198_regressions tests=`tests' pass=`pass' fail=`fail' skip=0"
if `fail' display as error "Failed:`failed'"
_psdash_qa_cleanup
log close
if `fail' exit 1
