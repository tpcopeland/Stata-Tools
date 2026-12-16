*! _psdash_crump_alpha Version 1.9.6  2026/12/16
*! Empirical Crump first-crossing trimming search; Corollary 1 (2009), p. 193
*! Author: Timothy P Copeland, Karolinska Institutet
*! Program class: rclass
*! Internal helper

program define _psdash_crump_alpha, rclass
    version 16.0
    local _vao = c(varabbrev)
    set varabbrev off
    capture noisily {
        syntax varname(numeric) [if] [in]
        marksample touse

        quietly count if `touse' & `varlist' > 0 & `varlist' < 1
        if r(N) == 0 {
            return scalar alpha = .
            return scalar objective = .
        }
        else {
            tempname alpha objective
            mata: _psdash_crump_search( ///
                "`varlist'", "`touse'", "`alpha'", "`objective'")
            return scalar alpha = scalar(`alpha')
            return scalar objective = scalar(`objective')
        }
    }
    local rc = _rc
    set varabbrev `_vao'
    if `rc' exit `rc'
end

mata:
real scalar _psdash_crump_lower(real colvector x, real scalar value)
{
    real scalar lo, hi, mid
    lo = 1
    hi = rows(x) + 1
    while (lo < hi) {
        mid = floor((lo + hi) / 2)
        if (mid <= rows(x) && x[mid] < value) lo = mid + 1
        else hi = mid
    }
    return(lo)
}

real scalar _psdash_crump_upper(real colvector x, real scalar value)
{
    real scalar lo, hi, mid
    lo = 1
    hi = rows(x) + 1
    while (lo < hi) {
        mid = floor((lo + hi) / 2)
        if (mid <= rows(x) && x[mid] <= value) lo = mid + 1
        else hi = mid
    }
    return(lo - 1)
}

void _psdash_crump_consider(
    real colvector p,
    real colvector cumulative,
    real scalar alpha,
    real scalar best_alpha,
    real scalar best_diff)
{
    real scalar first, last, total, rhs, lhs, diff
    first = _psdash_crump_lower(p, alpha)
    last = _psdash_crump_upper(p, 1 - alpha)
    if (first > last || first > rows(p) || last < 1) return

    total = cumulative[first] + cumulative[last + 1]
    rhs = 2 * total / (last - first + 1)
    lhs = 1 / (alpha * (1 - alpha))
    diff = lhs - rhs
    if (diff <= 0) {
        best_diff = diff
        best_alpha = alpha
    }
}

void _psdash_crump_search(
    string scalar psvar,
    string scalar touse,
    string scalar alpha_name,
    string scalar objective_name)
{
    real colvector p, variance, cumulative
    real scalar i, split, alpha, best_alpha, best_diff, has_boundary

    p = st_data(., psvar, touse)
    has_boundary = any((p :== 0) :| (p :== 1))
    p = select(p, p :> 0 :& p :< 1)
    p = sort(p, 1)
    variance = p :* (1 :- p)

    /* Crump et al. (2009), Corollary 1: when the full-sample bound
       already satisfies the optimality inequality, A* is the full
       covariate space and the corresponding trimming threshold is zero.
       Exact boundary scores make that inverse-variance bound undefined,
       so they can only be assessed by a positive trimming threshold.
       Scale by min(variance) to avoid overflow for tiny positive scores. */
    if (!has_boundary & 1 <= 2 * mean(min(variance) :/ variance)) {
        st_numscalar(alpha_name, 0)
        st_numscalar(objective_name, 0)
        return
    }

    /* Every candidate interval straddles .5. Sum outward from that
       split so an excluded tail with a huge reciprocal cannot erase the
       entire retained sum in a subtraction of nearly equal prefixes.
       Element split+1 is the empty sum for either half of the interval. */
    split = _psdash_crump_upper(p, .5)
    cumulative = J(rows(p) + 1, 1, 0)
    for (i = split; i >= 1; i--) {
        cumulative[i] = cumulative[i + 1] + 1 / variance[i]
    }
    for (i = split + 1; i <= rows(p); i++) {
        cumulative[i + 1] = cumulative[i] + 1 / variance[i]
    }

    /* Ascending 0.001 grid on [0.001, 0.5]. Select the first empirical
       inequality crossing, not the smallest absolute equation residual. */
    best_alpha = .
    best_diff = .
    for (i = 1; i <= 500; i++) {
        alpha = i / 1000
        _psdash_crump_consider(
            p, cumulative, alpha, best_alpha, best_diff)
        if (!missing(best_alpha)) break
    }
    if (missing(best_alpha)) {
        errprintf("Crump search found no retained-sample inequality crossing on the 0.001 grid\n")
        _error(498)
    }

    st_numscalar(alpha_name, best_alpha)
    st_numscalar(objective_name, best_diff)
}
end
