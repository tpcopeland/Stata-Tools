{smcl}
{* *! version 1.9.8  28dec2026}{...}
{vieweralsosee "[TE] teffects" "help teffects"}{...}
{vieweralsosee "[R] logit" "help logit"}{...}
{vieweralsosee "[TE] tebalance" "help tebalance"}{...}
{viewerjumpto "Syntax" "psdash##syntax"}{...}
{viewerjumpto "Description" "psdash##description"}{...}
{viewerjumpto "Subcommands" "psdash##subcommands"}{...}
{viewerjumpto "Options" "psdash##options"}{...}
{viewerjumpto "Remarks" "psdash##remarks"}{...}
{viewerjumpto "Examples" "psdash##examples"}{...}
{viewerjumpto "Stored results" "psdash##results"}{...}
{viewerjumpto "Author" "psdash##author"}{...}
{title:Title}

{phang}
{bf:psdash} {hline 2} Propensity score diagnostics dashboard


{marker syntax}{...}
{title:Syntax}

{phang}
{cmd:psdash}

{pstd}
With no subcommand, {cmd:psdash} displays the package overview and available
subcommands.

{phang}
{cmd:psdash} {it:subcommand} [{it:treatment}] [{it:psvar}] [{it:{help if}}] [{it:{help in}}] [{cmd:,} {it:options}]

{pstd}
For multi-group treatments (K > 2, or K = 2 with non-0/1 treatment levels),
treatment levels must be nonnegative integers, and there may be at most 100
of them. Supply one PS variable per level via {opt psv:ars()}:

{phang}
{cmd:psdash} {it:subcommand} {it:treatment} [{it:{help if}}] [{it:{help in}}]
[{cmd:,} {opt psv:ars(varlist)} {opt ref:erence(#)} {it:options}]

{pstd}
where {it:subcommand} is one of:

{p2colset 5 20 22 2}{...}
{p2col:{cmd:overlap}}PS density/histogram by treatment group{p_end}
{p2col:{cmd:balance}}SMD and variance-ratio table with Love plot{p_end}
{p2col:{cmd:weights}}Weight distribution, ESS, and extremes{p_end}
{p2col:{cmd:support}}Common-support assessment and trimming{p_end}
{p2col:{cmd:combined}}Combined diagnostic dashboard{p_end}
{p2col:{cmd:detect}}Auto-detection report without diagnostics{p_end}
{p2colreset}{...}

{pstd}
After {cmd:teffects}, both {it:treatment} and {it:psvar} can be omitted and are auto-detected
from {cmd:e()}. The inverse-probability estimators {cmd:teffects ipw}, {cmd:ipwra}, and {cmd:aipw} are
supported; {cmd:teffects psmatch} is a matching estimator that exposes no
propensity-score prediction, so it is rejected with an explicit error rather
than diagnosed as if it were IPW. An {cmd:if}/{cmd:in} restriction that removes
whole treatment arms from a {cmd:teffects} fit is an error ({cmd:r(198)}): the
predicted scores belong to the full-arm model. A single positional variable after
{cmd:teffects}, {cmd:tmle}, or {cmd:ltmle} must name the fitted treatment; any other
variable is an error rather than silently ignored. For {cmd:teffects}, {cmd:logit}, {cmd:probit}, and
{cmd:mlogit}, diagnostics are computed on the estimation
sample {cmd:e(sample)}: observations the fitted estimator excluded (by {cmd:if}/{cmd:in} or
missing covariates) are dropped from every panel, and
{cmd:r(n_estimation)}/{cmd:r(n_excluded)} report the counts. After cross-sectional {cmd:tmle},
{it:treatment}, {cmd:_tmle_ps}, covariates, and the estimand are read from the tmle
contract state. After {cmd:ltmle}, use {cmd:psdash combined} for longitudinal
period-by-period diagnostics; pooled subcommands require explicit
variables. After {cmd:msm_weight}, {cmd:psdash combined} reads the treatment propensity
{cmd:_msm_ps}, the analysis weight {cmd:_msm_weight}, the risk-set indicator,
and the id/period structure from the msm contract for the same longitudinal
diagnostic. After {cmd:tte_weight} with {cmd:save_ps},
{cmd:psdash combined} reads the saved switch/treatment propensity, IP weight, and
id/period structure from the tte contract. After {cmd:iivw_weight} with {cmd:treat()}
and {cmd:treat_cov()}, treatment, propensity-score, treatment-covariate, and
treatment-weight variables are read from the iivw dataset contract. After
{cmd:logit}/{cmd:probit}, {it:treatment} is auto-detected but {it:psvar} must be supplied
explicitly. In that setting, {cmd:psdash overlap ps} and {cmd:psdash overlap treatment ps}
are both valid; the one-argument form treats the argument as the propensity
score variable and uses the treatment from {cmd:e(depvar)}, which must be coded 0/1 in
the diagnostic sample (other codings are an error, {cmd:r(198)}). After {cmd:mlogit} with a
multi-valued treatment, supply {opt psv:ars()} with K predicted probabilities (one
per treatment level, ordered by level value). An {cmd:mlogit} treatment coded 0/1 is
reported as the binary design, exactly as the manual route reports it
({cmd:r(multigroup)}=0). A positional {it:psvar} that is not one of the
{opt psv:ars()} variables is an error.

{pstd}
For {cmd:balance} and {cmd:weights}, after {cmd:logit} or {cmd:probit} a lone
positional variable that is not the fitted treatment ({cmd:e(depvar)}) and
holds non-integer values is read as the propensity score even with
{opt wvar()}, {opt nowvar}/{opt noweights}, or {opt matched}. Otherwise, one
positional argument together with {opt wvar()}, {opt nowvar}/{opt noweights},
or {opt matched} is treated as an explicit treatment-only call. To use both a
treatment and propensity score in these forms, supply both positional
variables.

{pstd}
{bf:Producer-contract verification.} Before trusting a detected
iivw/msm/tte/tmle/ltmle contract, {cmd:psdash} calls the producing package's own
validity guard, which re-derives the producer's fingerprint and rejects stale,
edited, or unsigned state. If the guard rejects, {cmd:psdash} fails closed with the
producer's diagnostic rather than diagnosing weights that no longer describe
the data. It then enforces the accepted contract-version range recorded in
{cmd:_psdash_contract_info}; a missing, malformed, or unsupported version also fails
closed. A detected integration is therefore available only when the producing
package is installed so its guard can run: {cmd:iivw} and {cmd:msm} are released alongside
{cmd:psdash}, while {cmd:tmle}, {cmd:ltmle}, and {cmd:tte} are development-only producers -- when one
is not installed, {cmd:psdash} refuses its contract with an explicit error rather
than presenting diagnostics for an unverifiable analysis. Supplying {it:treatment}
and {it:psvar} explicitly (manual mode) always works and involves no producer
guard.


{marker subcommands}{...}
{title:Subcommand syntax}

{pstd}
Detailed topics: {helpb psdash_overlap:overlap},
{helpb psdash_balance:balance}, {helpb psdash_weights:weights},
{helpb psdash_support:support}, {helpb psdash_combined:combined}, and
{helpb psdash_detect:detect}.

{dlgtab:overlap}

{phang}
{cmd:psdash overlap} [{it:treatment}] [{it:psvar}] [{it:{help if}}] [{it:{help in}}]
[{cmd:,} {opt cov:ariates(varlist)} {opt hist:ogram} {opt bins(#)}
{opt bwid:th(#)} {opt nog:raph} {opt sav:ing(filename)} {opt sch:eme(schemename)}
{opt graphopt:ions(string)} {opt ti:tle(string)} {opt name(string)}
{opt xlsx(filename)} {opt sheet(string)} {opt gpsfloor(#)}
{opt esti:mand(string)} {opt psv:ars(varlist)} {opt ref:erence(#)} {opt compact}]

{dlgtab:balance}

{phang}
{cmd:psdash balance} [{it:treatment}] [{it:psvar}] [{it:{help if}}] [{it:{help in}}]
[{cmd:,} {opt cov:ariates(varlist)} {opt w:var(varname)} {opt match:ed}
{opt thr:eshold(#)} {opt now:var} {opt now:eights} {opt xlsx(filename)} {opt sheet(string)}
{opt love:plot} {opt nogr:aph} {opt varn:ames} {opt strat:egies(strategylist)} {opt dist:ribution(varlist)}
{opt smdm:atrix(name)} {opt sav:ing(filename)} {opt sch:eme(schemename)}
{opt graphopt:ions(string)} {opt f:ormat(string)} {opt ti:tle(string)}
{opt name(string)} {opt ks} {opt esti:mand(string)} {opt vrb:ounds(# #)}
{opt psv:ars(varlist)} {opt ref:erence(#)}]

{dlgtab:weights}

{phang}
{cmd:psdash weights} [{it:treatment}] [{it:psvar}] [{it:{help if}}] [{it:{help in}}]
[{cmd:,} {opt w:var(varname)} {opt trim(#)} {opt trunc:ate(#)} {opt stab:ilize}
{opt gen:erate(name)} {opt replace} {opt det:ail} {opt gr:aph}
{opt compact} {opt sav:ing(filename)} {opt xlabel(numlist)} {opt sch:eme(schemename)}
{opt graphopt:ions(string)} {opt name(string)} {opt xlsx(filename)} {opt sheet(string)}
{opt esti:mand(string)} {opt ext:reme(# #)}
{opt psv:ars(varlist)} {opt ref:erence(#)} {opt iivwc:omponent(string)}]

{dlgtab:support}

{phang}
{cmd:psdash support} [{it:treatment}] [{it:psvar}] [{it:{help if}}] [{it:{help in}}]
[{cmd:,} {opt cov:ariates(varlist)} {opt crump} {opt thr:eshold(#)} {opt qtrim(#)}
{opt gpsfloor(#)}
{opt gen:erate(name)} {opt replace} {opt comp:are} {opt compact} {opt nog:raph} {opt sav:ing(filename)}
{opt sch:eme(schemename)} {opt graphopt:ions(string)} {opt ti:tle(string)}
{opt name(string)} {opt xlsx(filename)} {opt sheet(string)} {opt esti:mand(string)}
{opt psv:ars(varlist)} {opt ref:erence(#)}]

{dlgtab:combined}

{phang}
{cmd:psdash combined} [{it:treatment}] [{it:psvar}] [{it:{help if}}] [{it:{help in}}]
[{cmd:,} {opt cov:ariates(varlist)} {opt w:var(varname)} {opt thr:eshold(#)}
{opt overlap:max(#)} {opt ess:min(#)} {opt imbal:max(#)}
{opt noo:verlap} {opt nob:alance} {opt now:eights} {opt nos:upport} {opt supportg:raph} {opt dry:run}
{opt rep:ort(filename)} {opt sav:ing(filename)} {opt sch:eme(schemename)} {opt ti:tle(string)}
{opt esti:mand(string)} {opt psv:ars(varlist)} {opt ref:erence(#)} {opt gpsfloor(#)}]

{dlgtab:detect}

{phang}
{cmd:psdash detect} [{it:treatment}] [{it:psvar}] [{it:{help if}}] [{it:{help in}}]
[{cmd:,} {opt cov:ariates(varlist)} {opt w:var(varname)} {opt esti:mand(string)}
{opt psv:ars(varlist)} {opt ref:erence(#)}]


{marker description}{...}
{title:Description}

{pstd}
{cmd:psdash} provides a unified interface for propensity score diagnostics. After
estimating propensity scores (via {cmd:teffects}, {cmd:logit} + {cmd:predict}, cross-sectional
{cmd:tmle}, or manually), users need to assess overlap, balance, common support, and
weight distribution. {cmd:psdash} consolidates these diagnostics under a single
command with consistent syntax.

{pstd}
{cmd:psdash} auto-detects the treatment variable, propensity score, covariates,
and weights from the most recent estimation context when possible. Users can
always override by providing explicit arguments.

{pstd}
For most analyses, start with {cmd:psdash combined}. It runs overlap, balance,
weight, and support diagnostics together. Then rerun the individual panel
named in any warning message when you need a graph, export, or modified
weights. After {cmd:ltmle}, {cmd:msm_weight}, or {cmd:tte_weight} (with {cmd:save_ps}),
{cmd:psdash combined} switches to longitudinal diagnostics: per-period PS overlap
plus contract-weight summaries.

{pstd}
The four diagnostics answer different practical questions: {cmd:overlap} asks
whether comparable treated and control observations exist; {cmd:balance} asks
whether observed covariates look similar after adjustment; {cmd:weights} asks
whether a small number of observations dominate the analysis; and {cmd:support}
asks which observations should be excluded before outcome estimation.


{marker options}{...}
{title:Options}

{dlgtab:Common options}

{pstd}
To protect caller data, psdash checks for conflicts with Stata's temporary variable names
before creating its own variables. If a column starts with a prefix that Stata
could assign during the call, such as {cmd:__000001}, rename it before retrying
({cmd:r(110)}). Existing columns far above that range, such as {cmd:__MYFLAG1}, are
accepted. {opt generate()} rejects every name of this form and {cmd:_all}
({cmd:r(198)}).

{pstd}
Use a distinct variable for each treatment level in {opt psvars()}. After
{cmd:teffects} or {cmd:mlogit}, the observed treatment codes must agree
with the fitted levels. A score outside [0,1] or a negative supplied
weight is invalid. If an
otherwise defined propensity weight overflows, the command stops with
{cmd:r(459)}. This includes the ESS calculation in {cmd:support, compare}.

{phang}
{opt covariates(varlist)} specifies the covariates to assess. Auto-detected
from the estimation command if omitted. Factor-variable and interaction notation
is supported and expanded into the fitted design: {cmd:i.}{it:var} becomes one
indicator column per non-base level, {cmd:c.}{it:x}{cmd:##c.}{it:z} becomes the
two main effects plus the interaction product, and {cmd:ib}{it:#}{cmd:.}{it:var}
honours the requested base level. Balance is then assessed on those design
columns (labelled {cmd:2.}{it:var}, {cmd:c.}{it:x}{cmd:#c.}{it:z}, ...) rather
than on the underlying integer category codes, so categorical and joint
distribution imbalance is not hidden. The same expansion is applied to terms
auto-detected from a fitted {cmd:logit}/{cmd:probit}/{cmd:mlogit}/{cmd:teffects}/{cmd:tmle}
model. Base levels and terms written as omitted ({cmd:3o.}{it:var}, {cmd:o.}{it:x})
are not assessed. A covariate you named in the model that the fit omitted for
collinearity stays in the automatic list and is assessed. A
specification that cannot be mapped to design columns is rejected with an
explicit error rather than silently reduced.

{phang}
{opt wvar(varname)} specifies a pre-existing weight variable for subcommands
that use weights. If omitted and a propensity score is available, weights are
auto-generated based on the {opt estimand()} option.

{phang}
{opt estimand(string)} specifies the target estimand for auto-generated weights. {cmd:ate}
(default) generates standard IPTW weights: {cmd:1/ps} for treated and {cmd:1/(1-ps)} for
control. {cmd:att} generates ATT weights: {cmd:1} for treated and {cmd:ps/(1-ps)} for
control. {cmd:atc} generates ATC weights: {cmd:(1-ps)/ps} for treated and {cmd:1} for
control. For a binary treatment with two levels not coded 0/1, these formulas
apply with the {opt reference()} arm (default: the smaller level) as the control and
the other arm as the treated, so recoding such levels leaves the weights
unchanged. For a treatment coded 0/1, level 0 is always the
control: {opt reference(0)} is accepted, and {opt reference(1)} is an error ({cmd:r(198)}); to
treat level 1 as the reference, recode (e.g. {cmd:gen byte t = 1 - arm}) and use 1 -
ps. After {cmd:teffects}, the estimand is auto-detected from {cmd:e(stat)} when not
specified by the user; if {opt estimand()} is given explicitly, it is always
respected regardless of {cmd:e(stat)}. psdash's 0/1 formulas treat level 1 as
treated, so after {cmd:teffects ..., control(1) atet} (level 0 treated) the detected
estimand is {cmd:atc}, with a note. After {cmd:iivw_weight}, {cmd:msm_weight}, and
{cmd:tte_weight}, the estimand is the producer's: an explicit {opt estimand()} that
disagrees with it is an error ({cmd:r(198)}) whenever the producer's weight would be
diagnosed (it is honoured with {opt wvar()}, and by the PS-only {cmd:overlap} and
{cmd:support} panels after {cmd:iivw_weight}; after {cmd:msm_weight} every subcommand,
including {cmd:detect} and {cmd:combined}, refuses it unless {opt wvar()} is given). {cmd:r(estimand)} is always returned
in lower case. {cmd:atc} is rejected with an error for a
multi-valued treatment (K>2) — see the {it:Multi-group ATC note} below.

{pstd}
Auto-generated propensity scores and weights are temporary working
variables. They are not left behind in the user's dataset. Stored-result
macros report {cmd:auto-generated} when no persistent user variable exists.

{dlgtab:Multi-group options}

{phang}
{opt psvars(varlist)} specifies the generalized propensity score (GPS) variables for
multi-group treatments (K > 2, or K = 2 with non-0/1 treatment
levels). Provide one variable per treatment level, ordered by level value
(ascending). Each variable should contain P(A=a|X), the predicted probability
of that treatment level. Required for manual multi-group mode except the
special K = 2 non-0/1 case, where a single positional {it:psvar} is also
accepted. Auto-generated after {cmd:teffects} with a multi-valued treatment. For
binary 0/1 treatment, the standard single {it:psvar} positional argument is
sufficient.

{pmore}
For a binary 0/1 treatment {opt psvars()} also accepts one or two variables. Two
variables follow the same ascending-level convention — P(A=0|X) first, then
P(A=1|X) — and are validated for range and sum-to-1 before the second is used as
the propensity score; a single variable is taken as P(A=1|X) directly. More than
two is an error. Passing the two variables in the wrong order is a violation of
the documented convention that no check can detect, because a reversed pair
still lies in [0,1] and still sums to 1.

{pstd}
Multi-group treatment values must be nonnegative integers because per-group
stored results use the observed level values in result names, such as
{cmd:r(N_group_2)}. Recode decimal or negative treatment values before running
multi-group diagnostics. {cmd:psdash} diagnoses at most 100 treatment groups: a
treatment with more distinct values in the analysis sample, such as an
identifier given in its place, is refused with error 134 before its levels are
listed.

{phang}
{opt reference(#)} specifies the reference treatment level for pairwise comparisons
(balance, weights). Default is the smallest treatment level. Must be one of
the observed treatment values. For {cmd:balance}, SMD is computed for each
non-reference group vs the reference. For a treatment coded 0/1 only
{cmd:reference(0)} is allowed.

{dlgtab:Graph options}

{pstd}
Subcommands differ in whether a graph is drawn by default. {cmd:overlap} and {cmd:support}
draw a graph automatically; suppress it with {opt nograph}. {cmd:balance} and {cmd:weights} draw
none by default; request one with {opt loveplot} and {opt graph} respectively, and
{cmd:balance} also accepts {opt nograph}, which overrides its graph options. {cmd:combined}
always assembles the dashboard. The options below apply wherever a graph is
produced.

{phang}
{opt scheme(schemename)} specifies the graph scheme. Series colours (treated,
control, each group, contrast, or strategy) come from the scheme's plot
styles, so {opt scheme()} and {cmd:set scheme} change them. They are taken in the scheme's
own order {cmd:p1}, {cmd:p2}, {cmd:p3}, ... (blue, orange, green in {cmd:white_tableau}) when {cmd:p1} and
{cmd:p2} are clearly different colours (CIE76 colour difference of at least
30). Sequential schemes such as viridis, cividis, or piyg put {cmd:p2} next to {cmd:p1},
so there the order is {cmd:p1}, {cmd:p6}, {cmd:p2}, {cmd:p3}, {cmd:p4}, {cmd:p5}, {cmd:p7}, ... and the second series
(control, adjusted, or the second group) keeps a distinct colour. Monochrome
schemes such as {cmd:s1mono} draw every series in one colour either way. A scheme
can still define both choices alike, and graphs with three or more series
reuse later styles; check the legend, and use symbols and line patterns, which
psdash also varies, when colours are close. Grouped box plots in {opt compact}
multi-group panels use the scheme's own box order. Reference lines keep fixed
colours: grey dashed for common-support or overlap bounds, red for SMD
thresholds, trimming bounds, and the practical-positivity floor.

{phang}
{opt saving(filename)} exports the graph to an image file. The format is determined
by the filename extension ({cmd:.png}, {cmd:.pdf}, {cmd:.eps}, etc.); use Stata's {helpb graph save} for
a {cmd:.gph} file. {cmd:psdash} always overwrites an existing file, so a {cmd:replace} suboption
is unnecessary; if you write {cmd:saving(f.png, replace)} out of {cmd:twoway} habit, the
redundant {cmd:replace} is ignored with a note.

{phang}
{opt title(string)} specifies a custom title for the output header and/or graph.

{phang}
{opt graphoptions(string)} specifies additional {help twoway_options:twoway options}
passed through to the graph command.

{phang}
{opt name(string)} specifies the graph name in memory. {cmd:psdash} always
replaces an existing graph of that name, so a {cmd:replace} suboption is
unnecessary; a redundant {cmd:name(g, replace)} is accepted and the trailing
{cmd:replace} ignored with a note.

{dlgtab:overlap options}

{phang}
{opt histogram} uses overlapping histograms instead of kernel density plots.

{phang}
{opt bins(#)} sets the number of histogram bins and must be positive. Default is 30.

{phang}
{opt bwidth(#)} sets a strictly positive bandwidth for kernel density estimation. If
not specified, Stata's default bandwidth is used.

{phang}
{opt nograph} suppresses the graph and shows only the summary table.

{phang}
{opt compact} replaces the detailed multi-group component density panels with
one grouped box-plot region containing every GPS component. Its treatment-group
legend uses one row, wrapping to two rows when the arm labels are long. It
has no effect for binary treatments.

{pstd}
For a multi-valued treatment, the overlap graph has one panel for each GPS
component {it:e_j(X)}. Within panel {it:j}, that same component is plotted for
every observed treatment group. This is the component-by-assignment diagnostic
recommended by McCaffrey et al. (2013); plotting only each group's own-arm score
would compare different quantities. Each component uses its own observed
probability range because GPS components can occupy different scales. The
practical-positivity floor is drawn only when it lies within that component's
range, and three-component graphs occupy one row rather than a partial 2-by-2
grid. Histograms use aligned bins within each component.

{phang}
{opt xlsx(filename)} exports the overlap summary statistics to an Excel file
(a two-column Metric/Value sheet).

{phang}
{opt sheet(string)} specifies the Excel sheet name. Default is {cmd:"Overlap"}. The name may
have at most 31 bytes (a multibyte character counts each byte), may not
contain {cmd::} {cmd:\} {cmd:/} {cmd:?} {cmd:*} {cmd:[} {cmd:]} or a double quote, backtick or dollar sign,
may not begin or end with an apostrophe, and may not be the reserved name
{cmd:History} (in any case). It is checked before any computation; an invalid
name is an error ({cmd:r(198)}).

{phang}
{opt gpsfloor(#)} sets the practical-positivity floor for the multi-group
generalized-positivity block, exactly as in {cmd:psdash support}. For a
multi-valued treatment, {cmd:psdash overlap} evaluates the full GPS vector of
every unit and flags any unit with {it:min_j e_j(X)} < {it:#}, in addition to
reporting the observed-arm PS overlap range, which is informational only. {it:#}
must be strictly between 0 and 1; default is 0.01. Applies to multi-group
treatments only.

{dlgtab:balance options}

{phang}
{opt matched} indicates the data has been matched rather than weighted. Mutually
exclusive with {opt wvar()}.

{phang}
{opt threshold(#)} sets the SMD threshold for imbalance. Default is 0.1.

{phang}
{opt vrbounds(# #)} sets the lower and upper variance-ratio bounds used to flag
imbalance and reported in the summary line. Defaults are {cmd:0.5 2.0}. Two-level
covariates are excluded from the variance-ratio count and listed in a
footnote. Each arm's variance depends on its own prevalence.

{phang}
{opt nowvar} suppresses automatic weight generation from the propensity
score. {opt noweights} is an alias for {opt nowvar}.

{pstd}
{bf:Covariate missingness:} {cmd:psdash balance} restricts the panel to complete
cases on the treatment, propensity score, and weight variable, but not on the
covariates themselves, so a covariate with missing values is summarized on its
own available cases and rows of one table can rest on different N. Any such
covariate is named in a footnote and counted in {cmd:r(n_cov_incomplete)}, with
the smallest per-covariate N in {cmd:r(n_cov_min)}. Use {cmd:psdash combined},
which enforces one complete-case sample across every panel, or an explicit
{cmd:if} restriction, when every row must share one N.

{phang}
{opt loveplot} generates a Love plot showing SMDs for each covariate: raw and,
when weights are applied, adjusted. For multi-group treatments each contrast
has a hollow raw and a solid adjusted series, named with the treatment's value
labels (numeric codes for unlabelled levels); labels are shown verbatim. Each
row is labelled with the covariate's variable label (a factor level as
{it:variable label}{cmd::} {it:value label}), falling back to the name; the
console table keeps names. Row labels longer than 40 characters are shortened
with {cmd:...}, and when two rows would carry the same label the variable name
is appended in parentheses.

{phang}
{opt varnames} labels Love-plot rows and {opt distribution()} panels with
variable names instead of variable labels.

{phang}
{opt nograph} (balance) suppresses every balance graph. {opt loveplot},
{opt strategies()}, {opt distribution()}, and {opt saving()} are ignored with a
note; tables and stored results are unchanged.

{phang}
{opt strategies(strategylist)} overlays the SMD for several weighting strategies
in one Love plot, replacing the default raw/adjusted plot. {it:strategylist} is a
space-separated subset of {cmd:raw} (unadjusted), {cmd:ate}, {cmd:att}, and
{cmd:atc} (each IPTW-weighted under that estimand). Requires a propensity score
and a treatment coded 0/1; a two-level treatment with other codes is refused
with a recode suggestion. A strategy whose weight is undefined for an exact 0 or
1 propensity score exits with error 459 rather than plotting a smaller sample. A
strategy whose weights are all zero in one arm (every control PS 0 under
{cmd:att}, every treated PS 1 under {cmd:atc}) exits with error 198. Both errors
come after the balance table and its stored results are posted. This mirrors R
{cmd:cobalt}'s multi-strategy {cmd:love.plot}.

{phang}
{opt distribution(varlist)} draws per-covariate distributional balance plots
(kernel densities by treatment group, with weighted overlays when weights are
present), one panel per covariate combined into a single graph. The covariates
must be among those assessed. Available for a treatment coded 0/1 only. The
combined figure is named {it:name}{cmd:_dist} and, with several variables, each
panel {it:name}{cmd:_dist}{it:#}. With one variable the panel is the figure: it
is named {it:name}{cmd:_dist} and takes {opt title()} when given. {opt name()}
must leave room for the graph suffix: at most 27 characters with one variable,
26 with 2-9, and 25 with 10 or more; a longer name is an error ({cmd:r(198)})
before any output. This mirrors R {cmd:cobalt}'s {cmd:bal.plot} and surfaces
distributional differences that SMD alone can miss.

{phang}
{opt smdmatrix(name)} saves a covariate-by-SMD matrix to the named matrix in the
caller, with one column for the unadjusted SMD and (when weighted) one for the
adjusted SMD; for multi-group treatment, one column per contrast. The same
matrix is returned in {cmd:r(smd)}. The matrix is keyed by covariate name so it can
be passed to {helpb puttab} or appended as a balance column in a {help table1_tc} manuscript
table.

{phang}
{opt ks} displays Kolmogorov-Smirnov statistics in the balance table: a raw
column and, when weights are applied, an adjusted (weighted) column. KS
statistics are always computed and stored in the {cmd:r(balance)} matrix
regardless of this option; {opt ks} controls display only. Both the raw KS
({cmd:KS_Raw}) and, when weights are applied, a {it:weighted} KS ({cmd:KS_Adj},
built from the weighted empirical CDF in each group) are stored; their maxima
are returned in {cmd:r(max_ks_raw)} and {cmd:r(max_ks_adj)}.

{phang}
{opt xlsx(filename)} exports the complete balance table to an Excel file. Metric
cells remain numeric; raw and adjusted SMD, variance-ratio, and KS columns are
included when available, with formatted headers and readable column widths.

{phang}
{opt sheet(string)} specifies the Excel sheet name. Default is {cmd:"Balance"}. The name may
have at most 31 bytes (a multibyte character counts each byte), may not
contain {cmd::} {cmd:\} {cmd:/} {cmd:?} {cmd:*} {cmd:[} {cmd:]} or a double quote, backtick or dollar sign,
may not begin or end with an apostrophe, and may not be the reserved name
{cmd:History} (in any case). It is checked before any computation; an invalid
name is an error ({cmd:r(198)}).

{phang}
{opt format(string)} sets the numeric display format for SMD values. Default is {cmd:%6.3f}.

{pstd}
{bf:Interpretation:} An absolute SMD of 0.1 is a conventional, configurable
screening threshold (Austin 2009), not proof of balance, exchangeability, or
an adequate causal design. Interpret it alongside prognostic importance and
the other distribution diagnostics. Variance ratios between 0.5 and 2.0 are
acceptable (adjust with {opt vrbounds()}); values outside this range indicate scale
imbalances that SMD alone can miss. The variance ratio is reported but not
flagged for two-level covariates. KS
statistics are informational: larger values indicate greater distributional
separation, but there is no universal verdict threshold. A zero numerator
variance with positive denominator variance gives VR = 0. A positive numerator
variance with zero denominator variance is infinite, represented by Stata
extended missing {cmd:.a} in the matrix and maximum VR returns; both cases count as
variance imbalance. Variances of zero in both arms remain undefined ({cmd:.}) and
are excluded from the VR verdict. Insufficient covariate observations likewise
leave the ratio undefined, for the adjusted ratio as for the raw one: an arm
with a single weighted observation has no variance to compare. A covariate
constant on the analysis sample reports SMD 0, VR missing and KS 0. When no
covariate has an assessable variance ratio (all two-level or constant),
{cmd:r(max_vr_raw)} and {cmd:r(max_vr_adj)} are missing. A covariate whose verdict-scale
SMD (adjusted when weighted, raw otherwise) is undefined, for example a
two-level covariate constant within each arm, has SMD status {cmd:UNDEFINED}; in a
multi-group table this applies when no contrast exceeds the threshold but one
has an undefined SMD. The table's {bf:SMD status} column judges only SMD; the panel
verdict also uses variance-ratio findings.

{pstd}
{bf:SMD denominator.} {cmd:psdash} standardizes both the raw and the adjusted SMD by the
same {it:unweighted} pooled standard deviation, so the two columns share a scale
and are directly comparable — including across the several weighting schemes
of {opt strategies()}. Computing the denominator once in the unadjusted sample
follows {cmd:cobalt} (R); the pooled denominator is {cmd:cobalt}'s default only for the
ATE. For ATT and ATC, {cmd:cobalt} defaults to the treated-group and control-group
standard deviation, whereas {cmd:psdash} uses the pooled denominator of Austin
(2009) for every estimand, so ATT/ATC SMDs can differ from a default {cmd:cobalt}
table. It is {it:not} the formulation in Austin and Stuart (2015), whose section
4.1.1 replaces {it:each} sample estimate by its weighted equivalent, so that the
weighted SMD's denominator is a weighted variance as well. The two agree when
weights are equal and otherwise differ: under the Austin-Stuart form the
adjusted SMD can move because the weights changed the covariate's {it:spread}
rather than its location, which the common-scale form attributes entirely to
the means. Read {cmd:r(max_smd_adj)} as "mean shift on the raw sample's scale", not
as an Austin-Stuart weighted standardized difference.

{pstd}
{bf:Variance definitions.} For a two-level covariate with values {it:a} and
{it:b}, {cmd:psdash} uses the population variance
{it:(b-a)^2 p(1-p)} in each group, including the weighted proportion {it:p_w}
for adjusted diagnostics. It does not use the finite-sample
{it:n/(n-1)} inflation returned by {cmd:summarize}. For a continuous covariate,
raw variance is the ordinary sample variance and adjusted variance is the
scale-invariant unbiased weighted variance
{it:[sum(w)/(sum(w)^2-sum(w^2))] sum(w(x-xbar_w)^2)}. The latter, rather than
Stata's normalized {cmd:aweight} variance, defines {cmd:VR_Adj}. Rescaling every
weight by a constant therefore leaves every adjusted balance statistic
unchanged.

{dlgtab:weights options}

{phang}
{opt trim(#)} trims weights at the specified percentile. {it:#} must be between
50 and 99.9 inclusive; any other value, including {cmd:trim(0)}, is an error
({cmd:r(198)}).

{phang}
{opt truncate(#)} truncates weights at a fixed maximum value. {it:#} must be
positive; {cmd:truncate(0)} and negative values are errors ({cmd:r(198)}).

{phang}
{opt stabilize} creates stabilized weights by multiplying by the marginal
probability of treatment, {it:sw} = P(A=a)/P(A=a|X). This is the ATE
stabilization and it is defined only when the input weights are
{it:unstabilized} inverse-probability weights (the 1/PS scale, as auto-generated
from a propensity score under {opt estimand(ate)}). ATT and ATC weights are odds
ratios normalized to 1 in the target arm, so no stabilization of this form
applies to them: {opt stabilize} with {opt estimand(att)} or {opt estimand(atc)}
and auto-generated weights is rejected. When weights are supplied with
{opt wvar()} their scale is unknown to {cmd:psdash}, so a note is printed
instead.

{phang}
{opt extreme(# #)} sets the two extreme-weight cutoffs (lower and upper) used in
the extreme-weight count and warnings. Defaults are {cmd:10 20}. The lower
cutoff drives {cmd:r(n_extreme)} and its warning; the upper drives
{cmd:r(n_very_extreme)} and the maximum-weight warning. These cutoffs
are {it:absolute} and therefore scale-dependent: the defaults suit stabilized
weights (centred near 1), whereas unstabilized ATE weights (1/PS) routinely run
larger, so raise the cutoffs accordingly. The scale-free maximum-to-mean weight
ratio is always reported and returned in {cmd:r(max_ratio)}; a ratio of 20 or
more is flagged as a finding, meaning one observation carries at least twenty
times the mean weight and dominates any weighted estimate. That dominance
threshold is fixed and is not affected by {opt extreme()}.

{phang}
{opt generate(name)} specifies the variable name for modified weights. Required with
{opt trim()}, {opt truncate()}, or {opt stabilize}; {opt generate()} without one of
them is an error reported before any output. The name may not be the treatment,
the {opt wvar()} variable, the propensity score, or any {opt psvars()} variable,
even with {opt replace}, and may not use the reserved {cmd:_psdash_} prefix.

{phang}
{opt replace} allows overwriting an existing variable.

{phang}
{opt detail} displays the full percentile distribution.

{phang}
{opt iivwcomponent(string)} selects which iivw weight variable to summarize
after {cmd:iivw_weight}. Allowed values are {cmd:treatment} (the default
IPTW component, e.g. {cmd:_iivw_tw}), {cmd:final} (the final analysis weight,
e.g. {cmd:_iivw_weight}), and {cmd:visit} (the visit-intensity component,
e.g. {cmd:_iivw_iw}). The visit component is descriptive only; overlap and
support diagnostics remain treatment-propensity diagnostics. The component is
resolved only from iivw metadata that {cmd:psdash}'s producer check has
verified, and {opt iivwcomponent()} may not be combined with {opt wvar()}: two
options that both name the weight variable is an error, not a precedence
question.

{phang}
{opt graph} displays a weight distribution histogram.

{phang}
{opt compact} is accepted for compatibility: each treatment arm's histogram is
always scaled to within-arm fractions of all of that arm's weights, so arm
shapes are comparable when sample sizes differ.

{phang}
{opt xlabel(numlist)} specifies custom x-axis labels for the weight histogram. It is
ignored unless {opt graph} is also specified. Without {opt xlabel()}, psdash uses round,
data-driven tick intervals. If the maximum is more than 1.5 times both p99 and
the lower {opt extreme()} cutoff, the graph focuses on the central distribution
through a rounded limit based on the larger cutoff and notes the omitted count
and full maximum; numerical diagnostics still use every weight. Specifying
{opt xlabel()} disables that automatic display cap.

{phang}
{opt xlsx(filename)} exports the weight summary statistics to an Excel file
(a two-column Metric/Value sheet). For a binary treatment the sheet includes
p99, the maximum-to-mean weight ratio, and ESS by arm, plus the modified-weight
rows (mean, SD, maximum, CV, ESS, ESS %) when {opt generate()} is used.

{phang}
{opt sheet(string)} specifies the Excel sheet name. Default is {cmd:"Weights"}. The name may
have at most 31 bytes (a multibyte character counts each byte), may not
contain {cmd::} {cmd:\} {cmd:/} {cmd:?} {cmd:*} {cmd:[} {cmd:]} or a double quote, backtick or dollar sign,
may not begin or end with an apostrophe, and may not be the reserved name
{cmd:History} (in any case). It is checked before any computation; an invalid
name is an error ({cmd:r(198)}).

{pstd}
{bf:Interpretation:} An ESS above 50% of the original sample size is typical. A
coefficient of variation (CV) greater than 1 indicates substantial weight
variability that may inflate variance of treatment effect estimates. The
default extreme-weight cutoffs (10, 20) are calibrated for stabilized
weights; for unstabilized weights judge instead by the CV and the
maximum-to-mean ratio, or raise the cutoffs with {opt extreme()}. Consider trimming
or truncating extreme weights.

{dlgtab:support options}

{phang}
{opt crump} applies the empirical Crump et al. (2009) trimming search. Under the
paper's homoscedastic approximation, the selected symmetric region minimizes
an asymptotic variance criterion for the average treatment effect in the
retained subpopulation; it does not preserve the original-population ATE. When
every assessed score is strictly inside (0,1), the Corollary 1 full-sample
inequality is checked first and can return alpha = 0. Otherwise, an ascending
grid from 0.001 through 0.500 in steps of 0.001 selects the first alpha
satisfying 1/[alpha(1-alpha)] <= 2 times the retained-sample mean of
1/[PS(1-PS)]. The retained region includes its endpoints. Exact boundary
scores cannot qualify for alpha zero and are excluded by positive
thresholds. A grid with no nonempty retained-sample crossing fails with error
498; the final retained sample must also contain both treatment
arms. Restricted to binary treatment; for multi-group treatments, use
{opt threshold()} instead.

{phang}
{opt threshold(#)} specifies a manual trimming threshold. For binary treatment,
observations with PS < threshold or PS > 1-threshold are excluded, and both
{cmd:r(trim_lower)} and {cmd:r(trim_upper)} are returned. For multiple
treatments the rule is one-sided — a unit is retained only if every GPS
component satisfies {it:e_j(X)} >= threshold — so only {cmd:r(trim_lower)}, the
floor, is returned. For every treatment type {it:#} must be strictly between 0
and 0.5; any other value is an error.

{phang}
{opt qtrim(#)} bases the reported common-support region on within-group percentiles
({it:#} and 100-{it:#}) of the propensity score rather than the default min-max
overlap. The min-max region is optimistic: a single observation with an
extreme PS can stretch the reported interval and hide interior sparsity. A
small value such as {cmd:qtrim(1)} or {cmd:qtrim(2.5)} gives a more robust boundary. {it:#}
must be strictly between 0 and 50; any other value is an error. Binary
treatment only.

{phang}
{opt gpsfloor(#)} sets the practical-positivity floor for the multi-group
generalized-positivity diagnostic. For K treatments each unit has a full GPS
vector {it:e_1(X), ..., e_K(X)}; positivity requires {it:min_j e_j(X)} to be bounded
away from zero (Li and Li 2019, Assumption 2), i.e. every unit must have a
non-negligible probability of receiving {it:each} arm — not merely the arm it
received. A unit with {it:min_j e_j(X)} below {it:#} is flagged as a positivity
violation and forces a non-PASS verdict. {it:#} must be strictly between 0 and
1; default is 0.01. Applies to multi-group treatments only.

{pmore}
This replaces the previous multi-group rule, which reduced each unit to the
probability of its {it:observed} arm and intersected binary min-max ranges — a
scalarization that could report "Good" while an unreceived arm had essentially
zero probability. The observed-arm overlap range is still shown, labelled as
informational. There is no universal positivity threshold (McCaffrey et
al. 2013); report {cmd:r(min_gps)} and tune {opt gpsfloor()} to the design.

{phang}
{opt generate(name)} creates an indicator variable equal to 1 for
observations within the support region. With {opt crump} or {opt threshold()},
the indicator marks the trimmed region. Without trimming, binary treatment marks
the empirical common-support interval of the propensity score, and multi-group
treatment marks {it:min_j e_j(X)} >= {opt gpsfloor()} — the panel's own primary
diagnostic, not the observed-arm overlap range, which the output labels
informational and which is not a valid multi-arm support rule. The name may
not be a variable in {opt covariates()} (or, with {opt compare}, a detected
covariate), including the base variable of a factor-variable term.

{phang}
{opt replace} allows overwriting an existing variable specified in
{opt generate()}.

{phang}
{opt compare} reports a pre/post-trimming comparison of key
diagnostics: observations retained, percentage outside common support,
effective sample size (ESS) as a percentage of N, and maximum |SMD| (when
covariates are available). Requires trimming ({opt crump} or {opt threshold()}); binary
treatment only. This closes the "did trimming help?" loop. The pre/post values
are returned in {cmd:r(*_pre)} and {cmd:r(*_post)}.

{phang}
{opt nograph} suppresses the PS density graph.

{phang}
{opt compact} replaces the detailed multi-group component density panels with
one box-plot region of the minimum GPS component by observed treatment arm. It
has no effect for binary treatments.

{pstd}
The detailed multi-group support graph uses the overlap graph's
component-specific axes, relevant-only floor lines, and filled three-component
row.

{phang}
{opt xlsx(filename)} exports the support summary statistics to an Excel file
(a two-column Metric/Value sheet).

{phang}
{opt sheet(string)} specifies the Excel sheet name. Default is {cmd:"Support"}. The name may
have at most 31 bytes (a multibyte character counts each byte), may not
contain {cmd::} {cmd:\} {cmd:/} {cmd:?} {cmd:*} {cmd:[} {cmd:]} or a double quote, backtick or dollar sign,
may not begin or end with an apostrophe, and may not be the reserved name
{cmd:History} (in any case). It is checked before any computation; an invalid
name is an error ({cmd:r(198)}).

{pstd}
{bf:Interpretation:} Observations outside common support lack counterparts in the
other treatment group, violating the positivity assumption. More than 10%
outside support warrants attention. With {opt crump}, alpha is data-dependent
and the estimand changes to the retained subpopulation; the symmetric
{cmd:[0.1,0.9]} interval is a useful rule-of-thumb comparator, not a universal
optimum.

{dlgtab:combined options}

{phang}
{opt nooverlap}, {opt nobalance}, {opt noweights}, {opt nosupport} suppress
the corresponding panel from the combined dashboard.

{pstd}
For a binary treatment the combined graph shows the overlap density, the Love
plot, the weight distribution, and a {bf:Diagnostic Summary} scorecard: the
overall verdict ({cmd:PASS} or {cmd:FAIL}, as in {cmd:r(verdict)}) with its
finding count, and one row per executed panel giving its key metrics and an
{cmd:OK} or {cmd:Flag} status. The support analysis always runs and feeds the
verdict and stored results; only its density graph, which repeats the overlap
density, is left out. With {opt nooverlap} the support density is shown in the
overlap panel's place.

{phang}
{opt supportgraph} restores the support density panel in place of the
scorecard for a binary treatment. It does not change any diagnostic or stored
result, and has no effect for multi-group treatments (a note says so).

{phang}
{opt threshold(#)} sets the SMD imbalance threshold for the balance panel in
the combined dashboard. It is not passed to the support panel. It must be
positive and is validated even when the balance panel is skipped
({opt nobalance}, or no covariates detected).

{phang}
{opt overlapmax(#)} sets the threshold (percent outside common support) above
which the binary-treatment overlap and support panels are flagged in the overall
verdict. Default is 10. For multi-group treatments, {opt gpsfloor()} drives the
positivity verdict; observed-arm min/max overlap is descriptive only.

{phang}
{opt essmin(#)} sets the minimum overall effective sample size (percent of N) below
which the weight panel is flagged. Default is 50. Per-arm ESS collapse, weight
variability, extremes, dominance, and positivity remain independent findings.

{phang}
{opt imbalmax(#)} sets the maximum number of SMD-imbalanced covariates tolerated
before the balance panel is flagged. Default is 0. Variance-ratio and
exact-boundary findings remain active independently.

{phang}
{opt gpsfloor(#)} sets the multi-group practical-positivity floor and is passed to
both the overlap and support panels, which each evaluate the full GPS vector. {it:#}
must be strictly between 0 and 1; default is 0.01. A unit below the floor is a
finding in both panels, so it contributes twice to {cmd:r(n_warnings)}; the panel
labels in {cmd:r(warnings)} identify the source. Applies to multi-group treatments
only.

{pstd}
When a longitudinal producer contract is detected, {cmd:psdash combined} routes
to period diagnostics. {opt report()}, {opt saving()}, {opt scheme()},
{opt supportgraph}, and any {opt nooverlap}, {opt nobalance}, {opt noweights}, or
{opt nosupport} option are rejected with {cmd:r(198)}. Nondefault values of {opt threshold()},
{opt overlapmax()}, {opt essmin()}, {opt imbalmax()}, or {opt gpsfloor()} are
also rejected with {cmd:r(198)}. Defaults are accepted but do not alter period
diagnostics; {opt title()}, {opt dryrun}, and explicit input overrides remain
available. The longitudinal engine diagnoses the producer's treatment,
propensity score, and weight, so {opt covariates()} and {opt psvars()} are not
allowed, {opt reference()} is allowed only as the reference level 0 of
the 0/1 treatment, and {opt estimand()} must match the producer's estimand (ignoring
case); any other value is an error ({cmd:r(198)}). Non-integer period values,
including float-stored periods, are supported. {cmd:r(max_pct_outside)} is
missing when no period has both treatment arms.

{phang}
{opt dryrun} reports the auto-detection result (treatment, PS, covariates,
weights, estimand, source, longitudinal flag) and exits without running any
panel. Equivalent to {cmd:psdash detect}.

{phang}
{opt report(filename)} writes a multi-sheet Excel workbook ({cmd:.xlsx}) bundling each
panel's table (Overlap, Balance, Weights, Support) plus a Summary sheet with
the overall verdict and thresholds. On failure, psdash restores the previous
workbook or removes a new partial file. Only a successful run returns the
path in {cmd:r(report)}. If
the workbook cannot be written, the remaining panels still run and print once,
{opt saving()} still runs, {cmd:r(report)} is not set, and the command exits
with the write error.

{phang}
{opt saving(filename)} exports the combined graph (not individual panels) to an
image file; the format is set by the filename extension ({cmd:.png}, {cmd:.pdf},
etc.). Use {helpb graph save} for a {cmd:.gph} file.

{pstd}
For a multi-group treatment, the combined overlap panel is one grouped
box-plot region containing every GPS component, and the support panel is one
box-plot region of the minimum GPS component by observed treatment arm. This
avoids nesting a multi-panel graph inside each dashboard cell. The standalone
{cmd:overlap} and {cmd:support} commands retain one detailed density panel per GPS
component.

{dlgtab:detect options}

{phang}
{cmd:psdash detect} accepts the common detection options ({opt covariates()}, {opt wvar()},
{opt estimand()}, {opt psvars()}, {opt reference()}) and runs only the auto-detection layer,
printing what it resolved and returning it in {cmd:r()}. It runs no diagnostics and
creates no graphs, so it is a safe way to inspect the 9-mode detector before
committing to a full run. An empty requested sample or a sample with no usable
resolved inputs exits with {cmd:r(2000)}. See {help psdash##detection:Detection sources}
below.


{marker remarks}{...}
{title:Remarks}

{pstd}
{cmd:psdash} is designed to work in nine modes:

{phang2}
1. {bf:After teffects}: treatment, covariates, PS, and weights are fully
auto-detected. Just run {cmd:psdash combined}. Supported subcommands are
{cmd:ipw}, {cmd:ipwra}, and {cmd:aipw}; {cmd:teffects psmatch} is rejected
(matched-design diagnostics are not implemented). All panels diagnose the
{cmd:e(sample)} estimation sample.

{phang2}
2. {bf:After tmle}: treatment, {cmd:_tmle_ps}, covariates, and estimand are
auto-detected from the tmle contract state. Run {cmd:psdash combined} or an
individual subcommand.

{phang2}
3. {bf:After ltmle}: run {cmd:psdash combined}. It reports period-by-period PS
overlap and contract-weight summaries instead of silently pooling person-period
rows as if they were cross-sectional observations.

{phang2}
4. {bf:After msm_weight}: treatment, the per-period treatment propensity
{cmd:_msm_ps}, the analysis weight {cmd:_msm_weight} (the weight {cmd:msm_fit}
uses), and the id/period structure are auto-detected from msm dataset metadata
(contracts 1.0 and 1.1). Diagnostics are restricted to the treatment-decision
risk set ({cmd:_msm_risk_var} under contract 1.1, {cmd:_msm_decision_risk}
under 1.0), so rows after the outcome or censoring are not counted as
incomplete. Use {cmd:wvar(_msm_tw_weight)} for the treatment-only weight; it is
untruncated, so it is the right input when deciding whether or where to
truncate, and it reproduces psdash 1.7.5's numbers. Run
{cmd:psdash combined} for the longitudinal diagnostic; it complements
{cmd:msm_diagnose} by adding the per-period overlap panel.

{phang2}
5. {bf:After tte_weight ..., save_ps}: the observed treatment (not the assigned
trial arm), the saved switch/treatment propensity, its marker, the IP weight, and
the id/period structure are auto-detected from tte dataset metadata. Run
{cmd:psdash combined}. The {cmd:save_ps} option is required so the propensity score
survives in the dataset. Rows without a marker have no score because they are not
treatment decisions (for example a per-protocol grace period); they are outside
the risk set. Constant-action rows, whose exact 0 or 1 score tte set without a
model, as for continued treatment when treatment is absorbing, are counted in
{cmd:r(n_constant_action)}. They are not positivity violations and are left out
of the overlap table, but stay in the weight summaries. A score of exactly 0 or 1
that the model itself predicts still counts as a violation.

{phang2}
6. {bf:After iivw_weight}: treatment, {cmd:_iivw_ps}, treatment-model covariates, and
{cmd:_iivw_tw} are auto-detected from iivw dataset metadata. Run
{cmd:psdash combined}. Use {cmd:psdash weights, iivwcomponent(final)} when you want the
final FIPTIW/IPTW analysis-weight distribution.

{phang2}
7. {bf:After logit/probit}: treatment and covariates are auto-detected from
{cmd:e()}. The user must provide the PS variable (from {cmd:predict}).

{phang2}
8. {bf:After mlogit (multi-group)}: for multi-valued treatments, treatment
and covariates are auto-detected from {cmd:e()}. The user runs
{cmd:predict ps1 ps2 ps3, pr} and passes the GPS variables via
{opt psvars(ps1 ps2 ps3)}. Auto-generated IPTW weights are built from the
{opt psvars()} columns, as after {cmd:teffects}. Specifying the treatment
explicitly ({cmd:psdash} {it:subcmd} {cmd:arm, psvars(...)}) is manual mode: it
uses the data as given and does not read {cmd:e(sample)} or the
{cmd:e(cmdline)} covariates.

{phang2}
9. {bf:Manual}: the user provides treatment and PS variables explicitly,
along with covariates and/or weights via options.

{marker detection}{...}
{pstd}
{bf:Detection sources.} The table below summarizes, for each detection source,
what {cmd:psdash} reads and how it routes. Run {cmd:psdash detect} (or
{cmd:psdash combined, dryrun}) to see which source fired for your data.

{p2colset 5 18 22 2}{...}
{p2col:{bf:Source}}{bf:Reads and routes to}{p_end}
{p2line}
{p2col:{cmd:teffects}}reads {cmd:e()} treatment, PS, covariates, and weight; routes to cross-sectional diagnostics{p_end}
{p2col:{cmd:tmle}}reads the contract treatment, PS, and covariates; routes to cross-sectional diagnostics{p_end}
{p2col:{cmd:ltmle}}reads the contract ID, period, PS, and weights; routes to longitudinal diagnostics{p_end}
{p2col:{cmd:msm}}reads the contract ID, period, PS, and weights; routes to longitudinal diagnostics{p_end}
{p2col:{cmd:tte}}reads the contract trial, period, PS, and weight; routes to longitudinal diagnostics{p_end}
{p2col:{cmd:iivw}}reads the contract PS, covariates, and treatment weight; routes to cross-sectional diagnostics{p_end}
{p2col:{cmd:logit}/{cmd:probit}}reads treatment and covariates from {cmd:e()} with a user-supplied PS; routes to binary panels{p_end}
{p2col:{cmd:mlogit}}reads {cmd:e()} treatment/covariates and {opt psvars()}; routes to multi-group diagnostics{p_end}
{p2col:{cmd:manual}}reads treatment and PS arguments; routes to binary or multi-group diagnostics{p_end}
{p2colreset}{...}

{pstd}
{bf:Default behavior of {cmd:balance}:} When a PS variable is available, {cmd:psdash balance}
auto-generates IPTW weights for the requested {opt estimand()} and displays {it:adjusted}
columns (SMD Adj, VR Adj) alongside the raw columns. Pass {opt nowvar} to show raw
balance only, or {opt wvar()} to supply a pre-computed weight variable. The
{opt estimand()} option (default {cmd:ate}) controls which IPTW formula is used; after
{cmd:teffects} it is auto-detected from {cmd:e(stat)} when not specified explicitly.

{pstd}
Internally generated propensity scores and IPTW weights are temporary and are
removed automatically at command exit. Use {opt wvar()} for pre-computed weights
or {cmd:psdash weights, generate()} with a modification option when you want to
save a new weight variable.

{pstd}
{bf:Multi-group ATC note:} The ATC estimand is not uniquely defined for a
multi-valued treatment (K>2 groups), because there is no single control group
to target. When {opt estimand(atc)} is requested with K>2 groups, {cmd:psdash}
rejects the request with an error ({cmd:r(198)}) rather than substitute
generalized ATE weights under an {cmd:atc} label. For a group-targeted estimand
with K>2 groups, use {opt estimand(att)} together with {opt reference()} to
weight every group toward a chosen reference group's covariate distribution, or
fit a binary contrast. Binary (K=2) treatments — including arbitrary two-level
codings, not only 0/1 — are unaffected and use the standard ATC weights
({cmd:(1-e)/e} for treated, {cmd:1} for control). The control arm is level 0
for a treatment coded 0/1, or the {opt reference()} arm (default: the smaller
level) for any other two-level coding.

{pstd}
{bf:Diagnostic workflow:} A typical PS analysis proceeds as follows: (1) estimate
propensity scores; (2) check PS overlap and AUC; (3) trim if necessary using
{cmd:psdash support, crump} for binary treatments or {cmd:threshold()} for multi-group
treatments; (4) check covariate balance using SMD, variance ratios, and
optionally KS statistics; (5) assess weight distribution, ESS, and extreme
weights; (6) proceed to outcome analysis only when diagnostics are
satisfactory. {cmd:psdash combined} runs steps 2-5 in a single command.

{pstd}
{bf:Reading the status lines:} each panel ends with a status line. {cmd:Adequate}
(balance), {cmd:Acceptable} (weights), or a line without {cmd:WARNING} (overlap,
support) means no diagnostic in that panel crossed its threshold. {cmd:WARNING}
(overlap, weights, support) or {cmd:IMBALANCED} (balance) means the panel has at
least one finding. Panel status lines are descriptive; the only
machine-readable verdict is {cmd:psdash combined}'s {cmd:r(verdict)}, which is
{cmd:PASS} or {cmd:FAIL}, and any panel finding makes it {cmd:FAIL}. A
{cmd:WARNING} panel under an overall {cmd:FAIL} is therefore consistent. A
finding does not prove the analysis invalid by itself; it identifies the next
check to make. Poor overlap
usually calls for tighter eligibility criteria or trimming. Large SMDs point to
model revision or additional covariates. Low ESS or extreme weights point to
stabilization, trimming, truncation, or a different estimand.


{marker examples}{...}
{title:Examples}

{pstd}
All examples below use Stata's built-in {cmd:sysuse} or {cmd:webuse}
datasets, so they can be copied exactly as shown after installing
{cmd:psdash}. The {cmd:sysuse auto} examples use {cmd:foreign} as a
convenient binary treatment indicator. The {cmd:webuse cattaneo2} examples
show a more realistic treatment-effects workflow. They are intended to
illustrate syntax and diagnostics, not to endorse a final causal specification.

{pstd}
{bf:1. Manual propensity-score workflow with sysuse auto.} Estimate the propensity
score with {cmd:logit}, save the fitted probabilities in {cmd:ps}, then run each
diagnostic explicitly. Because this is a manual workflow, {cmd:balance} is told
which covariates to assess.

{phang2}{cmd:. sysuse auto, clear}{p_end}
{phang2}{cmd:. logit foreign mpg weight length}{p_end}
{phang2}{cmd:. predict double ps, pr}{p_end}
{phang2}{cmd:. psdash overlap foreign ps}{p_end}
{phang2}{cmd:. psdash balance foreign ps, covariates(mpg weight length) loveplot}{p_end}
{phang2}{cmd:. psdash weights foreign ps}{p_end}
{phang2}{cmd:. psdash support foreign ps, crump generate(in_support)}{p_end}

{pstd}
{bf:2. Fully automatic workflow after teffects with webuse cattaneo2.} Here
{cmd:teffects ipw} estimates the propensity score internally. After that, {cmd:psdash}
reads the treatment ({cmd:mbsmoke}), the estimated PS, the covariates, and the
implied weighting scheme from {cmd:e()}, so the subcommands can be called without
retyping variable names.

{phang2}{cmd:. webuse cattaneo2, clear}{p_end}
{phang2}{cmd:. teffects ipw (bweight) (mbsmoke mage prenatal1 mmarried fbaby)}{p_end}
{phang2}{cmd:. psdash combined}{p_end}
{phang2}{cmd:. psdash balance}{p_end}

{pstd}
{bf:3. Using pre-computed weights with sysuse auto.} If weights were created
outside {cmd:psdash}, pass them through {opt wvar()} so that the weight and balance
diagnostics use the same variable.

{phang2}{cmd:. sysuse auto, clear}{p_end}
{phang2}{cmd:. logit foreign mpg weight length}{p_end}
{phang2}{cmd:. predict double ps, pr}{p_end}
{phang2}{cmd:. gen double ipw = cond(foreign == 1, 1/ps, 1/(1-ps))}{p_end}
{phang2}{cmd:. psdash weights foreign ps, wvar(ipw) detail graph}{p_end}
{phang2}{cmd:. psdash balance foreign ps, covariates(mpg weight length) wvar(ipw)}{p_end}

{pstd}
{bf:4. Using psdash after iivw_weight.} After {cmd:iivw_weight} with a treatment model,
{cmd:psdash combined} auto-detects the iivw treatment propensity-score contract. The
final weight can be summarized explicitly with {opt iivwcomponent(final)}.

{phang2}{cmd:. iivw_weight, id(id) time(months) visit_cov(age sex bl_edss bl_sdmt) treat(treated) treat_cov(age sex bl_edss bl_sdmt) replace nolog}{p_end}
{phang2}{cmd:. psdash combined}{p_end}
{phang2}{cmd:. psdash weights, iivwcomponent(final) detail graph}{p_end}

{pstd}
{bf:5. ATT workflow after teffects, atet.} When {cmd:teffects} is fit with {cmd:, atet}, {cmd:psdash}
maps Stata's ATET result to {cmd:estimand(att)} internally. That lets the balance
and weight diagnostics use ATT weights automatically.

{phang2}{cmd:. webuse cattaneo2, clear}{p_end}
{phang2}{cmd:. teffects ipw (bweight) (mbsmoke mage prenatal1 mmarried fbaby), atet}{p_end}
{phang2}{cmd:. psdash balance}{p_end}
{phang2}{cmd:. psdash weights, detail}{p_end}

{pstd}
{bf:6. Focused option examples on sysuse auto.} These examples show a few common
follow-up diagnostics once {cmd:ps} already exists: add KS statistics to the balance
table, create trimmed or stabilized weights, and mark observations inside
common support.

{phang2}{cmd:. sysuse auto, clear}{p_end}
{phang2}{cmd:. logit foreign mpg weight length}{p_end}
{phang2}{cmd:. predict double ps, pr}{p_end}
{phang2}{cmd:. psdash balance foreign ps, covariates(mpg weight length) ks}{p_end}
{phang2}{cmd:. psdash weights foreign ps, trim(99) generate(ipw_trimmed)}{p_end}
{phang2}{cmd:. psdash weights foreign ps, stabilize generate(ipw_stab)}{p_end}
{phang2}{cmd:. psdash support foreign ps, crump generate(in_support)}{p_end}

{pstd}
{bf:7. Multi-group treatment (3 arms) with mlogit.} When the treatment has more
than two levels, estimate the generalized propensity score with {cmd:mlogit} and
pass the K predicted probabilities via {opt psvars()}. The generated example below
creates a stable three-arm treatment so the multinomial model converges in a
small demonstration dataset.

{phang2}{cmd:. clear}{p_end}
{phang2}{cmd:. set obs 300}{p_end}
{phang2}{cmd:. set seed 20260506}{p_end}
{phang2}{cmd:. gen double age = rnormal(60, 10)}{p_end}
{phang2}{cmd:. gen byte female = runiform() > .5}{p_end}
{phang2}{cmd:. gen double bmi = rnormal(27, 4)}{p_end}
{phang2}{cmd:. gen double eta1 = -0.2 + 0.03*(age-60) + 0.25*female - 0.04*(bmi-27)}{p_end}
{phang2}{cmd:. gen double eta2 = 0.1 - 0.02*(age-60) + 0.02*(bmi-27)}{p_end}
{phang2}{cmd:. gen double den = 1 + exp(eta1) + exp(eta2)}{p_end}
{phang2}{cmd:. gen double p0 = 1/den}{p_end}
{phang2}{cmd:. gen double p1 = exp(eta1)/den}{p_end}
{phang2}{cmd:. gen double u = runiform()}{p_end}
{phang2}{cmd:. gen byte arm = cond(u < p0, 0, cond(u < p0 + p1, 1, 2))}{p_end}
{phang2}{cmd:. mlogit arm age female bmi}{p_end}
{phang2}{cmd:. predict double ps0 ps1 ps2, pr}{p_end}
{phang2}{cmd:. psdash overlap arm , psvars(ps0 ps1 ps2)}{p_end}
{phang2}{cmd:. psdash balance arm , psvars(ps0 ps1 ps2) covariates(age female bmi)}{p_end}
{phang2}{cmd:. psdash weights arm , psvars(ps0 ps1 ps2) detail}{p_end}
{phang2}{cmd:. psdash support arm , psvars(ps0 ps1 ps2) threshold(0.1)}{p_end}

{pstd}
{bf:8. Multi-group with explicit reference group.} Specify {opt reference()} to change
the comparator group for pairwise SMD calculations.

{phang2}{cmd:. psdash balance arm , psvars(ps0 ps1 ps2) covariates(age female bmi) reference(1)}{p_end}


{marker results}{...}
{title:Stored results}

{pstd}
Each subcommand stores results in {cmd:r()}.

{pstd}
{bf:Multi-group note:} For binary (0/1) treatment, stored results use binary group
names such as {cmd:r(N_treated)} and {cmd:r(N_control)}. For multi-group treatment runs,
per-group results use the naming convention {cmd:r(N_group_{it:<level>})},
{cmd:r(ess_group_{it:<level>})}, etc. Additionally, {cmd:r(K)} returns the number of groups,
{cmd:r(levels)} lists the treatment values, and {cmd:r(reference)} identifies the
reference group.

{pstd}
{bf:Estimation-sample note:} After {cmd:teffects}, every subcommand (including {cmd:detect}) restricts its
diagnostic sample to {cmd:e(sample)} and additionally returns {cmd:r(n_estimation)}
(observations in the estimation sample that were diagnosed) and {cmd:r(n_excluded)}
(requested observations dropped because the fitted estimator did not use them).

{dlgtab:overlap}

{synoptset 30 tabbed}{...}
{p2col 5 30 34 2: Scalars}{p_end}
{synopt:{cmd:r(N)}}total observations{p_end}
{synopt:{cmd:r(N_treated)}}treated observations{p_end}
{synopt:{cmd:r(N_control)}}control observations{p_end}
{synopt:{cmd:r(mean_ps_treated)}}mean PS in treated group{p_end}
{synopt:{cmd:r(mean_ps_control)}}mean PS in control group{p_end}
{synopt:{cmd:r(min_ps_treated)}}min PS in treated group{p_end}
{synopt:{cmd:r(max_ps_treated)}}max PS in treated group{p_end}
{synopt:{cmd:r(min_ps_control)}}min PS in control group{p_end}
{synopt:{cmd:r(max_ps_control)}}max PS in control group{p_end}
{synopt:{cmd:r(overlap_lower)}}lower bound of overlap region{p_end}
{synopt:{cmd:r(overlap_upper)}}upper bound of overlap region{p_end}
{synopt:{cmd:r(n_outside)}}observations outside overlap{p_end}
{synopt:{cmd:r(pct_outside)}}percentage outside overlap{p_end}
{synopt:{cmd:r(auc)}}PS-model C-statistic, when available{p_end}
{synopt:{cmd:r(n_ps_boundary)}}observations with PS exactly 0 or 1{p_end}
{synopt:{cmd:r(n_ps_near_boundary)}}observations with PS < 0.01 or > 0.99{p_end}
{synopt:{cmd:r(min_gps)}}sample minimum of {it:min_j e_j(X)}{p_end}
{synopt:{cmd:r(n_gps_violate)}}units below {opt gpsfloor()} on any GPS{p_end}
{synopt:{cmd:r(pct_gps_violate)}}percentage below the GPS floor{p_end}
{synopt:{cmd:r(gps_floor)}}GPS positivity floor used{p_end}
{synopt:{cmd:r(min_gps_group_*)}}minimum arm-{it:j} GPS across units{p_end}

{p2col 5 30 34 2: Macros}{p_end}
{synopt:{cmd:r(treatment)}}treatment variable name{p_end}
{synopt:{cmd:r(psvar)}}PS variable or {cmd:auto-generated}{p_end}
{synopt:{cmd:r(estimand)}}target estimand ({cmd:ate}, {cmd:att}, or {cmd:atc}){p_end}
{synopt:{cmd:r(source)}}detection source{p_end}

{p2col 5 30 34 2: Matrices}{p_end}
{synopt:{cmd:r(gps_means)}}mean GPS by observed group and component{p_end}

{pstd}
For a multi-valued treatment, {cmd:psdash overlap} reports the same full-vector
generalized-positivity block as {cmd:psdash support} and raises a finding when any
unit falls below {opt gpsfloor()}. The observed-arm overlap bounds
({cmd:r(overlap_lower)}, {cmd:r(overlap_upper)}, {cmd:r(pct_outside)}) intersect
arm-specific ranges of the observed-arm score and are informational only; they
are not a valid multi-arm common-support rule.

{dlgtab:balance}

{synoptset 30 tabbed}{...}
{p2col 5 30 34 2: Scalars}{p_end}
{synopt:{cmd:r(N)}}total observations{p_end}
{synopt:{cmd:r(N_treated)}}treated observations{p_end}
{synopt:{cmd:r(N_control)}}control observations{p_end}
{synopt:{cmd:r(max_smd_raw)}}maximum |SMD| before adjustment{p_end}
{synopt:{cmd:r(max_smd_adj)}}maximum adjusted |SMD|, if weighted{p_end}
{synopt:{cmd:r(max_vr_raw)}}most deviant raw variance ratio{p_end}
{synopt:{cmd:r(max_vr_adj)}}most deviant adjusted variance ratio{p_end}
{synopt:{cmd:r(max_ks_raw)}}maximum raw KS statistic{p_end}
{synopt:{cmd:r(max_ks_adj)}}maximum adjusted KS statistic{p_end}
{synopt:{cmd:r(n_imbalanced)}}SMD above cutoff or undefined{p_end}
{synopt:{cmd:r(n_vr_imbalanced)}}nonbinary covariates outside VR bounds{p_end}
{synopt:{cmd:r(n_vr_imbalanced_raw)}}raw VR findings{p_end}
{synopt:{cmd:r(n_vr_imbalanced_adj)}}adjusted VR findings, when weighted{p_end}
{synopt:{cmd:r(n_vr_contrasts_imbalanced)}}VR findings over contrasts, multi-group{p_end}
{synopt:{cmd:r(n_binary_vr)}}binary covariates omitted from VR count{p_end}
{synopt:{cmd:r(n_cov_incomplete)}}covariates with panel-sample missingness{p_end}
{synopt:{cmd:r(n_cov_min)}}smallest N among covariate rows{p_end}
{synopt:{cmd:r(threshold)}}threshold used{p_end}
{synopt:{cmd:r(n_ps_boundary)}}observations with PS exactly 0 or 1{p_end}
{synopt:{cmd:r(n_ps_near_boundary)}}observations with PS < 0.01 or > 0.99{p_end}
{synopt:{cmd:r(n_wt_undefined)}}undefined generated weights{p_end}
{synopt:{cmd:r(n_wt_dropped)}}rows dropped for missing weight or PS{p_end}
{synopt:{cmd:r(n_warnings)}}machine-readable findings{p_end}

{p2col 5 30 34 2: Macros}{p_end}
{synopt:{cmd:r(treatment)}}treatment variable name{p_end}
{synopt:{cmd:r(estimand)}}target estimand{p_end}
{synopt:{cmd:r(varlist)}}covariates assessed{p_end}
{synopt:{cmd:r(wvar)}}weight variable or {cmd:auto-generated}{p_end}
{synopt:{cmd:r(cov_miss_vars)}}covariates with missing values, when any{p_end}
{synopt:{cmd:r(vr_na_vars)}}binary covariates excluded from VR{p_end}
{synopt:{cmd:r(source)}}detection source{p_end}
{synopt:{cmd:r(warnings)}}finding labels{p_end}

{p2col 5 30 34 2: Matrices}{p_end}
{synopt:{cmd:r(balance)}}covariate balance-statistics matrix{p_end}
{synopt:{cmd:r(smd)}}raw/adjusted covariate-by-SMD matrix{p_end}

{pstd}
{cmd:r(n_ps_boundary)} and {cmd:r(n_ps_near_boundary)} are posted for two-level
treatments (any coding) and not when K > 2. {cmd:r(max_vr_raw)} and
{cmd:r(max_vr_adj)} are missing when no covariate has an assessable variance
ratio (all two-level or constant).

{pstd}
For binary treatments, the balance matrix columns are: {cmd:Mean_T}, {cmd:Mean_C}, {cmd:SMD_Raw},
{cmd:VR_Raw}, {cmd:KS_Raw}, {cmd:Mean_T_Adj}, {cmd:Mean_C_Adj}, {cmd:SMD_Adj},
{cmd:VR_Adj}, {cmd:KS_Adj}. Adjusted columns contain missing values if no
weights are applied. {cmd:KS_Adj} is the weighted empirical-CDF KS statistic.

{pstd}
For multi-group treatments, {cmd:r(balance)} contains one five-column block for
each non-reference group: mean in the comparison group, mean in the reference
group, SMD, variance ratio, and KS statistic. When weights are applied, a second
five-column adjusted block is added for each non-reference group. Column names
include the compared treatment levels.

{dlgtab:weights}

{synoptset 30 tabbed}{...}
{p2col 5 30 34 2: Scalars}{p_end}
{synopt:{cmd:r(N)}}total observations{p_end}
{synopt:{cmd:r(N_treated)}}treated observations{p_end}
{synopt:{cmd:r(N_control)}}control observations{p_end}
{synopt:{cmd:r(mean_wt)}}mean weight{p_end}
{synopt:{cmd:r(sd_wt)}}SD of weights{p_end}
{synopt:{cmd:r(min_wt)}}minimum weight{p_end}
{synopt:{cmd:r(max_wt)}}maximum weight{p_end}
{synopt:{cmd:r(cv)}}coefficient of variation{p_end}
{synopt:{cmd:r(ess)}}effective sample size{p_end}
{synopt:{cmd:r(ess_pct)}}ESS as % of N{p_end}
{synopt:{cmd:r(ess_treated)}}ESS for treated group{p_end}
{synopt:{cmd:r(ess_control)}}ESS for control group{p_end}
{synopt:{cmd:r(ess_pct_treated)}}ESS % for treated group{p_end}
{synopt:{cmd:r(ess_pct_control)}}ESS % for control group{p_end}
{synopt:{cmd:r(n_extreme)}}weights above the lower extreme cutoff{p_end}
{synopt:{cmd:r(n_very_extreme)}}weights above the upper extreme cutoff{p_end}
{synopt:{cmd:r(pct_extreme)}}percentage of extreme weights{p_end}
{synopt:{cmd:r(max_ratio)}}maximum-to-mean weight ratio (scale-free){p_end}
{synopt:{cmd:r(extreme_hi)}, {cmd:r(extreme_vhi)}}extreme-weight cutoffs used{p_end}
{synopt:{cmd:r(p1)}}1st percentile{p_end}
{synopt:{cmd:r(p5)}}5th percentile{p_end}
{synopt:{cmd:r(p95)}}95th percentile{p_end}
{synopt:{cmd:r(p99)}}99th percentile{p_end}
{synopt:{cmd:r(n_ps_boundary)}}observations with PS exactly 0 or 1{p_end}
{synopt:{cmd:r(n_ps_near_boundary)}}observations with PS < 0.01 or > 0.99{p_end}
{synopt:{cmd:r(n_wt_undefined)}}undefined generated weights{p_end}
{synopt:{cmd:r(n_wt_dropped)}}rows dropped for missing weight or PS{p_end}

{p2col 5 30 34 2: Macros}{p_end}
{synopt:{cmd:r(wvar)}}weight variable or {cmd:auto-generated}{p_end}
{synopt:{cmd:r(treatment)}}treatment variable name{p_end}
{synopt:{cmd:r(estimand)}}target estimand{p_end}
{synopt:{cmd:r(source)}}detection source{p_end}
{synopt:{cmd:r(iivwcomponent)}}selected iivw component, when applicable{p_end}
{synopt:{cmd:r(generate)}}generated variable name (if modification){p_end}

{pstd}
If {opt trim()}, {opt truncate()}, or {opt stabilize} is specified, also returns
{cmd:r(new_mean)}, {cmd:r(new_sd)}, {cmd:r(new_min)}, {cmd:r(new_max)},
{cmd:r(new_cv)}, {cmd:r(new_ess)}, {cmd:r(new_ess_pct)}. {cmd:r(n_ps_boundary)} and
{cmd:r(n_ps_near_boundary)} are posted for a two-level treatment (any coding)
when a propensity score is available.

{dlgtab:support}

{synoptset 30 tabbed}{...}
{p2col 5 30 34 2: Scalars}{p_end}
{synopt:{cmd:r(N)}}total observations{p_end}
{synopt:{cmd:r(N_treated)}}treated observations{p_end}
{synopt:{cmd:r(N_control)}}control observations{p_end}
{synopt:{cmd:r(lower_bound)}}lower bound of common support{p_end}
{synopt:{cmd:r(upper_bound)}}upper bound of common support{p_end}
{synopt:{cmd:r(qtrim)}}support-bound quantile percentage{p_end}
{synopt:{cmd:r(n_outside)}}observations outside support{p_end}
{synopt:{cmd:r(pct_outside)}}percentage outside support{p_end}
{synopt:{cmd:r(n_outside_treated)}}treated outside support{p_end}
{synopt:{cmd:r(n_outside_control)}}control outside support{p_end}
{synopt:{cmd:r(trim_lower)}}lower trimming bound or GPS floor{p_end}
{synopt:{cmd:r(trim_upper)}}upper trim bound (binary; if used){p_end}
{synopt:{cmd:r(n_trimmed)}}observations trimmed (if trimming){p_end}
{synopt:{cmd:r(pct_trimmed)}}percentage trimmed (if trimming){p_end}
{synopt:{cmd:r(N_remaining)}}observations retained after trimming{p_end}
{synopt:{cmd:r(crump_alpha)}}Crump optimal alpha (if {opt crump}){p_end}
{synopt:{cmd:r(n_ps_boundary)}}observations with PS exactly 0 or 1{p_end}
{synopt:{cmd:r(n_ps_near_boundary)}}observations with PS < 0.01 or > 0.99{p_end}
{synopt:{cmd:r(min_gps)}}sample minimum of {it:min_j e_j(X)}{p_end}
{synopt:{cmd:r(n_gps_violate)}}units below {opt gpsfloor()} on any GPS{p_end}
{synopt:{cmd:r(pct_gps_violate)}}percentage below the GPS floor{p_end}
{synopt:{cmd:r(gps_floor)}}GPS positivity floor used{p_end}
{synopt:{cmd:r(min_gps_group_*)}}minimum arm-{it:j} GPS over units{p_end}

{p2col 5 30 34 2: Macros}{p_end}
{synopt:{cmd:r(treatment)}}treatment variable name{p_end}
{synopt:{cmd:r(psvar)}}PS variable or {cmd:auto-generated}{p_end}
{synopt:{cmd:r(estimand)}}target estimand{p_end}
{synopt:{cmd:r(source)}}detection source{p_end}

{p2col 5 30 34 2: Matrices}{p_end}
{synopt:{cmd:r(gps_means)}}mean GPS by observed group and component{p_end}

{pstd}
With {opt compare} (and active trimming) the support command also returns
{cmd:r(n_post)} (observations retained after trimming),
{cmd:r(pct_outside_pre)}/{cmd:r(pct_outside_post)},
{cmd:r(ess_pct_pre)}/{cmd:r(ess_pct_post)}, and
{cmd:r(max_smd_pre)}/{cmd:r(max_smd_post)} (the last pair only when covariates
are available).

{dlgtab:combined}

{pstd}
{cmd:psdash combined} inherits all stored results from its subcommands
(via {cmd:return add}). The combined-level results listed below are the
documented, stable return surface. Because the panels run in sequence and share
some result names (for example {cmd:r(N)}, {cmd:r(pct_outside)}, {cmd:r(treatment)}),
any inherited per-panel result that is not listed below reflects the
{it:last-run} panel rather than a specific one; to read a specific
panel's diagnostics reliably, run that subcommand on its own. In addition:

{synoptset 30 tabbed}{...}
{p2col 5 30 34 2: Macros}{p_end}
{synopt:{cmd:r(treatment)}}treatment variable name{p_end}
{synopt:{cmd:r(psvar)}}PS variable or {cmd:auto-generated}{p_end}
{synopt:{cmd:r(estimand)}}target estimand{p_end}
{synopt:{cmd:r(source)}}detection source{p_end}
{synopt:{cmd:r(wvar)}}weight variable or {cmd:auto-generated}{p_end}
{synopt:{cmd:r(iivwcomponent)}}selected iivw component, when applicable{p_end}
{synopt:{cmd:r(period)}}longitudinal period variable{p_end}
{synopt:{cmd:r(periods)}}included longitudinal period values{p_end}
{synopt:{cmd:r(id)}}longitudinal ID variable, when available{p_end}
{synopt:{cmd:r(riskvar)}}msm risk-set indicator, when supplied{p_end}
{synopt:{cmd:r(psexact)}}tte constant-action marker, if any{p_end}
{synopt:{cmd:r(weight_role)}}role of the diagnosed msm weight{p_end}
{synopt:{cmd:r(regime)}}LTMLE regime metadata, when available{p_end}
{synopt:{cmd:r(method)}}LTMLE method metadata, when available{p_end}
{synopt:{cmd:r(contract_version)}}producer contract version{p_end}
{synopt:{cmd:r(levels)}}multi-group treatment levels{p_end}
{synopt:{cmd:r(reference)}}multi-group reference level{p_end}
{synopt:{cmd:r(verdict)}}overall verdict, {cmd:"PASS"} or {cmd:"FAIL"}{p_end}
{synopt:{cmd:r(warnings)}}panel-labeled machine-readable findings{p_end}
{synopt:{cmd:r(warning_panels)}}panels with findings{p_end}
{synopt:{cmd:r(report)}}report workbook path, when written{p_end}

{p2col 5 30 34 2: Scalars}{p_end}
{synopt:{cmd:r(n_warnings)}}total findings across panels{p_end}
{synopt:{cmd:r(n_panels)}}diagnostic panels run{p_end}
{synopt:{cmd:r(overlapmax)}, {cmd:r(essmin)}, {cmd:r(imbalmax)}}verdict thresholds used{p_end}
{synopt:{cmd:r(K)}}number of treatment groups, if applicable{p_end}
{synopt:{cmd:r(N_requested)}}requested cross-sectional observations{p_end}
{synopt:{cmd:r(N_analysis)}}common panel-analysis observations{p_end}
{synopt:{cmd:r(n_common_excluded)}}observations excluded from all panels{p_end}
{synopt:{cmd:r(n_wt_dropped)}}rows dropped for missing weight or PS{p_end}
{synopt:{cmd:r(N)}}longitudinal diagnostic-sample N{p_end}
{synopt:{cmd:r(N_input)}, {cmd:r(N_complete)}, {cmd:r(n_excluded)}}longitudinal sample ledger{p_end}
{synopt:{cmd:r(n_outside_risk)}}rows outside the producer risk set{p_end}
{synopt:{cmd:r(n_constant_action)}}tte rows scored 0 or 1 without a model{p_end}
{synopt:{cmd:r(n_constant_periods)}}periods with such rows only{p_end}
{synopt:{cmd:r(n_missing_treatment)}, {cmd:r(n_missing_period)}, {cmd:r(n_missing_ps)}, {cmd:r(n_missing_weight)}}longitudinal input missingness ledger{p_end}
{synopt:{cmd:r(longitudinal)}}1 longitudinal, 0 cross-sectional{p_end}
{synopt:{cmd:r(N_periods)}}number of longitudinal periods{p_end}
{synopt:{cmd:r(max_pct_outside)}}maximum period percentage outside overlap{p_end}
{synopt:{cmd:r(mean_wt)}, {cmd:r(sd_wt)}}mean and SD of producer contract weights{p_end}
{synopt:{cmd:r(min_wt)}, {cmd:r(max_wt)}}producer-weight minimum and maximum{p_end}
{synopt:{cmd:r(cv)}}contract-weight coefficient of variation{p_end}
{synopt:{cmd:r(ess)}, {cmd:r(ess_pct)}}overall ESS and percentage{p_end}
{synopt:{cmd:r(min_period_ess_pct)}}minimum period-specific ESS percentage{p_end}
{synopt:{cmd:r(min_period_arm_ess_pct)}}minimum period-by-arm ESS percentage{p_end}
{synopt:{cmd:r(n_single_arm_periods)}, {cmd:r(n_estimable_periods)}}period estimability ledger{p_end}
{synopt:{cmd:r(p1)}, {cmd:r(p5)}, {cmd:r(p50)}, {cmd:r(p95)}, {cmd:r(p99)}}selected contract-weight percentiles{p_end}
{synopt:{cmd:r(n_extreme)}, {cmd:r(pct_extreme)}}contract weights above 10: N and %{p_end}
{synopt:{cmd:r(n_ps_boundary)}}longitudinal PS values exactly 0 or 1{p_end}
{synopt:{cmd:r(n_neg_wt)}}negative contract weights{p_end}
{synopt:{cmd:r(n_nonpositive_wt)}}zero or negative contract weights{p_end}

{p2col 5 30 34 2: Matrices}{p_end}
{synopt:{cmd:r(overlap_by_period)}}period-specific PS overlap table{p_end}
{synopt:{cmd:r(weights_by_period)}}period weight and arm-ESS table{p_end}

{pstd}
Rows of both matrices are named for the period {it:value} they describe
({cmd:p0}, {cmd:p1}, ... for periods 0, 1, ...), in the same order as
{cmd:r(periods)}, so a consumer can address a period by name rather than by
position.

{pstd}
{cmd:r(weight_role)} is {cmd:analysis}, {cmd:treatment}, or {cmd:user-supplied}. {cmd:r(riskvar)} is set
only when the producer supplies a risk-set indicator (msm), and {cmd:r(psexact)} only
when it marks constant-action scores (tte). Rows outside the risk set (msm), or
without a saved score (tte), are excluded by design and counted in
{cmd:r(n_outside_risk)}. Constant-action rows count in {cmd:r(N)} and the weight
results but not in {cmd:r(overlap_by_period)}, {cmd:r(max_pct_outside)}, or
{cmd:r(n_ps_boundary)}. A
nonpositive contract weight is an error, so {cmd:r(n_neg_wt)} and
{cmd:r(n_nonpositive_wt)} are 0 whenever results are posted. {cmd:r(max_pct_outside)} is
missing when no period has both arms. {cmd:r(wvar)} reports {cmd:auto-generated} when the
cross-sectional weight is a temporary variable.

{dlgtab:detect}

{synoptset 30 tabbed}{...}
{p2col 5 30 34 2: Macros}{p_end}
{synopt:{cmd:r(source)}}detection source{p_end}
{synopt:{cmd:r(treatment)}}treatment variable name{p_end}
{synopt:{cmd:r(psvar)}}PS variable, or {cmd:auto-generated}{p_end}
{synopt:{cmd:r(covariates)}}detected/supplied covariate list{p_end}
{synopt:{cmd:r(wvar)}}weight variable, if any{p_end}
{synopt:{cmd:r(estimand)}}target estimand{p_end}
{synopt:{cmd:r(levels)}, {cmd:r(reference)}}multi-group treatment levels/reference{p_end}
{synopt:{cmd:r(id)}, {cmd:r(period)}, {cmd:r(regime)}, {cmd:r(method)}, {cmd:r(contract_version)}}longitudinal metadata, when applicable{p_end}
{synopt:{cmd:r(riskvar)}, {cmd:r(weight_role)}}msm risk set and weight role{p_end}
{synopt:{cmd:r(psexact)}}tte constant-action marker{p_end}
{synopt:{cmd:r(iivwcomponent)}}selected iivw component{p_end}

{p2col 5 30 34 2: Scalars}{p_end}
{synopt:{cmd:r(n_covariates)}}number of covariates{p_end}
{synopt:{cmd:r(psvar_auto)}}1 if the PS is auto-generated{p_end}
{synopt:{cmd:r(multigroup)}}1 for multi-group treatment{p_end}
{synopt:{cmd:r(K)}}number of treatment groups (multi-group){p_end}
{synopt:{cmd:r(longitudinal)}}1 for longitudinal contract state{p_end}
{synopt:{cmd:r(n_estimation)}, {cmd:r(n_excluded)}}estimation-sample ledger{p_end}

{pstd}
{cmd:r(max_smd_raw)}, {cmd:r(max_smd_adj)}, {cmd:r(max_ks_raw)}, and
{cmd:r(max_ks_adj)} are missing when no covariate has a defined value. {cmd:r(n_estimation)}
and {cmd:r(n_excluded)} give the estimation-sample ledger after
{cmd:teffects}/{cmd:logit}/{cmd:probit}/{cmd:mlogit} auto-detection.

{pstd}
{cmd:r(weight_role)} is the role of {cmd:r(wvar)} after msm: {cmd:analysis},
{cmd:treatment}, or {cmd:user-supplied}.


{marker author}{...}
{title:Author}

{pstd}Timothy P Copeland, Karolinska Institutet{p_end}
{pstd}Version 1.9.8, 2026-12-28{p_end}

{pstd}Report bugs and suggestions at{break}
{browse "https://github.com/tpcopeland/Stata-Tools":https://github.com/tpcopeland/Stata-Tools}{p_end}

{pstd}Check GitHub for the most up-to-date release; it may be newer than the version
installed here.{p_end}


{title:References}

{phang}
Austin, P. C. (2009). Balance diagnostics for comparing the distribution of
baseline covariates between treatment groups in propensity-score matched
samples. {it:Statistics in Medicine}, 28(25), 3083-3107. doi:10.1002/sim.3697.

{phang}
Austin, P. C. (2011). An introduction to propensity score methods for reducing
the effects of confounding in observational
studies. {it:Multivariate Behavioral Research}, 46(3),
399-424. doi:10.1080/00273171.2011.568786.

{phang}
Austin, P. C., & Stuart, E. A. (2015). Moving towards best practice when using
inverse probability of treatment weighting (IPTW) using the propensity score
to estimate causal treatment effects in observational
studies. {it:Statistics in Medicine}, 34(28), 3661-3679. doi:10.1002/sim.6607.

{phang}
Crump, R. K., Hotz, V. J., Imbens, G. W., & Mitnik, O. A. (2009). Dealing with
limited overlap in estimation of average treatment effects. {it:Biometrika}, 96(1),
187-199. doi:10.1093/biomet/asn055.

{phang}
Li, F., & Li, F. (2019). Propensity score weighting for causal inference with
multiple treatments. {it:Annals of Applied Statistics}, 13(4),
2389-2415. doi:10.1214/19-aoas1282.

{phang}
McCaffrey, D. F., Griffin, B. A., Almirall, D., Slaughter, M. E., Ramchand,
R., & Burgette, L. F. (2013). A tutorial on propensity score estimation for
multiple treatments using generalized boosted models. {it:Statistics in Medicine},
32(19), 3388-3414. doi:10.1002/sim.5753.

{phang}
Greifer, N. (2026). {it:cobalt: Covariate balance tables and plots}. R package
documentation. {browse "https://ngreifer.github.io/cobalt/":https://ngreifer.github.io/cobalt/}. doi:10.32614/CRAN.package.cobalt.


{title:Also see}

{psee}
{space 2}Help: {manhelp teffects TE}, {manhelp logit R}, {manhelp mlogit R},
{manhelp tebalance TE}, {help tebalance##summarize:tebalance summarize},
{manhelp teoverlap TE}, {helpb psdash_overlap}, {helpb psdash_balance},
{helpb psdash_weights}, {helpb psdash_support}, {helpb psdash_combined},
{helpb psdash_detect}
{p_end}

{hline}
