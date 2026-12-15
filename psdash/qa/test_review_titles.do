*! test_review_titles.do  2026/12/14
*! User text must survive through the rendered graph, including nested panels
*! Author: Timothy P Copeland, Karolinska Institutet
version 16.0
clear all
capture log close _all
log using test_review_titles.log, replace nomsg
do "`c(pwd)'/_psdash_bootstrap.do"
discard
quietly do "`qa_dir'/_qa_hostile.do"
qa_hostile_strings
local tests = 0
local fail = 0

* Literal dollar, backtick/apostrophe pair and double quotes. The hostile
* fixture also sets a global that exposes unwanted re-expansion in the SVG.
foreach cmd in overlap support balance combined {
    local modes "binary"
    if inlist("`cmd'", "overlap", "support") local modes "binary compact detailed"
    if "`cmd'" == "balance" local modes "binary multi"
    foreach mode of local modes {
        tempfile base
        local svg "`base'.svg"
        capture noisily {
            clear
            set obs 120
            generate byte treat = mod(_n, 2)
            generate double x = mod(_n - 1, 13)
            generate double ps = .25 + (_n - 1)/240
            generate byte arm = mod(_n, 3)
            generate double p0 = .10 + (_n - 1)/800
            generate double p1 = .25 + (_n - 1)/900
            generate double p2 = 1 - p0 - p1
            local args "treat ps,"
            if "`mode'" != "binary" local args "arm, psvars(p0 p1 p2)"
            if "`mode'" == "compact" local args "`args' compact"
            if "`cmd'" == "balance" local args "`args' covariates(x) loveplot"
            if "`cmd'" == "combined" local args "`args' nobalance noweights nosupport"
            local graph "psdash_combined"
            if "`cmd'" != "combined" {
                tempname graph
                local args "`args' name(`graph')"
            }
            mata: st_local("label", st_global("QA_HS_TICKPAIR"))
            quietly psdash `cmd' `args' title(`"`macval(label)'"')
            quietly graph export "`svg'", name(`graph') as(svg) replace
            * Stata's SVG writer uses nonbreaking spaces in text nodes.
            mata: st_local("matches", strofreal(sum(strpos( ///
                subinstr(cat(st_local("svg")), uchar(160), " "), ///
                ">" + st_global("QA_HS_TICKPAIR") + "</text>") :> 0)))
            assert `matches' == 1
        }
        local rc = _rc
        capture erase "`svg'"
        capture graph drop _all
        local ++tests
        if `rc' local ++fail
        display cond(`rc', "FAIL: ", "PASS: ") "`cmd' `mode' rendered title (rc=`rc')"
    }
}

macro drop QA_HS_*
_psdash_qa_cleanup
local pass = `tests' - `fail'
display "RESULT: test_review_titles tests=`tests' pass=`pass' fail=`fail' skip=0"
log close
if `fail' exit 1
