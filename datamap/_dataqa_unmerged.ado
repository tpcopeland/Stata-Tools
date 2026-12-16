*! _dataqa_unmerged Version 2.1.4  2026/12/16
*! Worker shards of a QA ledger that hold rows the ledger does not
*! Author: Timothy P Copeland, Karolinska Institutet
*! Program class: rclass (internal helper)

// 2.1.0 (final review M2).
//   _dataqa_unmerged, file(ledger) [run(label)]
//
// A job run with dataqa set worker(id) writes its ledger rows to the shard
// <stem>.shard-<id>.dta (_dataqa_shardpath), and dataqa merge folds the
// shards into the ledger.  Until then the ledger alone does not hold the
// run: a worker's failed gate or error row would be missed by a dataqa
// assert, report or export of the ledger.  This helper finds the shards of
// the ledger in its own directory (the <stem>.shard-<id>.dta naming that
// merge reads by default; a <stem>.shard-<id>.flow.dta flow file is not a
// shard) and counts, per shard, its rows of run() (of every run when run()
// is empty) that the ledger does not hold.
//
// A shard row is held when the ledger has a row of the same worker equal
// to it in every column and at the same relative call number within
// its worker and run (merge renumbers seq but keeps that order).
// Rows are matched one to one, so a shard row
// written twice needs two ledger rows.  A merged shard therefore counts as
// merged for as long as the ledger keeps its rows, and counts again when
// its worker writes new rows (a rerun) or the ledger loses them (dataqa set
// replace): merge never deletes or marks a shard, the comparison is made
// on the content every time.  A file that has the shard name but cannot be
// read as a shard of the named worker counts as unmerged, with all
// its rows: assert must not pass over a file it cannot read.
//
// In a dataqa set worker() session the helper does nothing (r(n_shards) 0):
// a worker reads its own shard, as designed.  Shards written to another
// directory with sharddir() are not seen here (the main session has no
// sharddir(); dataqa set refuses it without worker()); merge them with
// dataqa merge, from().
//
// Returns r(n_shards) (shards holding unmerged rows), r(n_rows) (those
// rows), r(workers) (their ids, as the file names carry them, sorted).
program define _dataqa_unmerged, rclass
    version 16.0
    local _orig_varabbrev = c(varabbrev)
    set varabbrev off
    local _l_made = 0
    local _s_made = 0
    local nsh = 0
    local nrows = 0
    local wl ""
    tempname L S
    capture noisily {
        syntax , FILE(string) [RUN(string)]
        _datamap_dqdefaults
        local _wk "`r(worker)'"
        if "`_wk'" == "" {
            // the shard file names of this ledger in its directory
            _dataqa_shardpath `"`file'"', worker(x)
            local stem `"`r(stem)'"'
            mata: _dataqa_umdir(st_local("file"))
            if `"`sdir'"' == "" local sdir "."
            local cand : dir `"`sdir'"' files `"`stem'.shard-*.dta"', respectcase
            local nf = 0
            foreach f of local cand {
                mata: st_local("_ok", strofreal(_dataqa_umname(st_local("f"), st_local("stem"))))
                if !`_ok' continue
                local ++nf
                local f`nf' `"`sdir'/`f'"'
                mata: st_local("w`nf'", _dataqa_umid(st_local("f"), st_local("stem")))
            }
            if `nf' > 0 {
                // the ledger's rows of the run, as the asserting call reads
                // them before any phase() selection
                frame create `L'
                local _l_made = 1
                local _lhas = 0
                capture confirm file `"`file'"'
                if !_rc {
                    frame `L' {
                        quietly use `"`file'"', clear
                        capture confirm string variable run, exact
                        if !_rc & `"`macval(run)'"' != "" {
                            mata: st_dropobsif(st_sdata(., "run") :!= st_local("run"))
                        }
                        capture confirm string variable worker, exact
                        if !_rc local _lhas = 1
                    }
                }
                frame create `S'
                local _s_made = 1
                forvalues i = 1/`nf' {
                    local _miss = 0
                    frame `S' {
                        capture quietly use `"`f`i''"', clear
                        if _rc local _miss = -1
                        else if _N {
                            // A partial projection or a renamed shard is
                            // not evidence that merge has read this file.
                            capture _dataqa_schema, file(`"`f`i''"') who(merge) shard
                            if _rc local _miss = -1
                            else {
                                quietly count if worker != "`w`i''"
                                if r(N) local _miss = -1
                            }
                        }
                        if `_miss' == 0 & _N & `"`macval(run)'"' != "" {
                            mata: st_dropobsif(st_sdata(., "run") :!= st_local("run"))
                        }
                        if `_miss' == -1 {
                            // not readable as a shard: every row counts
                            capture describe using `"`f`i''"', short
                            local _miss = cond(_rc, 1, max(r(N), 1))
                        }
                        else if _N > 0 {
                            if `_lhas' mata: st_local("_miss", strofreal(_dataqa_umcount(st_local("L"))))
                            else local _miss = _N
                        }
                    }
                    if `_miss' > 0 {
                        local ++nsh
                        local nrows = `nrows' + `_miss'
                        local wl "`wl' `w`i''"
                    }
                }
            }
        }
    }
    local rc = _rc
    if `_s_made' capture frame drop `S'
    if `_l_made' capture frame drop `L'
    set varabbrev `_orig_varabbrev'
    if `rc' exit `rc'
    return scalar n_shards = `nsh'
    return scalar n_rows = `nrows'
    local wl : list sort wl
    return local workers "`wl'"
end

capture mata: mata drop _dataqa_umdir()
capture mata: mata drop _dataqa_umname()
capture mata: mata drop _dataqa_umid()
capture mata: mata drop _dataqa_umcount()
capture mata: mata drop _dataqa_umkeys()
mata:
// the directory of path f in local sdir
void _dataqa_umdir(string scalar f)
{
	string scalar d, b
	pathsplit(f, d, b)
	st_local("sdir", d)
}
// the id part of <stem>.shard-<id>.dta, "" when f is not of that form
string scalar _dataqa_umid(string scalar f, string scalar stem)
{
	string scalar pre
	pre = stem + ".shard-"
	if (substr(f, 1, strlen(pre)) != pre) return("")
	if (substr(f, -4, 4) != ".dta") return("")
	return(substr(f, strlen(pre) + 1, strlen(f) - strlen(pre) - 4))
}
// 1 when f is <stem>.shard-<id>.dta with a valid id (dataqa merge's rule)
real scalar _dataqa_umname(string scalar f, string scalar stem)
{
	string scalar w
	w = _dataqa_umid(f, stem)
	if (strlen(w) < 1 | strlen(w) > 32) return(0)
	return(regexm(w, "^[A-Za-z0-9_-]+$"))
}
// one text key per row of the current frame over the columns c: a string
// as it is, a number as its exact %21x text, a column of the other kind in
// one frame than the other gives a key that matches nothing
string colvector _dataqa_umkeys(string rowvector c)
{
	string colvector k, x
	string matrix group
	real colvector seq, o, rank
	real rowvector prev
	real scalar i, j
	transmorphic calls
	if (st_nobs() == 0) return(J(0, 1, ""))
	// Give every distinct call its dense rank within worker and run.
	// The same rows in a different call order can reverse a gate's
	// latest status. A mere offset from other workers is harmless.
	seq = st_data(., "seq")
	group = st_sdata(., ("run", "worker"))
	o = order(seq, 1)
	rank = J(rows(o), 1, .)
	calls = asarray_create("string", 2)
	asarray_notfound(calls, (0, 0))
	for (j = 1; j <= rows(o); j++) {
		i = o[j]
		prev = asarray(calls, group[i,.])
		rank[i] = prev[2] + (prev[1] != seq[i])
		asarray(calls, group[i,.], (seq[i], rank[i]))
	}
	k = strofreal(rank, "%21x")
	for (j = 1; j <= cols(c); j++) {
		// Ledger text itself can contain any delimiter.
		if (st_isstrvar(c[j])) {
			x = st_sdata(., c[j])
			k = k :+ "s" :+ strofreal(strlen(x), "%21.0f") :+ ":" :+ x
		}
		else k = k :+ "n" :+ strofreal(st_data(., c[j]), "%21x")
	}
	return(k)
}
// rows of the shard in the current frame that frame lf (the ledger) does
// not hold. Match the shard columns and the rank of each call. If the
// ledger holds extra rows for this worker and run, it contains a stale
// version of the run and its extra calls could hide an active failure.
real scalar _dataqa_umcount(string scalar lf)
{
	string scalar cur
	string rowvector cl
	string colvector sk, lk
	string matrix sg, lg
	real scalar i, n, miss, j
	transmorphic A, balance
	cur = st_framecurrent()
	cl = J(1, 0, "")
	for (j = 1; j <= st_nvar(); j++) {
		if (st_varname(j) != "seq") cl = cl, st_varname(j)
	}
	sk = _dataqa_umkeys(cl)
	sg = st_sdata(., ("run", "worker"))
	n = rows(sk)
	st_framecurrent(lf)
	for (j = 1; j <= cols(cl); j++) {
		if (_st_varindex(cl[j]) >= .) {
			st_framecurrent(cur)
			return(n)
		}
	}
	lk = _dataqa_umkeys(cl)
	lg = st_sdata(., ("run", "worker"))
	st_framecurrent(cur)
	A = asarray_create()
	asarray_notfound(A, 0)
	balance = asarray_create("string", 2)
	asarray_notfound(balance, 0)
	for (i = 1; i <= rows(lk); i++) {
		asarray(A, lk[i], asarray(A, lk[i]) + 1)
		asarray(balance, lg[i,.], asarray(balance, lg[i,.]) + 1)
	}
	for (i = 1; i <= n; i++) asarray(balance, sg[i,.], asarray(balance, sg[i,.]) - 1)
	miss = 0
	for (i = 1; i <= n; i++) {
		if (asarray(balance, sg[i,.]) > 0) miss++
		else if (asarray(A, sk[i]) > 0) asarray(A, sk[i], asarray(A, sk[i]) - 1)
		else miss++
	}
	return(miss)
}
end
