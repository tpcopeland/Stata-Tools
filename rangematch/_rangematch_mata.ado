*! _rangematch_mata Version 1.0.1  2026/12/27
*! Mata backend for rangematch: binary-search pair generation and output materialization
*! Author: Timothy P Copeland, Karolinska Institutet

version 16.1

capture mata: mata drop _rm_build_pairs()
capture mata: mata drop _rm_build_pairs_sweep()
capture mata: mata drop _rm_build_pairs_overlap()
capture mata: mata drop _rm_overlap_count_group()
capture mata: mata drop _rm_overlap_emit_group()
capture mata: mata drop _rm_overlap_m_first()
capture mata: mata drop _rm_overlap_master_end()
capture mata: mata drop _rm_interval_nonempty()
capture mata: mata drop _rm_prepare_sweep_master()
capture mata: mata drop _rm_sweep_sortedness()
capture mata: mata drop _rm_pctile()
capture mata: mata drop _rm_compute_match_stats()
capture mata: mata drop _rm_post_pair_results()
capture mata: mata drop _rm_store_pairs()
capture mata: mata drop _rm_mata_version()
capture mata: mata drop _rm_blank_quoted()
capture mata: mata drop _rm_first_empty_opt()
capture mata: mata drop _rm_dta_name()
capture mata: mata drop _rm_bsearch_left()
capture mata: mata drop _rm_bsearch_right()
capture mata: mata drop _rm_bsearch_first_gt()
capture mata: mata drop _rm_bsearch_last_lt()
capture mata: mata drop _rm_key_block_uobs()
capture mata: mata drop _rm_store_indexed()
capture mata: mata drop _rm_vl_same()
capture mata: mata drop _rm_vl_taken()
capture mata: mata drop _rm_vl_resolve_dangling()
capture mata: mata drop _rm_vl_candidate()
capture mata: mata drop _rm_vl_resolve()
capture mata: mata drop _rm_materialize()
capture mata: mata drop _rm_fill_using_only()
capture mata: mata drop _rm_generate_distance()
capture mata: mata drop _rm_copy_vl_defs()

* Compile with strict declarations, then restore the caller's setting.
*
* The block is compiled under -capture- because Mata echoes every source line of
* a block into the Results window and any open log, even under -run-. That also
* hides the compile diagnostic, so -run _rangematch_mata.ado verbose- compiles
* under -capture noisily- to show it.
args _rm_compile_mode
local _rm_compile_prefix "capture"
if `"`_rm_compile_mode'"' == "verbose" local _rm_compile_prefix "capture noisily"
local _rm_compile_strict = c(matastrict)
`_rm_compile_prefix' mata:
mata set matastrict on

// ============================================================================
// Empty-option-argument scanner.
//
// Stata's `syntax' treats `missing()' as NOT SUPPLIED: an explicitly empty
// option argument is indistinguishable from an omitted option, so an option
// whose grammar requires content silently becomes its default or a no-op.
// (`missing(`policy')' with an empty `policy' would quietly disable the
// requested check.) The parser therefore cannot make this distinction and the
// raw argument list is scanned instead.
//
// _rm_blank_quoted() first masks every double-quoted payload so that a path,
// label, or expression containing "()" cannot be misread as an empty option.
// Quote characters are written as char(34): Mata has no backslash escape for a
// double quote, and embedding one silently kills the whole mata block.
//
// The mask character is "x", NOT a space: masking with spaces would turn
// saving("/path/out.dta") into saving(        ), which reads as an EMPTY
// argument and rejects a perfectly valid call. The mask must keep a quoted
// payload looking like content while destroying any option-like text inside it.
// ============================================================================
string scalar _rm_blank_quoted(string scalar s0)
{
    string scalar out, ch, dq, bt, sq, inner, fill
    real scalar i, n, start, cdepth, span, j, nonblank

    dq = char(34)
    bt = char(96)
    sq = char(39)
    out = ""
    n = strlen(s0)
    i = 1
    while (i <= n) {
        if (i < n & substr(s0, i, 2) == bt + dq) {
            start = i
            cdepth = 1
            i = i + 2
            while (i <= n & cdepth > 0) {
                if (i < n & substr(s0, i, 2) == bt + dq) {
                    cdepth++
                    i = i + 2
                }
                else if (i < n & substr(s0, i, 2) == dq + sq) {
                    cdepth--
                    i = i + 2
                }
                else {
                    i++
                }
            }
            span = i - start
            if (cdepth == 0) {
                inner = substr(s0, start + 2, span - 4)
                nonblank = 0
                for (j = 1; j <= strlen(inner); j++) {
                    ch = substr(inner, j, 1)
                    if (ch != " " & ch != char(9)) {
                        nonblank = 1
                        break
                    }
                }
                fill = (nonblank ? "x" : " ")
            }
            else {
                fill = "x"
            }
            out = out + (fill * span)
        }
        else if (substr(s0, i, 1) == dq) {
            start = i
            i++
            while (i <= n) {
                if (substr(s0, i, 1) == dq) {
                    i++
                    break
                }
                i++
            }
            span = i - start
            if (span >= 2 & substr(s0, i - 1, 1) == dq) {
                inner = substr(s0, start + 1, span - 2)
                nonblank = 0
                for (j = 1; j <= strlen(inner); j++) {
                    ch = substr(inner, j, 1)
                    if (ch != " " & ch != char(9)) {
                        nonblank = 1
                        break
                    }
                }
                fill = (nonblank ? "x" : " ")
            }
            else {
                fill = "x"
            }
            out = out + (fill * span)
        }
        else {
            out = out + substr(s0, i, 1)
            i++
        }
    }
    return(out)
}

// Return the full name of the first option found written with an empty
// argument, or "" if none. Abbreviations are honoured exactly as `syntax'
// defines them: for each option every prefix from its minimum abbreviation up
// to the full name is tested, so miss(), missi(), missin() and missing() are
// all caught. prefix()/suffix() are excluded by design -- an empty prefix is a
// meaningful value, not a missing argument -- as are the numeric-typed
// tolerance()/maxpairs(), which `syntax' already rejects when empty.
string scalar _rm_first_empty_opt(string scalar cmdline)
{
    string colvector fulls
    real colvector mins
    string scalar s, cand, ws, ch
    real scalar i, j, L, n, pdepth, comma_pos

    fulls = ("by"       \ "keepusing" \ "unmatched" \ "generate" \
             "distance" \ "masterid"  \ "usingid"   \ "overlap"  \
             "frame"    \ "closed"    \ "nearest"   \ "ties"     \
             "seed"     \ "missing"   \ "assert"    \ "saving")
    // Minimum abbreviation length, matching the capitals in the syntax line:
    // BY KEEPUsing UNMATCHed GENerate DISTance MASTERID USINGID OVERLAP
    // FRAME CLOSED NEARest TIES SEED MISSing ASsert SAVing
    mins  = (2 \ 5 \ 7 \ 3 \
             4 \ 8 \ 7 \ 7 \
             5 \ 6 \ 4 \ 4 \
             4 \ 4 \ 2 \ 3)

    s = _rm_blank_quoted(cmdline)
    n = strlen(s)
    pdepth = 0
    comma_pos = 0
    for (i = 1; i <= n; i++) {
        ch = substr(s, i, 1)
        if (ch == "(") pdepth++
        else if (ch == ")" & pdepth > 0) pdepth--
        else if (ch == "," & pdepth == 0) {
            comma_pos = i
            break
        }
    }
    if (comma_pos == 0) return("")

    s = strlower(substr(s, comma_pos + 1, .))  // stata-dev-ignore: identity-fold — folds option NAMES for the empty-argument scan only; values are never compared
    ws = " " + char(9)
    for (i = 1; i <= rows(fulls); i++) {
        L = strlen(fulls[i])
        for (j = mins[i]; j <= L; j++) {
            cand = substr(fulls[i], 1, j)
            // <abbrev> ( ) at an option boundary (start, whitespace, or
            // immediately after a prior option's closing parenthesis).
            if (ustrregexm(s, "(^|[" + ws + ")])" + cand + "[" + ws + "]*\([" + ws + "]*\)")) {
                return(fulls[i])
            }
        }
    }
    return("")
}

// ============================================================================
// Resolve a dataset path the way Stata's own `save' resolves it.
//
// Stata appends .dta only when the FILE NAME carries no extension. Measured
// with save:
//     "plain"       -> plain.dta
//     "dotted.foo"  -> dotted.foo    (left alone)
//     "St99.000002" -> St99.000002   (left alone -- a tempfile already has an
//                                     ".<seq>" extension)
// so the rule is "no extension -> append .dta", NOT "does not end in .dta ->
// append .dta". saving("/tmp/out") wrote /tmp/out.dta while r(saving) and the
// console both reported the nonexistent /tmp/out, so automation that confirmed
// or reused r(saving) failed after a successful command.
//
// pathsuffix() is used rather than a strpos(".") test because it confines
// itself to the file name: a dot in a DIRECTORY component (as in
// "~/my.dir/out") must not count as an extension.
// ============================================================================
string scalar _rm_dta_name(string scalar fname)
{
    if (pathsuffix(fname) == "") return(fname + ".dta")
    return(fname)
}

// Sortedness of a sweep master matrix (cols 1=gid, 2=low, 3=high), as the
// sweep needs it: within each by()-group, low nondecreasing (required) and
// high nondecreasing (enables the right-pointer sweep). Groups must also be
// ascending. Returns (lo_ready, hi_ready). The caller passes `low' with a
// missing (open) bound already mapped to mindouble(), and `high' with a
// missing (open) bound left missing, which Mata orders above every double --
// the same orderings the sweep itself compares on.
real rowvector _rm_sweep_sortedness(real matrix M)
{
    real scalar nm, i, gid_i, last_gid, last_lo, last_hi
    real scalar lo_ready, hi_ready

    nm = rows(M)
    lo_ready = 1
    hi_ready = 1
    last_gid = .
    last_lo = .
    last_hi = .
    for (i = 1; i <= nm; i++) {
        gid_i = trunc(M[i, 1])
        if (i > 1) {
            if (gid_i < last_gid) {
                lo_ready = 0
                hi_ready = 0
                break
            }
            if (gid_i == last_gid) {
                if (M[i, 2] < last_lo) lo_ready = 0
                if (M[i, 3] < last_hi) hi_ready = 0
            }
        }
        last_gid = gid_i
        last_lo = M[i, 2]
        last_hi = M[i, 3]
    }
    return((lo_ready, hi_ready))
}

void _rm_prepare_sweep_master(
    string scalar master_frame,
    real scalar sort_allowed
)
{
    string scalar oldframe
    real matrix M, Ms
    real colvector p
    real rowvector rdy
    real scalar nm, i, ready, sweep_mode

    oldframe = st_framecurrent()
    sort_allowed = (sort_allowed != 0)

    st_framecurrent(master_frame)
    M = st_data(., .)
    nm = rows(M)

    // Order on the values the sweep compares: an open (missing) low is
    // -infinity, represented by mindouble(); an open (missing) high stays
    // missing, which Mata already orders above every double. Only the copy
    // Ms carries the low sentinel. If a sort is needed, the ORIGINAL rows are
    // stored back in sorted order, so a missing bound is still missing when
    // the sweep reads the frame: that is how the sweep knows the bound was
    // open rather than a stored value equal to the sentinel.
    Ms = M
    for (i = 1; i <= nm; i++) {
        if (Ms[i, 2] >= .) Ms[i, 2] = mindouble()
    }

    rdy = _rm_sweep_sortedness(Ms)
    ready = rdy[1]
    sweep_mode = (rdy[2] ? 2 : 1)

    if (!ready & sort_allowed) {
        p = order(Ms, (1, 2, 3, 4))
        rdy = _rm_sweep_sortedness(Ms[p, .])
        ready = rdy[1]
        sweep_mode = (rdy[2] ? 2 : 1)
        if (ready & nm > 0) {
            st_store(., (1..cols(M)), M[p, .])
        }
    }

    st_framecurrent(oldframe)
    st_local("_rm_sweep_ready", strofreal(ready))
    st_local("_rm_sweep_mode", strofreal(sweep_mode))
}

// Sample percentile under Stata's own definition ([D] pctile), so every
// reported percentile agrees with `_pctile' and `summarize, detail' run on the
// same per-master match counts.
//
// For sorted x[1..n] and percentile p = pnum/pden:
//     j = trunc(n * pnum / pden)
//     n*pnum/pden integral -> (x[j] + x[j+1]) / 2
//     otherwise            -> x[j+1]
//
// pnum/pden are passed as INTEGERS so the integrality test is exact. This
// matters twice over. First, `.90 * n' in binary floating point cannot be
// trusted to land on the integer it mathematically is. Second, and the reason
// this function exists: p50 was computed with the interpolated rule above while
// p90/p99 used nearest rank, `sorted[ceil(.90*n)]'. On per-master counts of
// 1..10 that reported p50=5.5 (Stata agrees) alongside p90=9 where Stata gives
// 9.5 -- one command reporting a three-member percentile family under two
// different definitions, with neither documented. Do not reintroduce a
// nearest-rank shortcut for one member of the family.
real scalar _rm_pctile(
    real colvector sorted_x,
    real scalar n,
    real scalar pnum,
    real scalar pden
)
{
    real scalar num, j

    if (n <= 0) return(0)
    num = n * pnum
    j = trunc(num / pden)
    if (mod(num, pden) == 0) {
        if (j < 1) return(sorted_x[1])
        if (j >= n) return(sorted_x[n])
        return((sorted_x[j] + sorted_x[j + 1]) / 2)
    }
    if (j + 1 > n) return(sorted_x[n])
    return(sorted_x[j + 1])
}

// gpresent_map[g] is nonzero when by-group g holds at least one using ROW, which
// is what r(N_empty_groups) is documented to measure ("by-groups with no using
// observations"). It is deliberately NOT the group map the binary search uses:
// the point backends drop missing-key using rows before building that one, so
// passing it here counted a group whose using rows all had missing keys as
// empty -- while the overlap backend, which builds its map from every using row,
// called the same shape non-empty. The diagnostic meant two different things in
// the two match modes. Presence is a property of the data; whether a row can
// ever match is reported separately by r(N_using_missing)/r(N_using_inverted).
real rowvector _rm_compute_match_stats(
    real colvector match_counts,
    real scalar nm,
    real scalar max_gid,
    real colvector gpresent_map,
    real matrix M,
    real scalar compute_stats
)
{
    real colvector sorted_counts, seen_master
    real scalar max_matches, mean_matches, median_matches, p50_matches
    real scalar p90_matches, p99_matches
    real scalar n_empty_groups, n_master_groups, i, gid_i

    if (compute_stats) {
        max_matches = (nm > 0 ? max(match_counts) : 0)
        mean_matches = (nm > 0 ? mean(match_counts) : 0)
        if (nm > 0) {
            sorted_counts = sort(match_counts, 1)
            median_matches = _rm_pctile(sorted_counts, nm, 1, 2)
            p50_matches = median_matches
            p90_matches = _rm_pctile(sorted_counts, nm, 9, 10)
            p99_matches = _rm_pctile(sorted_counts, nm, 99, 100)
        }
        else {
            median_matches = 0
            p50_matches = 0
            p90_matches = 0
            p99_matches = 0
        }
        n_empty_groups = 0
        n_master_groups = 0
        if (nm > 0 & max_gid > 0) {
            seen_master = J(max_gid, 1, 0)
            for (i = 1; i <= nm; i++) {
                gid_i = trunc(M[i, 1])
                if (gid_i >= 1 & gid_i <= max_gid) {
                    if (seen_master[gid_i] == 0) {
                        seen_master[gid_i] = 1
                        n_master_groups++
                        if (gid_i > rows(gpresent_map) |
                                gpresent_map[gid_i] == 0) {
                            n_empty_groups++
                        }
                    }
                }
            }
        }
    }
    else {
        max_matches = .
        mean_matches = .
        median_matches = .
        p50_matches = .
        p90_matches = .
        p99_matches = .
        n_empty_groups = .
        n_master_groups = .
    }

    return((max_matches, mean_matches, median_matches, p50_matches, ///
        p90_matches, p99_matches, n_empty_groups, n_master_groups))
}

void _rm_post_pair_results(
    real scalar n_pairs,
    real scalar n_matched_pairs,
    real scalar n_matched_master,
    real scalar n_matched_using,
    real scalar n_unmatched_master,
    real scalar n_unmatched_using,
    real rowvector match_stats
)
{
    st_local("_rm_n_pairs", strofreal(n_pairs))
    st_local("_rm_n_matched_pairs", strofreal(n_matched_pairs))
    st_local("_rm_n_matched_master", strofreal(n_matched_master))
    st_local("_rm_n_matched_using", strofreal(n_matched_using))
    st_local("_rm_n_unmatched_master", strofreal(n_unmatched_master))
    st_local("_rm_n_unmatched_using", strofreal(n_unmatched_using))
    st_local("_rm_max_matches", strofreal(match_stats[1]))
    st_local("_rm_mean_matches", strofreal(match_stats[2], "%21.17g"))
    st_local("_rm_median_matches", strofreal(match_stats[3], "%21.17g"))
    st_local("_rm_p50_matches", strofreal(match_stats[4], "%21.17g"))
    st_local("_rm_p90_matches", strofreal(match_stats[5], "%21.17g"))
    st_local("_rm_p99_matches", strofreal(match_stats[6], "%21.17g"))
    st_local("_rm_n_empty_groups", strofreal(match_stats[7]))
    st_local("_rm_n_master_groups", strofreal(match_stats[8]))
    st_local("_rm_err_maxpairs", "0")
}

// Order only the two index columns before materialization. Sorting the fully
// materialized output frame moves every payload byte even though (mi, ui)
// alone determine the documented order.
void _rm_store_pairs(
    string scalar out_frame,
    real colvector mi,
    real colvector ui,
    real scalar n_pairs,
    real scalar do_order,
    string scalar mi_var,
    string scalar ui_var
)
{
    st_framecurrent(out_frame)
    if (n_pairs > 0) st_addobs(n_pairs)
    (void) st_addvar("double", mi_var)
    (void) st_addvar("double", ui_var)
    if (n_pairs > 0) {
        st_store(., mi_var, mi[|1, 1 \ n_pairs, 1|])
        st_store(., ui_var, ui[|1, 1 \ n_pairs, 1|])
        if (do_order & n_pairs > 1) {
            stata("sort " + mi_var + " " + ui_var, 1)
        }
    }
}

void _rm_build_pairs_sweep(
    string scalar master_frame,
    string scalar using_frame,
    string scalar out_frame,
    real scalar keep_unmatched_master,
    real scalar keep_unmatched_using,
    real scalar maxpairs,
    real scalar closed_code,
    real scalar tolerance,
    real scalar dryrun,
    real scalar progress,
    real scalar compute_stats,
    real scalar assert_match,
    real scalar assert_using,
    real scalar sweep_mode,
    real scalar do_order,
    string scalar mi_var,
    string scalar ui_var
)
{
    string scalar oldframe
    real matrix M, U, Usorted
    real colvector mi, ui, perm, ukeys, uobs, ugid, match_counts
    real colvector gstart_map, gend_map, gpresent_map, ugid_all
    real colvector matched_using
    real rowvector match_stats
    real scalar nm, nu, i, pos, n_pairs, nmatch, outcap, needed
    real scalar lo, hi, lo_search, hi_search, mobs, g, gid_i
    real scalar max_gid, u, target, n_matched_pairs, n_matched_master
    real scalar n_unmatched_master, n_matched_using, n_unmatched_using
    real scalar gstart, gend, cur_gid, left, right
    real scalar progress_next, progress_step
    real scalar progress_pct, progress_last
    real scalar nu_all, track_using
    real scalar right_sweep, jhi, lo_open, lft, rgt

    oldframe = st_framecurrent()
    keep_unmatched_using = (keep_unmatched_using != 0)
    compute_stats = (compute_stats != 0)
    assert_match = (assert_match != 0)
    assert_using = (assert_using != 0)
    track_using = (compute_stats | assert_using | keep_unmatched_using)

    st_framecurrent(master_frame)
    M = st_data(., .)
    nm = rows(M)

    st_framecurrent(using_frame)
    U = st_data(., .)
    nu = rows(U)
    nu_all = nu
    // Group codes of every using row, captured BEFORE the missing-key filter
    // below, so r(N_empty_groups) can report group presence rather than group
    // searchability. See _rm_compute_match_stats().
    ugid_all = (nu_all > 0 ? U[., 1] : J(0, 1, .))
    matched_using = (track_using ? J(nu_all, 1, 0) : J(0, 1, 0))

    if (nu > 0) {
        perm = selectindex(U[., 2] :< .)
        if (length(perm) < nu) {
            U = U[perm, .]
            nu = rows(U)
        }
    }

    // Sort using by (gid, key, uobs). The trailing uobs (col 3, unique) breaks
    // ties on equal keys: Mata's sort() does not order ties reproducibly across
    // calls, so without it nosort output listed tied using rows in a different
    // order on every run. The binary and overlap backends already break ties
    // the same way; all three must agree.
    if (nu > 0) {
        Usorted = sort(U, (1, 2, 3))
        ugid  = Usorted[., 1]
        ukeys = Usorted[., 2]
        uobs  = Usorted[., 3]
    }
    else {
        ugid  = J(0, 1, .)
        ukeys = J(0, 1, .)
        uobs  = J(0, 1, .)
    }

    // max_gid spans the UNFILTERED using rows: a group present only in
    // dropped-key rows must still get a gpresent_map slot.
    max_gid = (nm > 0 ? max(M[., 1]) : 0)
    if (nu_all > 0) max_gid = max((max_gid, max(ugid_all)))
    max_gid = (max_gid < . ? trunc(max_gid) : 0)
    if (max_gid > 0) {
        gstart_map = J(max_gid, 1, 0)
        gend_map = J(max_gid, 1, 0)
        for (u = 1; u <= nu; u++) {
            gid_i = trunc(ugid[u])
            if (gid_i >= 1 & gid_i <= max_gid) {
                if (gstart_map[gid_i] == 0) gstart_map[gid_i] = u
                gend_map[gid_i] = u
            }
        }
        gpresent_map = J(max_gid, 1, 0)
        for (u = 1; u <= nu_all; u++) {
            gid_i = trunc(ugid_all[u])
            if (gid_i >= 1 & gid_i <= max_gid) gpresent_map[gid_i] = 1
        }
    }
    else {
        gstart_map = J(0, 1, 0)
        gend_map = J(0, 1, 0)
        gpresent_map = J(0, 1, 0)
    }

    right_sweep = (sweep_mode == 2)

    n_pairs = 0
    n_matched_pairs = 0
    n_matched_master = 0
    match_counts = (compute_stats ? J(nm, 1, 0) : J(0, 1, 0))
    progress = (progress != 0 & nm > 100000)
    if (progress) {
        progress_step = ceil(nm / 10)
        progress_next = progress_step
        progress_last = 0
        printf("{txt}    Matching progress:")
    }
    if (!dryrun) {
        outcap = max((nm, 1024))
        mi = J(outcap, 1, .)
        ui = J(outcap, 1, .)
    }

    cur_gid = .
    gstart = 0
    gend = -1
    left = 0
    right = 0

    for (i = 1; i <= nm; i++) {
        g = M[i, 1]
        gid_i = trunc(g)
        // Open (missing) bounds. A missing high stays missing: Mata orders it
        // above every double, so the strict test of closed(left|none) still
        // admits a key equal to c(maxdouble). (The old maxdouble() sentinel
        // equals c(maxdouble) and excluded that key.) A missing low has no
        // such value -- mindouble() is storable -- so lo_open sends the row
        // down an explicit "no lower restriction" path below.
        //
        // A tolerance shift that leaves the double range is open too: Mata
        // returns missing on overflow, and low - t below every double (or
        // high + t above every double) restricts nothing. Clamping the shift
        // to mindouble()/maxdouble() instead made a strict closure drop a key
        // equal to that limit even though the widened bound lies beyond it.
        lo = M[i, 2]
        hi = M[i, 3]
        lo_search = lo - tolerance
        lo_open = (lo_search >= .)
        if (lo_open) lo_search = mindouble()
        hi_search = hi + tolerance
        if (hi_search >= .) hi_search = .
        mobs = M[i, 4]

        if (gid_i != cur_gid) {
            cur_gid = gid_i
            gstart = 0
            gend = -1
            if (gid_i >= 1 & gid_i <= rows(gstart_map)) {
                gstart = gstart_map[gid_i]
                gend = gend_map[gid_i]
            }
            left = gstart
            right = gstart
        }

        nmatch = 0
        // Emptiness is judged on the tolerance-widened bounds, so tolerance()
        // rescues an interval inverted only by representation noise (e.g.
        // low = 0.1 + 0.2 > high = 0.3). With tolerance(0) this is lo > hi.
        if (lo_open & !(lo_search > hi_search | gstart == 0)) {
            // No lower restriction: every key in the group from its first row,
            // inclusive. The end comes from a binary search so the shared sweep
            // pointers are not disturbed; open-low rows sort first in a group,
            // so later rows still advance those pointers monotonically.
            lft = gstart
            if (closed_code == 1 | closed_code == 3) {
                jhi = _rm_bsearch_right(ukeys, hi_search, gstart, gend)
            }
            else {
                jhi = _rm_bsearch_last_lt(ukeys, hi_search, gstart, gend)
            }
            rgt = (jhi == 0 ? gstart : jhi + 1)
            nmatch = rgt - lft
        }
        else if (!(lo_search > hi_search | gstart == 0)) {
            if (closed_code == 1 | closed_code == 2) {
                while (left <= gend) {
                    if (ukeys[left] >= lo_search) break
                    left++
                }
            }
            else {
                while (left <= gend) {
                    if (ukeys[left] > lo_search) break
                    left++
                }
            }
            if (right_sweep) {
                if (right < left) right = left
                if (closed_code == 1 | closed_code == 3) {
                    while (right <= gend) {
                        if (ukeys[right] > hi_search) break
                        right++
                    }
                }
                else {
                    while (right <= gend) {
                        if (ukeys[right] >= hi_search) break
                        right++
                    }
                }
            }
            else {
                if (closed_code == 1 | closed_code == 3) {
                    jhi = _rm_bsearch_right(ukeys, hi_search, gstart, gend)
                }
                else {
                    jhi = _rm_bsearch_last_lt(ukeys, hi_search, gstart, gend)
                }
                if (jhi == 0 | jhi < left) right = left
                else right = jhi + 1
            }
            lft = left
            rgt = right
            nmatch = rgt - lft
        }
        if (nmatch < 0) nmatch = 0

        if (nmatch == 0) {
            if (keep_unmatched_master) {
                if (maxpairs > 0 & (n_pairs + 1) > maxpairs) {
                    st_framecurrent(oldframe)
                    st_local("_rm_err_maxpairs", "1")
                    st_local("_rm_n_pairs", strofreal(n_pairs + 1))
                    return
                }
                n_pairs++
                if (!dryrun) {
                    if (n_pairs > rows(mi)) {
                        mi = mi \ J(rows(mi), 1, .)
                        ui = ui \ J(rows(ui), 1, .)
                    }
                    mi[n_pairs] = mobs
                    ui[n_pairs] = .
                }
            }
        }
        else {
            if (maxpairs > 0 & (n_pairs + nmatch) > maxpairs) {
                st_framecurrent(oldframe)
                st_local("_rm_err_maxpairs", "1")
                st_local("_rm_n_pairs", strofreal(n_pairs + nmatch))
                return
            }

            n_matched_pairs = n_matched_pairs + nmatch
            n_matched_master++
            if (compute_stats) match_counts[i] = nmatch
            if (!dryrun) {
                needed = n_pairs + nmatch
                while (needed > rows(mi)) {
                    mi = mi \ J(rows(mi), 1, .)
                    ui = ui \ J(rows(ui), 1, .)
                }
            }
            if (track_using) {
                matched_using[uobs[|lft, 1 \ rgt - 1, 1|], 1] =
                    J(nmatch, 1, 1)
            }
            if (!dryrun) {
                mi[|n_pairs + 1, 1 \ n_pairs + nmatch, 1|] =
                    J(nmatch, 1, mobs)
                ui[|n_pairs + 1, 1 \ n_pairs + nmatch, 1|] =
                    uobs[|lft, 1 \ rgt - 1, 1|]
            }
            n_pairs = n_pairs + nmatch
        }

        if (progress & i >= progress_next) {
            progress_pct = min((100, floor(100 * i / nm)))
            printf(" %g%%", progress_pct)
            progress_last = progress_pct
            progress_next = progress_next + progress_step
        }
    }
    if (progress) {
        if (progress_last < 100) printf(" 100%%")
        printf("\n")
    }

    n_unmatched_master = (compute_stats | assert_match ? nm - n_matched_master : .)
    if (track_using) {
        n_matched_using = (nu_all > 0 ? sum(matched_using :== 1) : 0)
        n_unmatched_using = (nu_all > 0 ? sum(matched_using :== 0) : 0)
    }
    else {
        n_matched_using = .
        n_unmatched_using = .
    }

    if (keep_unmatched_using & n_unmatched_using > 0) {
        if (maxpairs > 0 & (n_pairs + n_unmatched_using) > maxpairs) {
            st_framecurrent(oldframe)
            st_local("_rm_err_maxpairs", "1")
            st_local("_rm_n_pairs", strofreal(n_pairs + n_unmatched_using))
            return
        }
        for (u = 1; u <= nu_all; u++) {
            if (matched_using[u] == 0) {
                n_pairs++
                if (!dryrun) {
                    if (n_pairs > rows(mi)) {
                        mi = mi \ J(rows(mi), 1, .)
                        ui = ui \ J(rows(ui), 1, .)
                    }
                    mi[n_pairs] = .
                    ui[n_pairs] = u
                }
            }
        }
    }

    match_stats = _rm_compute_match_stats(match_counts, nm, max_gid, ///
        gpresent_map, M, compute_stats)

    if (!dryrun) _rm_store_pairs(out_frame, mi, ui, n_pairs, do_order,
        mi_var, ui_var)

    st_framecurrent(oldframe)
    _rm_post_pair_results(n_pairs, n_matched_pairs, n_matched_master, ///
        n_matched_using, n_unmatched_master, n_unmatched_using, match_stats)
}

void _rm_build_pairs(
    string scalar master_frame,
    string scalar using_frame,
    string scalar out_frame,
    real scalar keep_unmatched_master,
    real scalar keep_unmatched_using,
    real scalar maxpairs,
    real scalar closed_code,
    real scalar nearest_code,
    real scalar ties_code,
    real scalar tolerance,
    real scalar dryrun,
    real scalar progress,
    real scalar compute_stats,
    real scalar assert_match,
    real scalar assert_using,
    real scalar do_order,
    string scalar mi_var,
    string scalar ui_var
)
{
    string scalar oldframe
    real matrix M, U, Usorted
    real colvector mi, ui, perm, ukeys, uobs, ugid, match_counts
    real colvector gstart_map, gend_map, gpresent_map, ugid_all
    real colvector selected, allties, matched_using
    real rowvector match_stats
    real scalar nm, nu, nu_all, i, lo, hi, jlo, jhi, kk, n_pairs
    real scalar gstart, gend, mobs, g, outcap, nmatch, u
    real scalar mkey, before_pos, after_pos, before_dist, after_dist
    real scalar n_matched_pairs, n_matched_master
    real scalar n_unmatched_master, n_matched_using, n_unmatched_using
    real scalar progress_next, progress_step, progress_pct
    real scalar progress_last, lo_search, hi_search
    real scalar max_gid, gid_i, pos, target, needed
    real scalar track_using, ridx, lo_open

    oldframe = st_framecurrent()
    compute_stats = (compute_stats != 0)
    assert_match = (assert_match != 0)
    assert_using = (assert_using != 0)
    track_using = (compute_stats | assert_using | keep_unmatched_using)

    st_framecurrent(master_frame)
    M = st_data(., .)
    nm = rows(M)

    st_framecurrent(using_frame)
    U = st_data(., .)
    nu = rows(U)
    nu_all = nu
    // Group codes of every using row, captured BEFORE the missing-key filter
    // below, so r(N_empty_groups) can report group presence rather than group
    // searchability. See _rm_compute_match_stats().
    ugid_all = (nu_all > 0 ? U[., 1] : J(0, 1, .))
    matched_using = (track_using ? J(nu_all, 1, 0) : J(0, 1, 0))

    // Drop using rows with missing key
    if (nu > 0) {
        perm = selectindex(U[., 2] :< .)
        if (length(perm) < nu) {
            U = U[perm, .]
            nu = rows(U)
        }
    }

    // Missing (open) bounds are resolved per row in the loop below rather than
    // replaced here: a missing high stays missing (above every double), and a
    // missing low sets lo_open. See _rm_build_pairs_sweep().

    // Sort using by (gid, key, uobs). The trailing uobs (col 3, unique) is a
    // tiebreaker that makes the order of equal-key rows deterministic: Mata's
    // sort() does not order ties reproducibly across calls, so without it
    // ties(random) would pick a different row each run even under a fixed
    // seed(), and nosort output order would be unstable. Keys stay sorted, so
    // binary search is unaffected.
    if (nu > 0) {
        Usorted = sort(U, (1, 2, 3))
        ugid  = Usorted[., 1]
        ukeys = Usorted[., 2]
        uobs  = Usorted[., 3]
    }
    else {
        ugid  = J(0, 1, .)
        ukeys = J(0, 1, .)
        uobs  = J(0, 1, .)
    }

    // max_gid spans the UNFILTERED using rows: a group present only in
    // dropped-key rows must still get a gpresent_map slot.
    max_gid = (nm > 0 ? max(M[., 1]) : 0)
    if (nu_all > 0) max_gid = max((max_gid, max(ugid_all)))
    max_gid = (max_gid < . ? trunc(max_gid) : 0)
    if (max_gid > 0) {
        gstart_map = J(max_gid, 1, 0)
        gend_map = J(max_gid, 1, 0)
        for (u = 1; u <= nu; u++) {
            gid_i = trunc(ugid[u])
            if (gid_i >= 1 & gid_i <= max_gid) {
                if (gstart_map[gid_i] == 0) gstart_map[gid_i] = u
                gend_map[gid_i] = u
            }
        }
        gpresent_map = J(max_gid, 1, 0)
        for (u = 1; u <= nu_all; u++) {
            gid_i = trunc(ugid_all[u])
            if (gid_i >= 1 & gid_i <= max_gid) gpresent_map[gid_i] = 1
        }
    }
    else {
        gstart_map = J(0, 1, 0)
        gend_map = J(0, 1, 0)
        gpresent_map = J(0, 1, 0)
    }

    // Pre-allocate with doubling strategy
    n_pairs = 0
    n_matched_pairs = 0
    n_matched_master = 0
    match_counts = (compute_stats ? J(nm, 1, 0) : J(0, 1, 0))
    progress = (progress != 0 & nm > 100000)
    if (progress) {
        progress_step = ceil(nm / 10)
        progress_next = progress_step
        progress_last = 0
        printf("{txt}    Matching progress:")
    }
    if (!dryrun) {
        outcap = max((nm, 1024))
        mi = J(outcap, 1, .)
        ui = J(outcap, 1, .)
    }

    for (i = 1; i <= nm; i++) {
        g    = M[i, 1]
        lo   = M[i, 2]
        hi   = M[i, 3]
        // A missing bound, or a tolerance shift that overflows the double
        // range (Mata returns missing), is open on that side; see the sweep
        // backend. An open high stays missing, above every double.
        lo_search = lo - tolerance
        lo_open = (lo_search >= .)
        if (lo_open) lo_search = mindouble()
        hi_search = hi + tolerance
        if (hi_search >= .) hi_search = .
        mobs = M[i, 4]
        mkey = (nearest_code == 0 ? . : M[i, 5])

        // Empty only if inverted AFTER the tolerance widening (see the sweep
        // backend); with tolerance(0) this is lo > hi.
        if (lo_search > hi_search) {
            if (keep_unmatched_master) {
                if (maxpairs > 0 & (n_pairs + 1) > maxpairs) {
                    st_framecurrent(oldframe)
                    st_local("_rm_err_maxpairs", "1")
                    st_local("_rm_n_pairs", strofreal(n_pairs + 1))
                    return
                }
                n_pairs++
                if (!dryrun) {
                    if (n_pairs > rows(mi)) {
                        mi = mi \ J(rows(mi), 1, .)
                        ui = ui \ J(rows(ui), 1, .)
                    }
                    mi[n_pairs] = mobs
                    ui[n_pairs] = .
                }
            }
            continue
        }

        if (nu == 0) {
            jlo = 0
            jhi = -1
        }
        else {
            gstart = 0
            gend = 0
            gid_i = trunc(g)
            if (gid_i >= 1 & gid_i <= rows(gstart_map)) {
                gstart = gstart_map[gid_i]
                gend = gend_map[gid_i]
            }
            if (gstart == 0) {
                jlo = 0
                jhi = -1
            }
            else {
                if (closed_code == 1) {
                    jlo = _rm_bsearch_left(ukeys, lo_search, gstart, gend)
                    jhi = _rm_bsearch_right(ukeys, hi_search, gstart, gend)
                }
                else if (closed_code == 2) {
                    jlo = _rm_bsearch_left(ukeys, lo_search, gstart, gend)
                    jhi = _rm_bsearch_last_lt(ukeys, hi_search, gstart, gend)
                }
                else if (closed_code == 3) {
                    jlo = _rm_bsearch_first_gt(ukeys, lo_search, gstart, gend)
                    jhi = _rm_bsearch_right(ukeys, hi_search, gstart, gend)
                }
                else {
                    jlo = _rm_bsearch_first_gt(ukeys, lo_search, gstart, gend)
                    jhi = _rm_bsearch_last_lt(ukeys, hi_search, gstart, gend)
                }
                // An open low places no lower restriction, whatever closed()
                // says: a strict test against the mindouble() stand-in would
                // drop a stored key equal to it.
                if (lo_open) jlo = gstart
            }
        }

        nmatch = 0
        if (!(jlo == 0 | jlo > jhi)) {
            if (nearest_code == 0) {
                nmatch = jhi - jlo + 1
            }
            else if (mkey < .) {
                selected = J(0, 1, .)
                before_pos = _rm_bsearch_right(ukeys, mkey, jlo, jhi)
                after_pos = _rm_bsearch_left(ukeys, mkey, jlo, jhi)

                if (nearest_code == 1) {
                    if (before_pos != 0) {
                        selected = _rm_key_block_uobs(ukeys, uobs,
                            before_pos, jlo, jhi)
                    }
                }
                else if (nearest_code == 2) {
                    if (after_pos != 0) {
                        selected = _rm_key_block_uobs(ukeys, uobs,
                            after_pos, jlo, jhi)
                    }
                }
                else {
                    if (before_pos != 0 & after_pos != 0) {
                        before_dist = mkey - ukeys[before_pos]
                        after_dist = ukeys[after_pos] - mkey
                        if (before_dist < after_dist) {
                            selected = _rm_key_block_uobs(ukeys, uobs,
                                before_pos, jlo, jhi)
                        }
                        else if (after_dist < before_dist) {
                            selected = _rm_key_block_uobs(ukeys, uobs,
                                after_pos, jlo, jhi)
                        }
                        else {
                            selected = _rm_key_block_uobs(ukeys, uobs,
                                before_pos, jlo, jhi)
                            if (ukeys[before_pos] != ukeys[after_pos]) {
                                selected = selected \ _rm_key_block_uobs(
                                    ukeys, uobs, after_pos, jlo, jhi)
                            }
                        }
                    }
                    else if (before_pos != 0) {
                        selected = _rm_key_block_uobs(ukeys, uobs,
                            before_pos, jlo, jhi)
                    }
                    else if (after_pos != 0) {
                        selected = _rm_key_block_uobs(ukeys, uobs,
                            after_pos, jlo, jhi)
                    }
                }

                if (ties_code != 1 & rows(selected) > 1) {
                    allties = selected
                    if (ties_code == 2) {
                        // first: lowest original using obs number
                        selected = min(allties)
                    }
                    else if (ties_code == 3) {
                        // last: highest original using obs number
                        selected = max(allties)
                    }
                    else {
                        // random: one tied row drawn from Stata's RNG stream
                        // (seeded in the .ado when seed() is given). runiform()
                        // is in [0,1), so 1 + trunc(u*n) is uniform on 1..n;
                        // the clamp guards the FP edge only. allties is ordered
                        // by original using obs (the col-3 sort tiebreaker
                        // below), so the pick is reproducible under a given
                        // seed -- Mata sort() does NOT order ties determin-
                        // istically, so the tiebreaker is required here.
                        ridx = 1 + trunc(runiform(1, 1) * rows(allties))
                        if (ridx > rows(allties)) ridx = rows(allties)
                        selected = allties[ridx]
                    }
                }
                nmatch = rows(selected)
            }
        }

        if (nmatch == 0) {
            if (keep_unmatched_master) {
                if (maxpairs > 0 & (n_pairs + 1) > maxpairs) {
                    st_framecurrent(oldframe)
                    st_local("_rm_err_maxpairs", "1")
                    st_local("_rm_n_pairs", strofreal(n_pairs + 1))
                    return
                }
                n_pairs++
                if (!dryrun) {
                    if (n_pairs > rows(mi)) {
                        mi = mi \ J(rows(mi), 1, .)
                        ui = ui \ J(rows(ui), 1, .)
                    }
                    mi[n_pairs] = mobs
                    ui[n_pairs] = .
                }
            }
        }
        else {
            if (maxpairs > 0 & (n_pairs + nmatch) > maxpairs) {
                st_framecurrent(oldframe)
                st_local("_rm_err_maxpairs", "1")
                st_local("_rm_n_pairs", strofreal(n_pairs + nmatch))
                return
            }

            n_matched_pairs = n_matched_pairs + nmatch
            n_matched_master++
            if (compute_stats) match_counts[i] = nmatch
            if (nearest_code == 0) {
                if (!dryrun) {
                    needed = n_pairs + nmatch
                    while (needed > rows(mi)) {
                        mi = mi \ J(rows(mi), 1, .)
                        ui = ui \ J(rows(ui), 1, .)
                    }
                }
                if (track_using) {
                    matched_using[uobs[|jlo, 1 \ jhi, 1|], 1] =
                        J(nmatch, 1, 1)
                }
                if (!dryrun) {
                    mi[|n_pairs + 1, 1 \ n_pairs + nmatch, 1|] =
                        J(nmatch, 1, mobs)
                    ui[|n_pairs + 1, 1 \ n_pairs + nmatch, 1|] =
                        uobs[|jlo, 1 \ jhi, 1|]
                }
                n_pairs = n_pairs + nmatch
            }
            else {
                for (kk = 1; kk <= nmatch; kk++) {
                    if (track_using) matched_using[selected[kk]] = 1
                    if (dryrun) {
                        n_pairs++
                    }
                    else {
                        n_pairs++
                        if (n_pairs > rows(mi)) {
                            mi = mi \ J(rows(mi), 1, .)
                            ui = ui \ J(rows(ui), 1, .)
                        }
                        mi[n_pairs] = mobs
                        ui[n_pairs] = selected[kk]
                    }
                }
            }
        }

        if (progress & i >= progress_next) {
            progress_pct = min((100, floor(100 * i / nm)))
            printf(" %g%%", progress_pct)
            progress_last = progress_pct
            progress_next = progress_next + progress_step
        }
    }
    if (progress) {
        if (progress_last < 100) printf(" 100%%")
        printf("\n")
    }

    n_unmatched_master = (compute_stats | assert_match ? nm - n_matched_master : .)
    if (track_using) {
        n_matched_using = (nu_all > 0 ? sum(matched_using :== 1) : 0)
        n_unmatched_using = (nu_all > 0 ? sum(matched_using :== 0) : 0)
    }
    else {
        n_matched_using = .
        n_unmatched_using = .
    }

    if (keep_unmatched_using & n_unmatched_using > 0) {
        if (maxpairs > 0 & (n_pairs + n_unmatched_using) > maxpairs) {
            st_framecurrent(oldframe)
            st_local("_rm_err_maxpairs", "1")
            st_local("_rm_n_pairs", strofreal(n_pairs + n_unmatched_using))
            return
        }
        for (u = 1; u <= nu_all; u++) {
            if (matched_using[u] == 0) {
                n_pairs++
                if (!dryrun) {
                    if (n_pairs > rows(mi)) {
                        mi = mi \ J(rows(mi), 1, .)
                        ui = ui \ J(rows(ui), 1, .)
                    }
                    mi[n_pairs] = .
                    ui[n_pairs] = u
                }
            }
        }
    }

    match_stats = _rm_compute_match_stats(match_counts, nm, max_gid, ///
        gpresent_map, M, compute_stats)

    if (!dryrun) _rm_store_pairs(out_frame, mi, ui, n_pairs, do_order,
        mi_var, ui_var)

    st_framecurrent(oldframe)
    _rm_post_pair_results(n_pairs, n_matched_pairs, n_matched_master, ///
        n_matched_using, n_unmatched_master, n_unmatched_using, match_stats)
}


// ============================================================================
// _rm_build_pairs_overlap()
//
// Interval-overlap pair generation. Emits master x using pairs where the
// master interval [mlo, mhi] overlaps the using interval [ulo, uhi]:
//   closed(both): ulo <= mhi & uhi >= mlo  (touching endpoints count)
//   closed(none): ulo <  mhi & uhi >  mlo  (strict; touching excluded)
// tolerance shifts the comparison boundaries (mhi+tol, mlo-tol).
//
// Master work frame columns: 1=gid, 2=low, 3=high, 4=obs.
// Using  work frame columns: 1=gid, 2=ulo, 3=uhi, 4=obs.
//
// Reuses the same group-map, stats, unmatched-row, and output (__rm_mi/__rm_ui)
// contract as _rm_build_pairs.
//
// ALGORITHM: forward-scan plane sweep, run per by()-group over both sides
// sorted by lower bound. It is output sensitive -- O((M+U) log U + K) -- which
// the previous design was not: that one binary-searched a candidate prefix on
// ulo and then LINEARLY RESCANNED the whole prefix to filter on uhi, so data
// whose using intervals all start early and end early put every using row in
// the prefix and none in the output. Measured 0.257/0.935/3.637/15.129s at
// 2k/4k/8k/16k rows while returning zero pairs: quadratic comparison work for
// an empty result, which maxpairs() cannot guard because the pair count is 0.
//
// The sweep advances whichever side opens next and reports from the other:
//
//   master i opens first (mlo_s[i] < ulo[j])
//       every using k >= j with ulo[k] inside master i overlaps it
//   using j opens first (mlo_s[i] >= ulo[j])
//       every master k >= i with mlo_s[k] inside using j overlaps it
//
// Each branch tests ONE inequality; the other holds for free. When master i
// opens first, ulo[k] >= ulo[j] > mlo_s[i], and a nonempty using interval ends
// at or after it starts, so uhi[k] > mlo_s[i] without being compared. That is
// why the closure-aware nonemptiness screen below is load-bearing rather than
// cosmetic: the free half of each test is only sound once both intervals are
// known nonempty, so invalid rows are compacted OUT of the swept arrays (they
// still surface as unmatched using rows, the same disposition as before).
// The scan end points come from binary search, so a branch that reports nothing
// costs O(log U) instead of a full prefix walk. Every inner iteration then
// yields exactly one output pair, which is what bounds the sweep by K.
//
// Two passes run: the first counts each master's matches WITHOUT enumerating
// them (the count is a binary-searched range width, so it carries no K term and
// needs no per-pair memory), which lets the second pass write pairs straight
// into slots reserved in original master-row order. That ordering is the public
// contract -- pairs grouped by master, ascending in sorted-using position --
// and it is also what keeps the maxpairs() trigger point and its reported count
// identical to the old row-at-a-time loop.
//
// Output pairs are streamed, so the full Cartesian product is never
// materialized.
//
// DRIFT GUARD: the tvtools package keeps a slimmed inner-join copy of this
// overlap logic (_tvm_build_pairs_overlap in tvtools/_tvmerge_mata.ado). The two
// must stay behaviourally identical for the closed-boundary, zero-tolerance,
// inner-join case; tvtools/qa/test_tvm_overlap_drift_guard.do pins them together.
// If you change overlap semantics here, update that copy and re-run its guard.
// ============================================================================

// Closure-aware interval-nonemptiness predicate, applied symmetrically to the
// master and using sides. An interval describes a genuine, nonempty region only
// if its bounds are ordered:
//   closed(both) -> [lo,hi] is nonempty iff lo <= hi; lo == hi is the valid
//                   degenerate single point.
//   closed(none) -> (lo,hi) is nonempty iff lo <  hi; the open degenerate
//                   interval (x,x) contains nothing.
// Inverted bounds (lo > hi) are empty under either closure, so an inverted
// using interval can never be a genuine overlap match.
//
// A using interval is judged on its raw bounds (after open-ended
// missing->+/-inf substitution): tolerance() widens only the master interval,
// so it never promotes an empty using interval into a nonempty one. A master
// interval is judged on its tolerance-widened bounds (low - t, high + t), as
// in point mode, so tolerance() rescues one inverted only by decimal noise.
// Screening the two cross-interval inequalities alone is insufficient, because
// those are sufficient only once both intervals are known to be nonempty.
real scalar _rm_interval_nonempty(
    real scalar lo,
    real scalar hi,
    real scalar both
)
{
    return(both ? (lo <= hi) : (lo < hi))
}

// Does master i open strictly before using j? Open lows are -inf: two open
// lows tie (the using row then "opens first", as for equal finite lows), an
// open low precedes every finite one, and otherwise the stored lows compare.
// When this is true, using j and every later using row in the group has a
// finite low (open lows sort first), so the master-first branch can
// binary-search the stored using lows directly.
real scalar _rm_overlap_m_first(
    real scalar mopen,
    real scalar mlo,
    real scalar uopen,
    real scalar ulo
)
{
    if (uopen) return(0)
    if (mopen) return(1)
    return(mlo < ulo)
}

// Last master position in [i, me] whose low lies below (closed(none)) or at
// (closed(both)) a using row's high, or 0 if none. Masters with an open low
// (-inf) always qualify and form the prefix of the range (they sort first in
// a group; vmnegopen = -open is nondecreasing), so they are counted without
// comparing their mindouble() placeholder, which can equal a stored high.
real scalar _rm_overlap_master_end(
    real colvector vmlo,
    real colvector vmnegopen,
    real scalar target,
    real scalar i,
    real scalar me,
    real scalar both
)
{
    real scalar lastopen, s, e

    lastopen = _rm_bsearch_right(vmnegopen, -1, i, me)
    s = (lastopen ? lastopen + 1 : i)
    e = 0
    if (s <= me) {
        e = (both ? _rm_bsearch_right(vmlo, target, s, me)
                  : _rm_bsearch_last_lt(vmlo, target, s, me))
    }
    if (e == 0) e = lastopen
    return(e)
}

// Forward-scan sweep over one group, COUNTING pass. Adds each master's match
// count to cnt_point (a point add, when the master opens first) or to cnt_diff
// (a difference array, when a using row opens first and reports a contiguous
// RANGE of masters at once). Neither branch enumerates pairs -- the count is
// the width of a binary-searched range -- so this pass costs O((m+u) log u)
// with no K term and no per-pair storage. cnt_diff is prefix-summed by the
// caller; every +1 at i has its -1 at e+1 within the same group, so the running
// sum returns to zero at each group boundary and one global pass suffices.
//
// Indices are positions in the caller's compacted, group-sorted valid arrays.
void _rm_overlap_count_group(
    real colvector vmlo,
    real colvector vmhi,
    real colvector vmopen,
    real colvector vmnegopen,
    real colvector vulo,
    real colvector vuhi,
    real colvector vuopen,
    real scalar ms,
    real scalar me,
    real scalar us,
    real scalar ue,
    real scalar both,
    real colvector cnt_point,
    real colvector cnt_diff
)
{
    real scalar i, j, e

    i = ms
    j = us
    while (i <= me & j <= ue) {
        if (_rm_overlap_m_first(vmopen[i], vmlo[i], vuopen[j], vulo[j])) {
            e = (both ? _rm_bsearch_right(vulo, vmhi[i], j, ue)
                      : _rm_bsearch_last_lt(vulo, vmhi[i], j, ue))
            if (e >= j) cnt_point[i] = cnt_point[i] + (e - j + 1)
            i++
        }
        else {
            e = _rm_overlap_master_end(vmlo, vmnegopen, vuhi[j], i, me, both)
            if (e >= i) {
                cnt_diff[i] = cnt_diff[i] + 1
                cnt_diff[e + 1] = cnt_diff[e + 1] - 1
            }
            j++
        }
    }
}

// Forward-scan sweep over one group, EMITTING pass. Same traversal as the
// counting pass. Master-owned contiguous ranges are written as blocks; the
// using-owned scatter stays scalar because vector-index assignment was slower
// on the measured large-overlap workload.
//
// cursor holds, per ORIGINAL master row, the next output slot reserved for that
// master; the caller sized those blocks from the counting pass. Writing through
// cursor is what restores original master-row order from a sweep that visits
// masters in lower-bound order. Within one master the pairs still land
// ascending in sorted-using position, because a master's range-reported pairs
// (using j opens first) all precede its own opening event, and both branches
// walk ascending.
void _rm_overlap_emit_group(
    real colvector vmlo,
    real colvector vmhi,
    real colvector vmopen,
    real colvector vmnegopen,
    real colvector vmidx,
    real colvector vulo,
    real colvector vuhi,
    real colvector vuopen,
    real colvector vuobs,
    real scalar ms,
    real scalar me,
    real scalar us,
    real scalar ue,
    real scalar both,
    real colvector mobs_all,
    real colvector cursor,
    real colvector mi,
    real colvector ui,
    real colvector matched_using,
    real scalar track_using,
    real scalar dryrun
)
{
    real scalar i, j, e, k, idx, target, n, s0, slot

    i = ms
    j = us
    while (i <= me & j <= ue) {
        if (_rm_overlap_m_first(vmopen[i], vmlo[i], vuopen[j], vulo[j])) {
            e = (both ? _rm_bsearch_right(vulo, vmhi[i], j, ue)
                      : _rm_bsearch_last_lt(vulo, vmhi[i], j, ue))
            idx = vmidx[i]
            n = e - j + 1
            if (n > 0) {
                if (track_using) {
                    matched_using[vuobs[|j, 1 \ e, 1|], 1] = J(n, 1, 1)
                }
                if (!dryrun) {
                    s0 = cursor[idx]
                    mi[|s0, 1 \ s0 + n - 1, 1|] = J(n, 1, mobs_all[idx])
                    ui[|s0, 1 \ s0 + n - 1, 1|] = vuobs[|j, 1 \ e, 1|]
                }
                cursor[idx] = cursor[idx] + n
            }
            i++
        }
        else {
            e = _rm_overlap_master_end(vmlo, vmnegopen, vuhi[j], i, me, both)
            target = vuobs[j]
            n = e - i + 1
            if (n > 0) {
                // Hoist this out of the scatter loop: every pair has the same
                // using target.
                if (track_using) matched_using[target] = 1
                for (k = i; k <= e; k++) {
                    idx = vmidx[k]
                    if (!dryrun) {
                        slot = cursor[idx]
                        mi[slot] = mobs_all[idx]
                        ui[slot] = target
                    }
                    cursor[idx] = cursor[idx] + 1
                }
            }
            j++
        }
    }
}

void _rm_build_pairs_overlap(
    string scalar master_frame,
    string scalar using_frame,
    string scalar out_frame,
    real scalar keep_unmatched_master,
    real scalar keep_unmatched_using,
    real scalar maxpairs,
    real scalar closed_code,
    real scalar tolerance,
    real scalar dryrun,
    real scalar progress,
    real scalar compute_stats,
    real scalar assert_match,
    real scalar assert_using,
    real scalar do_order,
    string scalar mi_var,
    string scalar ui_var
)
{
    string scalar oldframe
    real matrix M, U, Usorted, VM
    real colvector mi, ui, ulo, uhi, uobs, ugid, match_counts, uvalid
    real colvector gstart_map, gend_map, matched_using, mobs_all
    real colvector vmgid, vmlo, vmhi, vmidx, vugid, vulo, vuhi, vuobs
    real colvector vgstart_map, vgend_map, cnt_point, cnt_diff, counts_all
    real colvector cursor
    real rowvector match_stats
    real scalar nm, nu, nu_all, i, n_pairs
    real scalar outcap, nmatch, u, p, needed
    real scalar n_matched_pairs, n_matched_master
    real scalar n_unmatched_master, n_matched_using, n_unmatched_using
    real scalar progress_next, progress_step, progress_pct, progress_last
    real scalar max_gid, gid_i, track_using, both
    real scalar nvm, nvu, a, b, g, us, ue, running, need_emit
    real scalar mlo_s, mhi_s, mlo_open
    real colvector uopen, vuopen, vmopen, vmnegopen

    oldframe = st_framecurrent()
    keep_unmatched_using = (keep_unmatched_using != 0)
    compute_stats = (compute_stats != 0)
    assert_match = (assert_match != 0)
    assert_using = (assert_using != 0)
    track_using = (compute_stats | assert_using | keep_unmatched_using)
    both = (closed_code == 1)

    st_framecurrent(master_frame)
    M = st_data(., .)
    nm = rows(M)

    st_framecurrent(using_frame)
    U = st_data(., .)
    nu = rows(U)
    nu_all = nu
    matched_using = (track_using ? J(nu_all, 1, 0) : J(0, 1, 0))

    // Open-ended bounds. A missing high stays missing, which Mata orders
    // above every double and so acts as +inf. A missing low has no such value
    // (mindouble() is itself storable, as 2*c(mindouble)), so it is carried as
    // an explicit open flag (using column 5) and given mindouble() only as a
    // placeholder; every lower-bound comparison consults the flag first. Open
    // lows sort FIRST within a group, so they form a prefix the sweep treats
    // as -inf. Stand-ins alone were wrong under closed(none) at the limits:
    // (c(maxdouble), .) was judged empty, and (., 2*c(mindouble)) was judged
    // empty or failed to overlap an open-low counterpart.
    U = (nu > 0 ? (U, (U[., 2] :>= .)) : J(0, 5, .))
    for (u = 1; u <= nu; u++) {
        if (U[u, 5]) U[u, 2] = mindouble()
    }

    // Sort using by (gid, ulo, uobs). The trailing uobs (col 4, unique) is a
    // tiebreaker that makes the order of equal-(gid, ulo) rows deterministic:
    // Mata's sort() does not order ties reproducibly across calls, so without
    // it the pair order emitted for a master row (and hence nosort output
    // order) would be unstable. Keys stay sorted, so binary search is
    // unaffected.
    if (nu > 0) {
        Usorted = sort(U, (1, -5, 2, 4))
        ugid = Usorted[., 1]
        ulo  = Usorted[., 2]
        uhi  = Usorted[., 3]
        uobs = Usorted[., 4]
        uopen = Usorted[., 5]
        // Screen using intervals for closure-aware nonemptiness. Invalid
        // (inverted or open-degenerate) rows stay in the arrays so the binary
        // search and group map are untouched, but they can never be emitted as
        // a match. Because matched_using is only set when a pair is emitted,
        // they surface as unmatched using rows under unmatched(using|both),
        // which is the correct disposition for an empty interval.
        uvalid = J(nu, 1, 0)
        for (u = 1; u <= nu; u++) {
            uvalid[u] = (uopen[u] | _rm_interval_nonempty(ulo[u], uhi[u], both))
        }
    }
    else {
        ugid = J(0, 1, .)
        ulo  = J(0, 1, .)
        uhi  = J(0, 1, .)
        uobs = J(0, 1, .)
        uopen = J(0, 1, .)
        uvalid = J(0, 1, .)
    }

    max_gid = (nm > 0 ? max(M[., 1]) : 0)
    if (nu > 0) max_gid = max((max_gid, max(ugid)))
    max_gid = (max_gid < . ? trunc(max_gid) : 0)
    if (max_gid > 0) {
        gstart_map = J(max_gid, 1, 0)
        gend_map = J(max_gid, 1, 0)
        for (u = 1; u <= nu; u++) {
            gid_i = trunc(ugid[u])
            if (gid_i >= 1 & gid_i <= max_gid) {
                if (gstart_map[gid_i] == 0) gstart_map[gid_i] = u
                gend_map[gid_i] = u
            }
        }
    }
    else {
        gstart_map = J(0, 1, 0)
        gend_map = J(0, 1, 0)
    }

    // ---- Compact the valid rows into the swept arrays ----------------------
    // The sweep's free half-test (see the algorithm note above) is sound only
    // for nonempty intervals, so invalid rows are removed rather than skipped
    // mid-scan. Their disposition is unchanged: an invalid using row is never
    // marked matched, so it still surfaces under unmatched(using|both), and an
    // invalid master row still reports zero matches.
    //
    // gstart_map/gend_map above are deliberately NOT rebuilt from the compacted
    // rows. _rm_compute_match_stats() reads gstart_map as its gpresent_map, to
    // decide whether a master's group had any using rows at all -- a property of
    // the data, not of interval validity: a group holding only inverted using
    // rows is not an empty group. Overlap mode never drops a using row before
    // this point (a missing bound becomes +/-inf), so gstart_map here already IS
    // the presence map; the point backends must build a separate one because
    // they filter missing-key rows out first.
    nvu = 0
    for (u = 1; u <= nu; u++) {
        if (uvalid[u]) nvu++
    }
    vugid = J(nvu, 1, .)
    vulo  = J(nvu, 1, .)
    vuhi  = J(nvu, 1, .)
    vuobs = J(nvu, 1, .)
    vuopen = J(nvu, 1, .)
    p = 0
    for (u = 1; u <= nu; u++) {
        if (uvalid[u]) {
            p++
            vugid[p] = ugid[u]
            vulo[p]  = ulo[u]
            vuhi[p]  = uhi[u]
            vuobs[p] = uobs[u]
            vuopen[p] = uopen[u]
        }
    }

    // Per-gid ranges into the COMPACTED using rows. Compaction preserves the
    // (gid, ulo, uobs) order, so groups stay contiguous and no re-sort is needed.
    if (max_gid > 0) {
        vgstart_map = J(max_gid, 1, 0)
        vgend_map = J(max_gid, 1, 0)
        for (u = 1; u <= nvu; u++) {
            gid_i = trunc(vugid[u])
            if (gid_i >= 1 & gid_i <= max_gid) {
                if (vgstart_map[gid_i] == 0) vgstart_map[gid_i] = u
                vgend_map[gid_i] = u
            }
        }
    }
    else {
        vgstart_map = J(0, 1, 0)
        vgend_map = J(0, 1, 0)
    }

    // Valid master rows, tolerance-shifted, sorted by (gid, mlo_s, orig row).
    // Master validity is judged on the SHIFTED bounds (mlo - t, mhi + t), as
    // in the point backends: tolerance() is documented as absorbing decimal
    // representation noise, and a master interval inverted only by that noise
    // (low = 0.1 + 0.2 > high = 0.3) must not silently match nothing. With
    // tolerance(0) the shifted bounds are the raw bounds. Using-side validity
    // stays on the RAW bounds (uvalid above): tolerance() widens only the
    // master interval, never a using interval, so it does not promote an empty
    // using interval -- and r(N_using_inverted) counts the same raw inversion.
    //
    // Screening the shifted bounds is also what the sweep needs: its free
    // half-test assumes mlo_s <= mhi_s (closed(both)) or mlo_s < mhi_s
    // (closed(none)) for every swept master row.
    //
    // Column 4 carries the original master row index -- it makes ties
    // reproducible (Mata's sort() does not order them deterministically) and is
    // how the emit pass finds its way back to original row order.
    // Column 5 is the open-low flag, sorted first within a group as on the
    // using side.
    VM = J(nm, 5, .)
    p = 0
    for (i = 1; i <= nm; i++) {
        // A missing bound, or a tolerance shift that overflows the double
        // range (Mata returns missing), is open on that side; see the point
        // sweep backend. An open high stays missing, i.e. +inf.
        mlo_s = M[i, 2] - tolerance
        mlo_open = (mlo_s >= .)
        if (mlo_open) mlo_s = mindouble()
        mhi_s = M[i, 3] + tolerance
        if (mhi_s >= .) mhi_s = .
        if (mlo_open | _rm_interval_nonempty(mlo_s, mhi_s, both)) {
            p++
            VM[p, 1] = M[i, 1]
            VM[p, 2] = mlo_s
            VM[p, 3] = mhi_s
            VM[p, 4] = i
            VM[p, 5] = mlo_open
        }
    }
    nvm = p
    VM = (nvm > 0 ? VM[|1, 1 \ nvm, 5|] : J(0, 5, .))
    if (nvm > 0) {
        VM = sort(VM, (1, -5, 2, 4))
        vmgid = VM[., 1]
        vmlo  = VM[., 2]
        vmhi  = VM[., 3]
        vmidx = VM[., 4]
        vmopen = VM[., 5]
    }
    else {
        vmgid = J(0, 1, .)
        vmlo  = J(0, 1, .)
        vmhi  = J(0, 1, .)
        vmidx = J(0, 1, .)
        vmopen = J(0, 1, .)
    }
    vmnegopen = -vmopen
    VM = J(0, 0, .)

    // ---- Sweep pass 1: how many matches does each master have? -------------
    cnt_point = J(nvm, 1, 0)
    cnt_diff = J(nvm + 1, 1, 0)
    a = 1
    while (a <= nvm) {
        g = vmgid[a]
        b = a
        // Mata's & does not short-circuit, so the bound check cannot be folded
        // into the loop condition alongside vmgid[b+1].
        while (b < nvm) {
            if (vmgid[b + 1] != g) break
            b++
        }
        gid_i = trunc(g)
        us = 0
        ue = -1
        if (gid_i >= 1 & gid_i <= rows(vgstart_map)) {
            us = vgstart_map[gid_i]
            ue = vgend_map[gid_i]
        }
        if (us != 0) {
            _rm_overlap_count_group(vmlo, vmhi, vmopen, vmnegopen, ///
                vulo, vuhi, vuopen, a, b, us, ue, both, cnt_point, cnt_diff)
        }
        a = b + 1
    }

    counts_all = J(nm, 1, 0)
    running = 0
    for (a = 1; a <= nvm; a++) {
        running = running + cnt_diff[a]
        counts_all[vmidx[a]] = cnt_point[a] + running
    }

    // ---- Reserve output slots, walking masters in ORIGINAL row order -------
    // Counts are known before a single pair is written, so the maxpairs() limit
    // trips at the same master row, with the same reported count, as the old
    // row-at-a-time loop did.
    n_pairs = 0
    n_matched_pairs = 0
    n_matched_master = 0
    match_counts = (compute_stats ? J(nm, 1, 0) : J(0, 1, 0))
    cursor = J(nm, 1, 0)
    progress = (progress != 0 & nm > 100000)
    if (progress) {
        progress_step = ceil(nm / 10)
        progress_next = progress_step
        progress_last = 0
        printf("{txt}    Matching progress:")
    }
    if (!dryrun) {
        outcap = max((nm, 1024))
        mi = J(outcap, 1, .)
        ui = J(outcap, 1, .)
    }
    else {
        // Assigned even though a dry run writes no pairs: the emit pass still
        // runs when using-side tracking is on, and Mata cannot pass an
        // unassigned variable.
        mi = J(0, 1, .)
        ui = J(0, 1, .)
    }

    for (i = 1; i <= nm; i++) {
        nmatch = counts_all[i]

        if (nmatch == 0) {
            if (keep_unmatched_master) {
                if (maxpairs > 0 & (n_pairs + 1) > maxpairs) {
                    st_framecurrent(oldframe)
                    st_local("_rm_err_maxpairs", "1")
                    st_local("_rm_n_pairs", strofreal(n_pairs + 1))
                    return
                }
                n_pairs++
                if (!dryrun) {
                    if (n_pairs > rows(mi)) {
                        mi = mi \ J(rows(mi), 1, .)
                        ui = ui \ J(rows(ui), 1, .)
                    }
                    mi[n_pairs] = M[i, 4]
                    ui[n_pairs] = .
                }
            }
        }
        else {
            if (maxpairs > 0 & (n_pairs + nmatch) > maxpairs) {
                st_framecurrent(oldframe)
                st_local("_rm_err_maxpairs", "1")
                st_local("_rm_n_pairs", strofreal(n_pairs + nmatch))
                return
            }

            n_matched_pairs = n_matched_pairs + nmatch
            n_matched_master++
            if (compute_stats) match_counts[i] = nmatch
            if (!dryrun) {
                needed = n_pairs + nmatch
                while (needed > rows(mi)) {
                    mi = mi \ J(rows(mi), 1, .)
                    ui = ui \ J(rows(ui), 1, .)
                }
            }
            cursor[i] = n_pairs + 1
            n_pairs = n_pairs + nmatch
        }

        if (progress & i >= progress_next) {
            progress_pct = min((100, floor(100 * i / nm)))
            printf(" %g%%", progress_pct)
            progress_last = progress_pct
            progress_next = progress_next + progress_step
        }
    }
    if (progress) {
        if (progress_last < 100) printf(" 100%%")
        printf("\n")
    }

    // ---- Sweep pass 2: write the pairs into the reserved slots -------------
    // Skipped only when nothing could observe it: a dry run that tracks no
    // using-side state neither writes mi/ui nor reads matched_using.
    need_emit = ((!dryrun) | track_using)
    if (need_emit & n_matched_pairs > 0) {
        mobs_all = M[., 4]
        a = 1
        while (a <= nvm) {
            g = vmgid[a]
            b = a
            while (b < nvm) {
                if (vmgid[b + 1] != g) break
                b++
            }
            gid_i = trunc(g)
            us = 0
            ue = -1
            if (gid_i >= 1 & gid_i <= rows(vgstart_map)) {
                us = vgstart_map[gid_i]
                ue = vgend_map[gid_i]
            }
            if (us != 0) {
                _rm_overlap_emit_group(vmlo, vmhi, vmopen, vmnegopen, ///
                    vmidx, vulo, vuhi, vuopen, vuobs, ///
                    a, b, us, ue, both, mobs_all, cursor, mi, ui, ///
                    matched_using, track_using, dryrun)
            }
            a = b + 1
        }
    }

    n_unmatched_master = (compute_stats | assert_match ? nm - n_matched_master : .)
    if (track_using) {
        n_matched_using = (nu_all > 0 ? sum(matched_using :== 1) : 0)
        n_unmatched_using = (nu_all > 0 ? sum(matched_using :== 0) : 0)
    }
    else {
        n_matched_using = .
        n_unmatched_using = .
    }

    if (keep_unmatched_using & n_unmatched_using > 0) {
        if (maxpairs > 0 & (n_pairs + n_unmatched_using) > maxpairs) {
            st_framecurrent(oldframe)
            st_local("_rm_err_maxpairs", "1")
            st_local("_rm_n_pairs", strofreal(n_pairs + n_unmatched_using))
            return
        }
        for (u = 1; u <= nu_all; u++) {
            if (matched_using[u] == 0) {
                n_pairs++
                if (!dryrun) {
                    if (n_pairs > rows(mi)) {
                        mi = mi \ J(rows(mi), 1, .)
                        ui = ui \ J(rows(ui), 1, .)
                    }
                    mi[n_pairs] = .
                    ui[n_pairs] = u
                }
            }
        }
    }

    match_stats = _rm_compute_match_stats(match_counts, nm, max_gid, ///
        gstart_map, M, compute_stats)

    if (!dryrun) _rm_store_pairs(out_frame, mi, ui, n_pairs, do_order,
        mi_var, ui_var)

    st_framecurrent(oldframe)
    _rm_post_pair_results(n_pairs, n_matched_pairs, n_matched_master, ///
        n_matched_using, n_unmatched_master, n_unmatched_using, match_stats)
}


real scalar _rm_bsearch_left(
    real colvector keys,
    real scalar target,
    real scalar lo0,
    real scalar hi0
)
{
    real scalar lo, hi, mid, result

    lo = lo0
    hi = hi0
    result = 0
    while (lo <= hi) {
        mid = trunc((lo + hi) / 2)
        if (keys[mid] >= target) {
            result = mid
            hi = mid - 1
        }
        else {
            lo = mid + 1
        }
    }
    return(result)
}


real scalar _rm_bsearch_right(
    real colvector keys,
    real scalar target,
    real scalar lo0,
    real scalar hi0
)
{
    real scalar lo, hi, mid, result

    lo = lo0
    hi = hi0
    result = 0
    while (lo <= hi) {
        mid = trunc((lo + hi) / 2)
        if (keys[mid] <= target) {
            result = mid
            lo = mid + 1
        }
        else {
            hi = mid - 1
        }
    }
    return(result)
}


real scalar _rm_bsearch_first_gt(
    real colvector keys,
    real scalar target,
    real scalar lo0,
    real scalar hi0
)
{
    real scalar lo, hi, mid, result

    lo = lo0
    hi = hi0
    result = 0
    while (lo <= hi) {
        mid = trunc((lo + hi) / 2)
        if (keys[mid] > target) {
            result = mid
            hi = mid - 1
        }
        else {
            lo = mid + 1
        }
    }
    return(result)
}


real scalar _rm_bsearch_last_lt(
    real colvector keys,
    real scalar target,
    real scalar lo0,
    real scalar hi0
)
{
    real scalar lo, hi, mid, result

    lo = lo0
    hi = hi0
    result = 0
    while (lo <= hi) {
        mid = trunc((lo + hi) / 2)
        if (keys[mid] < target) {
            result = mid
            lo = mid + 1
        }
        else {
            hi = mid - 1
        }
    }
    return(result)
}


real colvector _rm_key_block_uobs(
    real colvector keys,
    real colvector obs,
    real scalar pos,
    real scalar lo,
    real scalar hi
)
{
    real scalar first, last, key

    if (pos == 0) return(J(0, 1, .))

    key = keys[pos]
    first = pos
    while (first > lo) {
        if (keys[first - 1] != key) break
        first--
    }

    last = pos
    while (last < hi) {
        if (keys[last + 1] != key) break
        last++
    }

    return(obs[first..last])
}


// Copy a value column from a thin work frame back to arbitrary observation
// positions in a destination frame. The group catalog avoids merge entirely:
// Stata's merge uses __000000-style internals that are global across frames and
// can delete a legal same-named user variable even when merge runs elsewhere.
void _rm_store_indexed(
    string scalar src_frame,
    string scalar obs_var,
    string scalar value_var,
    string scalar dest_frame,
    string scalar out_var)
{
    string scalar oldframe
    real colvector idx, values

    oldframe = st_framecurrent()
    st_framecurrent(src_frame)
    idx = st_data(., obs_var)
    values = st_data(., value_var)

    st_framecurrent(dest_frame)
    if (rows(idx) > 0) {
        if (any(idx :< 1) | any(idx :> st_nobs()) | any(idx :!= floor(idx))) {
            st_framecurrent(oldframe)
            _error(498)
        }
        st_store(idx, out_var, values)
    }
    st_framecurrent(oldframe)
}


// ============================================================================
// Value-label collision resolution.
//
// Value-label definitions are frame-scoped and keyed by name, so a using
// variable whose label name is already defined in the output frame (by a master
// variable materialized earlier) used to silently inherit the master's map: a
// carried code kept its number but acquired the master's meaning, or lost its
// meaning entirely. That is silent semantic corruption at rc=0 -- decode on the
// carried variable returns the wrong text.
//
// Definitions are therefore compared by value/text pairs. An identical
// definition is shared (the common case: both sides labelled from one codebook,
// which must NOT produce a rename). A genuine conflict gets the incoming
// definition copied under a collision-free name, and any later variable
// carrying that same map reuses the copy rather than minting another.
// ============================================================================

// Is the definition already stored under `nm' identical to (vals, txt)?
// Compared as ordered sets: st_vlload's row order is not part of the contract,
// but label codes are unique within a name, so order(vals, 1) has no ties and
// the comparison is deterministic.
real scalar _rm_vl_same(string scalar nm, real colvector vals,
    string colvector txt)
{
    real colvector evals, o1, o2
    string colvector etxt

    st_vlload(nm, evals, etxt)
    if (rows(evals) != rows(vals)) return(0)
    if (rows(vals) == 0) return(1)
    o1 = order(vals, 1)
    o2 = order(evals, 1)
    if (vals[o1] != evals[o2]) return(0)
    if (txt[o1] != etxt[o2]) return(0)
    return(1)
}

// The k-th collision-free candidate name derived from `base'. Stata caps label
// names at 32 characters, so the base is truncated to make room for the suffix
// rather than producing an over-long name that st_vlmodify would reject.
string scalar _rm_vl_candidate(string scalar base, real scalar k)
{
    string scalar sfx, b

    sfx = (k == 1 ? "_U" : "_U" + strofreal(k))
    b = base
    if (strlen(b) + strlen(sfx) > 32) {
        b = substr(b, 1, 32 - strlen(sfx))
    }
    return(b + sfx)
}

// 1 if `nm' is unavailable as a label name in the CURRENT frame: either a
// definition already exists under it, or some variable is already ATTACHED to
// it. Stata permits an attachment to a name that was never defined, and
// rangematch preserves such dangling attachments, so st_vlexists() alone
// reports a dangling name as free. Defining it there silently hands the
// dangling variable the incoming variable's meanings -- the value changes
// meaning at rc=0, with nothing in the output to show it.
real scalar _rm_vl_taken(string scalar nm)
{
    real scalar j, nv

    if (st_vlexists(nm)) return(1)
    nv = st_nvar()
    for (j = 1; j <= nv; j++) {
        if (st_varvaluelabel(j) == nm) return(1)
    }
    return(0)
}

// The name under which a DANGLING attachment (attached in the source, never
// defined there) is carried into the current frame. Attaching the source name
// verbatim would give the variable whatever definition the output frame
// already holds under that name, so a name that is already defined here is
// replaced by a free one. The attachment stays dangling either way.
string scalar _rm_vl_resolve_dangling(string scalar vvl)
{
    string scalar cand
    real scalar k

    if (!st_vlexists(vvl)) return(vvl)

    for (k = 1; k <= 999; k++) {
        cand = _rm_vl_candidate(vvl, k)
        if (!_rm_vl_taken(cand)) return(cand)
    }
    _error("unable to derive a collision-free value-label name from " + vvl)
}

// Return the label name to attach in the CURRENT frame for a variable whose
// source definition is (vals, txt) under the name `vvl', creating or reusing a
// renamed copy on conflict. Availability is judged by _rm_vl_taken(), not by
// st_vlexists(): a name carrying only a dangling attachment is taken.
string scalar _rm_vl_resolve(string scalar vvl, real colvector vals,
    string colvector txt)
{
    string scalar cand
    real scalar k

    if (!_rm_vl_taken(vvl)) {
        st_vlmodify(vvl, vals, txt)
        return(vvl)
    }
    if (st_vlexists(vvl) & _rm_vl_same(vvl, vals, txt)) return(vvl)

    for (k = 1; k <= 999; k++) {
        cand = _rm_vl_candidate(vvl, k)
        if (!_rm_vl_taken(cand)) {
            st_vlmodify(cand, vals, txt)
            return(cand)
        }
        if (st_vlexists(cand) & _rm_vl_same(cand, vals, txt)) return(cand)
    }
    // Never pad or fall back to the wrong map: an unresolvable name must error
    // rather than silently attach a definition that means something else.
    _error("unable to derive a collision-free value-label name from " + vvl)
}

// Copy master value-label definitions that no materialized variable carried
// into the output frame. Attached definitions travel with their variables in
// _rm_materialize(); a definition attached to NO variable was dropped, so the
// rebuilt output lost labels that merge (which leaves the master in place)
// keeps. Called after the master variables and BEFORE the using variables, so
// a master definition keeps its own name and a conflicting using mapping is the
// one _rm_vl_resolve() moves to a collision-free name.
void _rm_copy_vl_defs(
    string scalar src_frame,
    string scalar out_frame,
    string rowvector names
)
{
    string scalar oldframe
    string colvector vltxt
    real colvector vlvals
    real scalar j

    oldframe = st_framecurrent()
    for (j = 1; j <= cols(names); j++) {
        st_framecurrent(src_frame)
        if (!st_vlexists(names[j])) continue
        st_vlload(names[j], vlvals, vltxt)
        if (rows(vlvals) == 0) continue
        st_framecurrent(out_frame)
        if (!st_vlexists(names[j])) st_vlmodify(names[j], vlvals, vltxt)
    }
    st_framecurrent(oldframe)
}

void _rm_materialize(
    string scalar out_frame,
    string scalar src_frame,
    string scalar index_var,
    string rowvector src_vars,
    string rowvector out_vars,
    string scalar widen_frame,
    string rowvector widen_vars
)
{
    string scalar oldframe, vtype, widen_type, fmt, vlbl, vvl
    string rowvector num_types, num_fmts, num_out
    real scalar j, k, nv, nout, vidx_src, vidx_out, nnum, all_valid
    real scalar type_rank, widen_rank, type_width, widen_width
    real scalar c0, c1, chunk_cols, havedef
    real rowvector num_src_idx, num_out_idx, src_chunk, out_chunk
    real colvector idx, valid_idx, vlvals
    real matrix nummat
    string colvector strcol, vltxt

    oldframe = st_framecurrent()
    nv = cols(src_vars)

    st_framecurrent(out_frame)
    nout = st_nobs()
    idx = (nout > 0 ? st_data(., index_var) : J(0, 1, .))
    all_valid = (nout == 0 ? 1 : !hasmissing(idx))
    if (!all_valid) valid_idx = selectindex(idx :< .)

    num_types = J(1, 0, "")
    num_fmts = J(1, 0, "")
    num_out = J(1, 0, "")
    num_src_idx = J(1, 0, .)
    num_out_idx = J(1, 0, .)

    for (j = 1; j <= nv; j++) {
        st_framecurrent(src_frame)
        vtype = st_vartype(src_vars[j])

        // Equality keys in a full-outer join are first materialized from the
        // master side and then filled from using-only rows. Choose the wider
        // storage type before creating the output variable. Doing this here is
        // deliberately stronger than Stata's recast command: recast allocates
        // global __000000-style work variables and can silently delete a legal
        // same-named variable from another frame.
        if (widen_frame != "" & any(widen_vars :== src_vars[j])) {
            st_framecurrent(widen_frame)
            widen_type = st_vartype(src_vars[j])
            if (substr(vtype, 1, 3) == "str" &
                    substr(widen_type, 1, 3) == "str") {
                type_width = strtoreal(substr(vtype, 4, .))
                widen_width = strtoreal(substr(widen_type, 4, .))
                if (widen_width > type_width) vtype = widen_type
            }
            else if (substr(vtype, 1, 3) != "str" &
                    substr(widen_type, 1, 3) != "str") {
                type_rank = (vtype == "byte" ? 1 :
                    (vtype == "int" ? 2 :
                    (vtype == "long" ? 3 :
                    (vtype == "float" ? 4 : 5))))
                widen_rank = (widen_type == "byte" ? 1 :
                    (widen_type == "int" ? 2 :
                    (widen_type == "long" ? 3 :
                    (widen_type == "float" ? 4 : 5))))
                if (widen_rank > type_rank) vtype = widen_type
            }
            st_framecurrent(src_frame)
        }
        fmt = st_varformat(src_vars[j])
        vlbl = st_varlabel(src_vars[j])
        vvl = st_varvaluelabel(src_vars[j])
        havedef = 0
        if (vvl != "") {
            havedef = st_vlexists(vvl)
            if (havedef) st_vlload(vvl, vlvals, vltxt)
        }
        vidx_src = st_varindex(src_vars[j])

        st_framecurrent(out_frame)
        (void) st_addvar(vtype, out_vars[j])
        vidx_out = st_varindex(out_vars[j])
        st_varformat(out_vars[j], fmt)
        if (vlbl != "") st_varlabel(out_vars[j], vlbl)
        if (vvl != "") {
            // Value-label definitions are frame-scoped; recreate the source
            // definition in the output frame, renaming it if the name is
            // already taken by a different map or by a dangling attachment. A
            // name attached in the source but never defined there
            // (havedef == 0) stays dangling here too, under a free name when
            // the output frame already defines the source name.
            if (havedef) vvl = _rm_vl_resolve(vvl, vlvals, vltxt)
            else vvl = _rm_vl_resolve_dangling(vvl)
            st_varvaluelabel(out_vars[j], vvl)
        }

        if (substr(vtype, 1, 3) == "str") {
            if (nout > 0) {
                st_framecurrent(src_frame)
                if (all_valid) {
                    strcol = st_sdata(idx, vidx_src)
                }
                else {
                    strcol = J(nout, 1, "")
                    if (length(valid_idx) > 0) {
                        strcol[valid_idx] = st_sdata(idx[valid_idx], vidx_src)
                    }
                }
                st_framecurrent(out_frame)
                st_sstore(., vidx_out, strcol)
            }
            else {
                st_framecurrent(src_frame)
                st_framecurrent(out_frame)
            }
        }
        else {
            num_types = num_types, vtype
            num_fmts = num_fmts, fmt
            num_out = num_out, out_vars[j]
            num_src_idx = num_src_idx, vidx_src
            num_out_idx = num_out_idx, vidx_out
        }
    }

    nnum = cols(num_out)
    if (nnum > 0) {
        st_framecurrent(out_frame)
        if (nout > 0) {
            chunk_cols = 32
            for (c0 = 1; c0 <= nnum; c0 = c0 + chunk_cols) {
                c1 = min((nnum, c0 + chunk_cols - 1))
                src_chunk = num_src_idx[|1, c0 \ 1, c1|]
                out_chunk = num_out_idx[|1, c0 \ 1, c1|]

                st_framecurrent(src_frame)
                if (all_valid) {
                    nummat = st_data(idx, src_chunk)
                }
                else {
                    nummat = J(nout, cols(src_chunk), .)
                    if (length(valid_idx) > 0) {
                        nummat[valid_idx, .] = st_data(idx[valid_idx], src_chunk)
                    }
                }
                st_framecurrent(out_frame)
                st_store(., out_chunk, nummat)
            }
        }
    }

    st_framecurrent(oldframe)
}


void _rm_fill_using_only(
    string scalar out_frame,
    string scalar src_frame,
    string scalar master_index_var,
    string scalar using_index_var,
    string rowvector src_vars,
    string rowvector out_vars
)
{
    string scalar oldframe, vtype
    real scalar j, nv, nout, vidx_src, vidx_out
    real colvector mi, ui, using_only, numcol
    string colvector strcol

    oldframe = st_framecurrent()
    nv = cols(src_vars)

    st_framecurrent(out_frame)
    nout = st_nobs()
    if (nout == 0) {
        st_framecurrent(oldframe)
        return
    }

    mi = st_data(., master_index_var)
    ui = st_data(., using_index_var)
    using_only = selectindex(mi :>= . :& ui :< .)
    if (length(using_only) == 0) {
        st_framecurrent(oldframe)
        return
    }

    for (j = 1; j <= nv; j++) {
        st_framecurrent(src_frame)
        vtype = st_vartype(src_vars[j])
        vidx_src = st_varindex(src_vars[j])

        st_framecurrent(out_frame)
        vidx_out = st_varindex(out_vars[j])

        if (substr(vtype, 1, 3) == "str") {
            st_framecurrent(src_frame)
            strcol = st_sdata(ui[using_only], vidx_src)
            st_framecurrent(out_frame)
            st_sstore(using_only, vidx_out, strcol)
        }
        else {
            st_framecurrent(src_frame)
            numcol = st_data(ui[using_only], vidx_src)
            st_framecurrent(out_frame)
            st_store(using_only, vidx_out, numcol)
        }
    }

    st_framecurrent(oldframe)
}


void _rm_generate_distance(
    string scalar out_frame,
    string scalar master_frame,
    string scalar using_frame,
    string scalar master_index_var,
    string scalar using_index_var,
    string scalar master_key,
    string scalar using_key,
    string scalar out_var
)
{
    string scalar oldframe
    real scalar nout
    real colvector mi, ui, matched, master_key_vals, using_key_vals
    real colvector mk, uk, d

    // Rows whose signed distance is unrepresentable. The caller aborts on a
    // nonzero count; see the comment at the store below.
    st_local("_rm_dist_overflow", "0")

    oldframe = st_framecurrent()

    st_framecurrent(out_frame)
    nout = st_nobs()
    (void) st_addvar("double", out_var)
    if (nout == 0) {
        st_framecurrent(oldframe)
        return
    }

    mi = st_data(., master_index_var)
    ui = st_data(., using_index_var)
    matched = selectindex(mi :< . :& ui :< .)

    if (length(matched) > 0) {
        // Read the full key columns and subscript in Mata. The explicit
        // (idx, 1) row-subscript forces colvector semantics even when
        // master_key_vals or using_key_vals has only one element, where
        // v[idx] would otherwise resolve to row/col matrix subscripting
        // (a scalar v with a vector idx errors). Duplicate indices in idx
        // correctly yield one value per duplicate, so a using observation
        // matched to multiple master rows is handled.
        st_framecurrent(master_frame)
        master_key_vals = st_data(., master_key)
        st_framecurrent(using_frame)
        using_key_vals = st_data(., using_key)
        st_framecurrent(out_frame)
        mk = master_key_vals[mi[matched], 1]
        uk = using_key_vals[ui[matched], 1]
        d = uk :- mk
        // A finite subtraction can overflow, and a carried key can itself be
        // missing when variable bounds selected the pair. The help defines a
        // missing distance() as the unmatched-row sentinel, so either case is
        // indistinguishable from "this row matched nothing" on a row that did
        // match. Count every missing matched distance; the caller aborts rather
        // than ship an ambiguous column.
        st_local("_rm_dist_overflow", strofreal(sum(d :>= .)))
        st_store(matched, out_var, d)
    }
    st_framecurrent(oldframe)
}

// The loaded-version sentinel is defined LAST. A compile error aborts the
// block, so the sentinel exists only when every function above compiled;
// rangematch.ado reloads whenever it is absent. Defined first, it survived a
// later failure and the next call skipped the reload and died with r(3499).
string scalar _rm_mata_version()
{
    return("1.0.1")
}

end
local _rm_compile_rc = _rc
mata: mata set matastrict `_rm_compile_strict'
if `_rm_compile_rc' {
    * Belt and braces: never leave a sentinel that vouches for a partial load.
    capture mata: mata drop _rm_mata_version()
    local _rm_compile_file "_rangematch_mata.ado"
    capture findfile _rangematch_mata.ado
    if _rc == 0 local _rm_compile_file `"`r(fn)'"'
    display as error "rangematch Mata backend failed to compile (r(`_rm_compile_rc')) under Stata `c(stata_version)'"
    display as error "rangematch requires Stata 16.1 or newer; on a supported Stata the installed files may be damaged, so reinstall rangematch"
    if `"`_rm_compile_mode'"' != "verbose" {
        display as error `"to see the Mata diagnostic, type: run "`_rm_compile_file'" verbose"'
    }
    exit `_rm_compile_rc'
}
