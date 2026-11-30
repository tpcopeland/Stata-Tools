*! _kmplot_cif Version 1.0.3  2026/11/30
*! Aalen-Johansen cumulative incidence with a competing event, for kmplot
*! Author: Timothy P Copeland, Karolinska Institutet
*! Program class: nclass

/*
Internal helper for kmplot, compete().  Not intended for direct use.

  _kmplot_cif , grpvar(varname) compvar(varname) generate(newvar)
      sall(newvar) [se(newvar) wvar(varname)]

Works on the st data in memory (one row per record, already restricted to
the analysis sample).  For each group, at every distinct exit time t_j:

  n_j  = weighted number at risk, sum of w over records with _t0 < t_j <= _t
         (summed over the records at risk by _kmplot_cif_atrisk(), below;
         never a difference of running totals)
  d1_j = weighted events of interest (_d == 1) at t_j
  d2_j = weighted competing events (compvar == 1) at t_j
  S(t_j)  = prod_{i <= j} {1 - (d1_i + d2_i) / n_i}   (all-cause KM)
  F(t_j)  = sum_{i <= j} S(t_{i-1}) d1_i / n_i        (Aalen-Johansen CIF)

Variance (se() only; unweighted or frequency-weighted data): Marubini and
Valsecchi (1995, eq. 10.12), as given by Coviello and Boggess (2004, p. 104)
and implemented in stcompet 1.0.7 (secomp):

  var F(t_j) = sum_{a <= j} [ {F(t_j) - F(t_a)}^2 d_a / {n_a (n_a - d_a)}
             + S(t_{a-1})^2 d1_a (n_a - d1_a) / n_a^3
             - 2 {F(t_j) - F(t_a)} S(t_{a-1}) d1_a / n_a^2 ],  d_a = d1_a + d2_a

The first term is dropped where n_a = d_a, as in stcompet.  The sums are
accumulated in one pass through the expansion of the squares.

Fills generate() with F, se() with its standard error and sall() with the
all-cause survivor function, each evaluated at the record's own _t.

It is an error (459) for n_j to be zero or negative, or smaller than
d1_j + d2_j, at a time with events; with nonnegative weights n_j >= d1_j + d2_j
always holds, and a shortfall of rounding size (sums taken in different
orders) is closed.  The standard error is missing where F = 0 (before the
first event of interest) and where F = 1 (all-cause survival 0 with no
competing event), where the variance is degenerate; the bounds are missing
there too.
*/

program define _kmplot_cif, nclass
    version 16.0
    local _orig_varabbrev = c(varabbrev)
    set varabbrev off
    local _cif_frame_made = 0
    tempname cfr
    capture noisily {
        syntax , GRPvar(varname) COMPvar(varname) GENerate(name) SALL(name) ///
            [SE(name) WVar(varname)]

        tempvar w lnk
        quietly gen double `w' = 1
        if "`wvar'" != "" quietly replace `w' = `wvar'

        frame put `grpvar' _t _t0 _d `compvar' `w', into(`cfr')
        local _cif_frame_made = 1
        frame `cfr' {
            quietly {
                rename `grpvar' __g
                rename `w' __w
                gen double __d1 = __w * (_d == 1)
                gen double __d2 = __w * (`compvar' == 1)
                * Number at risk at each record's own exit time, summed over
                * the records with _t0 < t <= _t.  A difference of running
                * totals of exits and entries loses a small risk set beside a
                * large weight that has already left or has yet to enter
                * (catastrophic cancellation), so none is taken.
                gen double __n = .
                sort __g
                mata: _kmplot_cif_atrisk()
                collapse (sum) __d1 __d2 (min) __n, by(__g _t)
                rename _t __time
                sort __g __time
                gen double __dd = __d1 + __d2
                * n_j >= d1_j + d2_j for nonnegative weights; close a shortfall
                * of rounding size, refuse anything else.
                replace __n = __dd if __n < __dd & __dd - __n <= 1e-10 * abs(__dd)
                count if __dd != 0 & (!(__n > 0) | __n < __dd)
                if r(N) > 0 {
                    noisily display as error "compete(): the weighted number at risk is zero or negative, or smaller than the weighted number of events, at `r(N)' event times; check the stset weights"
                    exit 459
                }
                gen double __s = cond(__dd == 0, 1, 1 - __dd / __n)
                by __g: replace __s = __s * __s[_n - 1] if _n > 1
                by __g: gen double __sp = cond(_n == 1, 1, __s[_n - 1])
                by __g: gen double __F = sum(cond(__d1 == 0, 0, __sp * __d1 / __n))
                if "`se'" != "" {
                    gen double __a = cond(__n > __dd, __dd / (__n * (__n - __dd)), 0)
                    gen double __b = __sp^2 * __d1 * (__n - __d1) / __n^3
                    gen double __c = __sp * __d1 / __n^2
                    by __g: gen double __A0 = sum(__a)
                    by __g: gen double __A1 = sum(__a * __F)
                    by __g: gen double __A2 = sum(__a * __F^2)
                    by __g: gen double __B = sum(__b)
                    by __g: gen double __C0 = sum(__c)
                    by __g: gen double __C1 = sum(__c * __F)
                    gen double __v = __F^2 * __A0 - 2 * __F * __A1 + __A2 + ///
                        __B - 2 * __F * __C0 + 2 * __C1
                    replace __v = 0 if __v < 0
                    gen double __se = sqrt(__v)
                    * No standard error where F is 0 (before the first event
                    * of interest) or 1 (all-cause survival 0 with no
                    * competing event: every subject failed from the event of
                    * interest), where the variance is degenerate.
                    by __g: gen double __F2 = sum(cond(__d2 == 0, 0, __sp * __d2 / __n))
                    replace __se = . if __F == 0 | __F >= 1 | (__s == 0 & __F2 == 0)
                }
                rename __g `grpvar'
                rename __time _t
            }
        }
        quietly frlink m:1 `grpvar' _t, frame(`cfr') generate(`lnk')
        quietly count if missing(`lnk')
        if r(N) > 0 {
            noisily display as error "compete(): internal time alignment failed"
            exit 498
        }
        quietly frget `generate' = __F, from(`lnk')
        quietly frget `sall' = __s, from(`lnk')
        if "`se'" != "" quietly frget `se' = __se, from(`lnk')
        drop `lnk'
    }
    local rc = _rc
    if `_cif_frame_made' capture frame drop `cfr'
    set varabbrev `_orig_varabbrev'
    if `rc' exit `rc'
end

* _kmplot_cif_atrisk(): in the current frame, sorted by __g, fill __n with the
* sum of __w over the records of the same __g with _t0 < t <= _t, at t = the
* record's own _t.  Records are inserted in _t0 order into a Fenwick (binary
* indexed) tree keyed on the reversed rank of their exit time; at the j-th
* exit time u_j every record with _t0 < u_j has been inserted, and the prefix
* sum over exit times >= u_j adds only the weights of records at risk at u_j,
* so nothing is subtracted.  O(N log J) per group.  The function is compiled
* with this file and is private to it ([M-1] ado).
version 16.0
mata:
void _kmplot_cif_atrisk()
{
    real colvector g, t0, t, w, n, tg, t0g, wg, ot, o0, rk, u, lowbit, fen, nu
    real matrix info
    real scalar p, a, b, m, nt, i, j, k, ptr, s

    g = st_data(., "__g")
    t0 = st_data(., "_t0")
    t = st_data(., "_t")
    w = st_data(., "__w")
    n = J(rows(g), 1, .)
    info = panelsetup(g, 1)
    for (p = 1; p <= rows(info); p++) {
        a = info[p, 1]
        b = info[p, 2]
        m = b - a + 1
        tg = t[|a \ b|]
        t0g = t0[|a \ b|]
        wg = w[|a \ b|]
        // u: the distinct exit times, ascending; rk: each record's rank in u
        ot = order(tg, 1)
        rk = J(m, 1, .)
        u = J(m, 1, .)
        nt = 0
        for (i = 1; i <= m; i++) {
            if (nt == 0) {
                nt = 1
                u[1] = tg[ot[1]]
            }
            else if (tg[ot[i]] > u[nt]) {
                nt++
                u[nt] = tg[ot[i]]
            }
            rk[ot[i]] = nt
        }
        // lowbit[k]: the largest power of 2 dividing k
        lowbit = J(nt, 1, 1)
        for (k = 2; k <= nt; k++) {
            if (mod(k, 2) == 0) lowbit[k] = 2 * lowbit[k / 2]
        }
        fen = J(nt, 1, 0)
        nu = J(nt, 1, .)
        o0 = order(t0g, 1)
        ptr = 1
        for (j = 1; j <= nt; j++) {
            while (ptr <= m) {
                i = o0[ptr]
                if (t0g[i] >= u[j]) break
                for (k = nt - rk[i] + 1; k <= nt; k = k + lowbit[k]) {
                    fen[k] = fen[k] + wg[i]
                }
                ptr++
            }
            s = 0
            for (k = nt - j + 1; k > 0; k = k - lowbit[k]) {
                s = s + fen[k]
            }
            nu[j] = s
        }
        n[|a \ b|] = nu[rk]
    }
    st_store(., "__n", n)
}
end
