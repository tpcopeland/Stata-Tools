* test_kmplot_comparators.do
* Exact step-function lookup and adversarial saved-curve comparisons
* Author: Timothy P Copeland, Karolinska Institutet
* Created: 2026-12-15

clear all
version 16.0
set varabbrev off
quietly do "_kmplot_qa_common.do"
quietly do "_kmplot_qa_cifsupport.do"
_kmplot_qa_bootstrap
_kmqa_init

**# Reference times one double apart must select different steps
capture noisily {
    clear
    input byte arm double time double cif
    1 1                  .25
    1 1.0000000000000002 .5
    1 2                  .75
    end
    assert time[2] == 1 + c(epsdouble)
    _kmqa_step, group(1) time(1)
    assert r(value) == .25
    _kmqa_step, group(1) time(1.0000000000000002)
    assert r(value) == .5
    _kmqa_step, group(1) time(1.05)
    assert r(value) == .5
}
_kmqa_record, name("Step lookup preserves the exact last exit time") rc(`=_rc')

**# The earlier row of a tie cannot disagree with the last row
foreach v in estimate lower upper {
    capture noisily {
        clear
        quietly set obs 3
        generate byte group = 1
        generate double time = _n > 1
        generate double estimate = time / 2
        generate double lower = .3 if time == 1
        generate double upper = .7 if time == 1
        tempfile good bad ref
        quietly save "`good'"
        quietly replace `v' = `v' + .1 in 2
        quietly save "`bad'"
        quietly drop in 2
        rename (estimate lower upper) (est lo hi)
        quietly save "`ref'"
        _kmqa_cmp, km("`good'") ref("`ref'") bounds
        assert r(nref) == 2 & r(nmiss) == 0 & r(nbounds) == 1
        assert r(maxdiff) == 0 & r(maxbound) == 0
        capture _kmqa_cmp, km("`bad'") ref("`ref'") bounds
        assert _rc == 9
    }
    _kmqa_record, name("Reject a conflicting `v' in a tied exit") rc(`=_rc')
}

**# A reference just before a jump sees the old value
capture noisily {
    clear
    input byte group double time double estimate double lower double upper
    1 0                  0  .  .
    1 1.0000000000000002 .5 .3 .7
    end
    tempfile km ref
    quietly save "`km'"
    rename (estimate lower upper) (est lo hi)
    quietly replace time = 1 in 2
    quietly save "`ref'"
    _kmqa_cmp, km("`km'") ref("`ref'")
    assert r(nref) == 2 & r(nmiss) == 0 & r(maxdiff) == .5
}
_kmqa_record, name("A later jump cannot match an earlier reference time") rc(`=_rc')

**# A missing upper reference limit cannot hide a wrong saved value
capture noisily {
    clear
    input byte group double time double estimate double lower double upper
    1 1 .5 .3 .7
    1 2 .6 .4 .8
    end
    tempfile km ref
    quietly save "`km'"
    rename (estimate lower upper) (est lo hi)
    quietly replace hi = . in 1
    quietly save "`ref'"
    capture _kmqa_cmp, km("`km'") ref("`ref'") bounds
    local rc = _rc
    _kmqa_cmp, km("`km'") ref("`ref'")
    assert r(nref) == 2 & r(maxdiff) == 0 & `rc' == 9
}
_kmqa_record, name("Bounds comparisons require paired reference limits") rc(`=_rc')

**# Undefined reference limits at either endpoint must stay undefined
foreach endpoint in 0 1 {
    capture noisily {
        clear
        quietly set obs 3
        generate byte group = 1
        generate double time = _n - 1
        generate double estimate = time / 2
        generate double lower = .3 if time == 1
        generate double upper = .7 if time == 1
        tempfile km ref
        quietly save "`km'"
        rename (estimate lower upper) (est lo hi)
        quietly save "`ref'"
        _kmqa_cmp, km("`km'") ref("`ref'") bounds
        assert r(nref) == 3 & r(nbounds) == 1 & r(maxbound) == 0
        use "`km'", clear
        quietly replace lower = cond(`endpoint', .88, .11) if estimate == `endpoint'
        quietly replace upper = cond(`endpoint', .99, .22) if estimate == `endpoint'
        quietly save "`km'", replace
        _kmqa_cmp, km("`km'") ref("`ref'") bounds
        assert r(nref) == 3 & r(maxdiff) == 0 & r(maxbound) == 99
    }
    _kmqa_record, name("Reject spurious saved limits at F = `endpoint'") rc(`=_rc')
}

_kmqa_finish, suite("test_kmplot_comparators")
