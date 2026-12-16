*! hrcomptab Version 1.2.5  2026/12/16
*! Compatibility wrapper for comptab rate-frame composition
*! Author: Timothy P Copeland, Karolinska Institutet
*! Program class: rclass

program define hrcomptab, rclass
    version 17.0
    * A call comptab never receives (no rate frame) keeps the caller's r().
    * comptab is given that r() back and applies its own rule.
    tempname _caller_r
    _return hold `_caller_r'
    local _forwarded 0
    local _orig_varabbrev = c(varabbrev)
    set varabbrev off

    capture noisily {
        syntax anything(name=rateframe), *
        _return restore `_caller_r'
        local _forwarded 1
        * macval(): options are forwarded as typed (title() and footnote()
        * text is never expanded a second time).
        capture noisily comptab, rateframe(`rateframe') `macval(options)'
        local _sub_rc = _rc
        * return add runs on the error path too, and must: comptab posts its
        * analytical results before a failed export sets the return code, and
        * the package contract is that the payload still reaches the caller.
        * Pinned by "hrcomptab preserves r() after export failure" in
        * qa/test_package_adversarial.do.
        return add
        if `_sub_rc' exit `_sub_rc'
    }
    local rc = _rc
    set varabbrev `_orig_varabbrev'
    if !`_forwarded' {
        _return restore `_caller_r'
        return add
    }
    if `rc' exit `rc'
end
