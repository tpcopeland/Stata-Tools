*! _datamap_stage Version 2.1.1  2026/11/30
*! Staged report output: check the destination, copy the stage on success
*! Author: Timothy P Copeland, Karolinska Institutet

// A report is written to a tempfile stage and copied over its destination
// only once every dataset was documented, so a failure part-way through
// leaves the previous good file in place rather than a truncated one.
//   _datamap_stage check "dest"          before writing: a destination that
//                                        does not exist yet is created and
//                                        removed, and an existing one is
//                                        opened for appending (nothing is
//                                        written), so an unwritable path fails
//                                        before any dataset is read
//                                        (2026-11-30: an existing read-only
//                                        file passed and failed at commit)
//   _datamap_stage commit "stage" "dest" ["stage" "dest" ...]
//                                        after success: copy each stage over
//                                        its destination.  The destinations
//                                        that existed are copied aside first;
//                                        if any copy fails, every destination
//                                        already written is put back as it
//                                        was (or erased if it was new) and
//                                        the copy's error is returned
//                                        (2026-11-30: a failure on the second
//                                        of two separate reports left the
//                                        first replaced)
program define _datamap_stage, nclass
    version 16.0
    gettoken sub 0 : 0
    if "`sub'" == "check" {
        gettoken dest : 0
        tempname fh
        capture confirm file `"`dest'"'
        if _rc {
            quietly file open `fh' using `"`dest'"', write text replace
            file close `fh'
            capture erase `"`dest'"'
        }
        else {
            capture file open `fh' using `"`dest'"', write text append
            local rc = _rc
            capture file close `fh'
            if `rc' {
                display as error `"file `dest' cannot be replaced (read-only or locked)"'
                exit 608
            }
        }
    }
    else if "`sub'" == "commit" {
        local n = 0
        while `"`0'"' != "" {
            gettoken stage 0 : 0
            gettoken dest 0 : 0
            if `"`dest'"' == "" continue, break
            local ++n
            local stage`n' `"`stage'"'
            local dest`n' `"`dest'"'
            capture confirm file `"`dest'"'
            local had`n' = (_rc == 0)
            if `had`n'' {
                tempfile bak`n'
                quietly copy `"`dest'"' `"`bak`n''"', replace
            }
        }
        local rc = 0
        forvalues i = 1/`n' {
            capture noisily copy `"`stage`i''"' `"`dest`i''"', replace
            local rc = _rc
            if `rc' {
                local failed `i'
                continue, break
            }
        }
        if `rc' {
            // put back every destination written before the failure, and the
            // failed one too: a copy can truncate its destination before it
            // errors (2026-11-30: the failed destination stayed damaged
            // although its backup existed).  A failed copy that never touched
            // its destination (read-only) cannot be restored and needs not
            // be: it still matches its backup, or is still absent.
            local bad ""
            forvalues j = 1/`failed' {
                local _r = 0
                if `had`j'' {
                    capture copy `"`bak`j''"' `"`dest`j''"', replace
                    local _r = _rc
                    if `_r' & `j' == `failed' {
                        // untouched: the same bytes as the backup
                        quietly checksum `"`bak`j''"'
                        local _ck = r(checksum)
                        local _ln = r(filelen)
                        capture checksum `"`dest`j''"'
                        if !_rc {
                            if r(checksum) == `_ck' & r(filelen) == `_ln' local _r = 0
                        }
                    }
                }
                else {
                    capture confirm file `"`dest`j''"'
                    if !_rc {
                        capture erase `"`dest`j''"'
                        local _r = _rc
                    }
                    else if `j' < `failed' local _r = 601
                }
                if `_r' local bad `"`bad' `dest`j''"'
            }
            if `"`bad'"' != "" {
                display as error `"could not restore:`bad'"'
            }
            exit `rc'
        }
    }
    else {
        display as error "_datamap_stage: unknown subcommand `sub'"
        exit 198
    }
end
