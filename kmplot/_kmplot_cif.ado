*! _kmplot_cif Version 1.0.5  2026/12/16
*! Aalen-Johansen cumulative incidence with a competing event, for kmplot
*! Author: Timothy P Copeland, Karolinska Institutet
*! Program class: nclass

/*
Internal helper for kmplot, compete().  Not intended for direct use.

  _kmplot_cif , grpvar(varname) compvar(varname) generate(newvar)
      sall(newvar) [se(newvar) wvar(varname) km]

Works on the st data in memory (one row per record, already restricted to
the analysis sample).  For each group, at every distinct exit time t_j:

  n_j  = weighted number at risk, sum of w over records with _t0 < t_j <= _t
         (the weight at later exits from _kmplot_cif_atrisk(), below,
         plus all exits at t_j)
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

The first term is dropped where n_a = d_a, as in stcompet.  The equivalent
sum of squares in _kmplot_cif_se() avoids cancellation near F = 1.

Fills generate() with F, se() with its standard error and sall() with the
all-cause survivor function, each evaluated at the record's own _t.

With km, compvar is zero and se() uses Greenwood's formula. On either
route, negative cause-specific event totals, nonfinite sums, or a zero,
negative or too-small risk set at an event time are errors (459).

The standard error is missing where F = 0 (before the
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
        syntax , GRPvar(varname) COMPvar(varname) ///
            [GENerate(name) SALL(name) SE(name) WVar(varname) KM]
        local context = cond("`km'" == "", "compete()", "kmplot")

        tempvar w lnk
        quietly gen double `w' = 1
        if "`wvar'" != "" quietly replace `w' = `wvar'

        frame put `grpvar' _t _t0 _d `compvar' `w', into(`cfr')
        local _cif_frame_made = 1
        frame `cfr' {
            quietly {
                rename `grpvar' __g
                rename `w' __w
                * A common weight cancels out of all the survival factors.
                * Accumulate integer counts, then restore the Greenwood scale.
                gen double __scale = 1
                if "`km'" != "" & "`wvar'" != "" {
                    bysort __g (__w): replace __scale = __w if __w[1] > 0 & __w[1] == __w[_N]
                    replace __w = 1 if __scale != 1
                }
                gen double __d1 = __w * (_d == 1)
                gen double __d2 = __w * (`compvar' == 1)
                gen byte __event = (_d == 1 | `compvar' == 1)
                gen double __cens = __w * !__event
                * Sum later exits directly. Add tied censors to obtain the
                * weight surviving this time, exactly zero if all fail.
                gen double __later = .
                sort __g
                mata: _kmplot_cif_atrisk()
                collapse (sum) __d1 __d2 __cens (min) __later __scale (max) __event, by(__g _t)
                rename _t __time
                sort __g __time
                gen double __dd = __d1 + __d2
                gen double __left = __later + __cens
                gen double __n = __left + __dd
                count if missing(__n * __scale)
                if r(N) > 0 {
                    noisily display as error "`context': weighted totals exceed numeric limits; check the stset weights"
                    exit 459
                }
                * Signed event weights can sum to zero at an event time.
                count if __event & (__n <= 0 | __left < 0)
                if r(N) > 0 {
                    noisily display as error "`context': the weighted number at risk is zero or negative, or smaller than the weighted number of events, at `r(N)' event times; check the stset weights"
                    exit 459
                }
                count if __d1 < 0 | __d2 < 0
                if r(N) > 0 {
                    noisily display as error "`context': negative event weight at `r(N)' event times; check the stset weights"
                    exit 459
                }
                * For very large frequency counts the variance can underflow
                * even though its square root is representable. Work in units
                * of the largest risk set, then rescale the standard error.
                if "`se'" != "" {
                    by __g: egen double __unit = max(__n)
                    replace __unit = cond(__unit < 1e140, 1, 2^min(1022, floor(log(__unit) / log(2))))
                    foreach x in __n __left __dd __d1 __d2 {
                        replace `x' = `x' / __unit if __unit != 1
                    }
                    replace __scale = __scale * __unit
                }
                gen double __s = cond(__dd == 0, 1, __left / __n)
                if "`km'" != "" {
                    mata: _kmplot_km_product()
                }
                else {
                    by __g: replace __s = __s * __s[_n - 1] if _n > 1
                }
                by __g: gen double __sp = cond(_n == 1, 1, __s[_n - 1])
                by __g: gen double __F = sum(cond(__d1 == 0, 0, __sp * (__d1 / __n)))
                if "`km'" != "" {
                    if "`se'" != "" {
                        by __g: gen double __se = sum(cond(__dd > 0 & __left > 0, ///
                            (__dd / __n) / __left, 0))
                        replace __se = cond(__se > 0 & __s > 0, __s * sqrt(__se) / sqrt(__scale), .)
                    }
                }
                else {
                    by __g: gen double __F2 = sum(cond(__d2 == 0, 0, __sp * (__d2 / __n)))
                    replace __F = 1 if (__s == 0 & __F2 == 0) | __F > 1
                    if "`se'" != "" {
                        gen double __se = .
                        mata: _kmplot_cif_se()
                        replace __se = __se / sqrt(__scale) if __scale != 1
                    }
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

* _kmplot_cif_atrisk(): in the current frame, sorted by __g, fill __later with
* sum of __w over the records of the same __g with _t0 < t < _t, at t = the
* record's own _t.  Records are inserted in _t0 order into a Fenwick (binary
* indexed) tree keyed on the reversed rank of their exit time; at the j-th
* exit time u_j every record with _t0 < u_j has been inserted, and the prefix
* sum over exit times > u_j adds only the weights still at risk after u_j,
* so nothing is subtracted.  O(N log J) per group.  The function is compiled
* with this file and is private to it ([M-1] ado).
version 16.0
mata:
void _kmplot_cif_atrisk()
{
    real colvector g, t0, t, w, n, tg, t0g, wg, ot, o0, rk, u, lowbit, fen, nu, low
    real matrix info
    real scalar p, a, b, m, nt, i, j, k, ptr, s, add, tmp, residual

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
        fen = low = J(nt, 1, 0)
        nu = J(nt, 1, .)
        o0 = order(t0g, 1)
        ptr = 1
        for (j = 1; j <= nt; j++) {
            while (ptr <= m) {
                i = o0[ptr]
                if (t0g[i] >= u[j]) break
                for (k = nt - rk[i] + 1; k <= nt; k = k + lowbit[k]) {
                    // Keep the low part of each partial sum for fractional weights.
                    tmp = fen[k] + wg[i]
                    add = tmp - fen[k]
                    low[k] = low[k] + ((fen[k] - (tmp-add)) + (wg[i]-add))
                    fen[k] = tmp
                }
                ptr++
            }
            s = residual = 0
            for (k = nt - j; k > 0; k = k - lowbit[k]) {
                tmp = s + fen[k]
                add = tmp - s
                residual = residual + low[k] + ((s - (tmp-add)) + (fen[k]-add))
                s = tmp
            }
            nu[j] = s + residual
        }
        n[|a \ b|] = nu[rk, 1]
    }
    st_store(., "__later", n)
}

// Dekker split for the low part of a*b. Neither a nor b exceeds 2^900.
real scalar _kmplot_product_error(real scalar a, real scalar b)
{
    real scalar c, ah, al, bh, bl

    c = 134217729 * a
    ah = c - (c-a)
    al = a - ah
    c = 134217729 * b
    bh = c - (c-b)
    bl = b - bh
    return ((((ah*bh - a*b) + ah*bl) + al*bh) + al*bl)
}

// Carry the residual of S*left / n from one failure time to the next.
// Normalizing both counts by the same power of two protects the split.
void _kmplot_km_product()
{
    real colvector g, n, left, d, surv
    real scalar i, s, e, a, b, p, q, r, scale, add, be

    st_view(g=., ., "__g")
    st_view(n=., ., "__n")
    st_view(left=., ., "__left")
    st_view(d=., ., "__dd")
    st_view(surv=., ., "__s")
    for (i = 1; i <= rows(g); i++) {
        if (i == 1 ? 1 : g[i] != g[i-1]) {
            s = 1
            e = 0
        }
        if (d[i] > 0) {
            scale = (n[i] > 2^900 ? 2^-512 : (n[i] < 2^-900 ? 2^512 : 1))
            a = left[i]*scale
            b = n[i]*scale
            // Recover the low part when the denominator was formed as
            // left + d. Rounding each such sum biases long products.
            add = b-a
            be = (a-(b-add)) + (d[i]*scale-add)
            p = s*a
            q = p/b
            r = ((p-q*b) + (_kmplot_product_error(s,a) -
                _kmplot_product_error(q,b)) + e*a - q*be) / b
            s = q + r
            e = (q-s) + r
        }
        surv[i] = s
    }
}

// Complete the square in the variance above.  For d = d1 + d2 > 0,
// let q = d1/d, a = d/[n(n-d)] (0 if n=d), and x = F + S*q at this exit.
// Its contribution to var F(t) for any later t, including this exit, is
//   a * (F(t) - x)^2  +  Sprev^2 * d1*d2 / (n^2*d).
// Accumulate the weighted mean and centered sum of squares of x online.
// Track 1-x independently as F2 + S*d2/d for precision when F is near 1.
void _kmplot_cif_se()
{
    real colvector g, n, left, d, d1, d2, sp, s, f, f2, se
    real scalar i, a, total, m1, m2, v, x1, x2, delta

    st_view(g=., ., "__g")
    st_view(n=., ., "__n")
    st_view(left=., ., "__left")
    st_view(d=., ., "__dd")
    st_view(d1=., ., "__d1")
    st_view(d2=., ., "__d2")
    st_view(sp=., ., "__sp")
    st_view(s=., ., "__s")
    st_view(f=., ., "__F")
    st_view(f2=., ., "__F2")
    st_view(se=., ., "__se")
    for (i = 1; i <= rows(g); i++) {
        if (i == 1) total = m1 = m2 = v = 0
        else if (g[i] != g[i-1]) total = m1 = m2 = v = 0
        if (d[i] > 0) {
            v = v + (sp[i]*(d1[i]/n[i])) * (sp[i]*(d2[i]/n[i])) / d[i]
            if (left[i] > 0) {
                a = (d[i]/n[i]) / left[i]
                x1 = f[i] + s[i]*d1[i]/d[i]
                x2 = f2[i] + s[i]*d2[i]/d[i]
                delta = (x1 < .5 ? x1-m1 : x2-m2)
                v = v + total*(a/(total+a)) * delta^2
                total = total + a
                m1 = m1 + (a/total)*(x1-m1)
                m2 = m2 + (a/total)*(x2-m2)
            }
        }
        if (f[i] > 0 & f[i] < 1) {
            delta = (f[i] < .5 ? f[i]-m1 : f2[i]+s[i]-m2)
            se[i] = sqrt(v + total*delta^2)
        }
    }
}
end
