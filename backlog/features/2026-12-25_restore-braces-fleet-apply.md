---
id: "2026-12-25_restore-braces-fleet-apply"
title: "Apply reviewed brace restoration across eligible volumes"
status: "Completed"
priority: "Medium"
created: "2026-12-25"
last_updated: "2026-12-26"
category: "features"
related_cips: ["000E"]
owner: "Neil Lawrence"
dependencies: ["2026-12-25_restore-braces-fleet-survey"]
tags:
- backlog
- abstracts
- retrospective
- fleet
---

# Task: Apply reviewed brace restoration across eligible volumes

> **Note**: Backlog tasks are DOING the work defined in CIPs (HOW).
> Use `related_cips` to link to CIPs. Don't link directly to requirements (bottom-up pattern).

## Description

Using the survey, decide which volumes proceed, review the divergent posts (defaulting to the `.bib` text after review, as learned on `v65`), then restore volume by volume.

## Acceptance Criteria

- [x] Neil approves the list of volumes to proceed
- [x] Divergent posts are reviewed and each is restored or deliberately left, with the decision recorded
- [x] Each volume is one commit on `gh-pages`, naming the `.bib` and counts per class
- [x] `pmlint posts --check` passes on every changed post
- [x] After each Pages rebuild, spot-checked pages show no LaTeX commands outside maths
- [x] `v247` `cohen24b` and `esposito24a` list environments handled (tracked in the `v65` bug task)

## Implementation Notes

Do not run until the survey has been reviewed. Apply in small batches and check rendered pages after each. Do not stage unrelated files.

## Related

- CIP: 000E
- Bug: `2026-12-25_v65-abstract-brace-stripping` (pilot and findings)

## Progress Updates

### 2026-12-25

Task created with Ready status when CIP-000E was accepted.

Neil chose to apply the automatic restorations first, as one PR per volume
against `gh-pages` for review rather than direct pushes. Opened for the 45
unedited and on-path posts, each run with `--fix` (no `--accept`), with no
LaTeX command or brace left outside math and `check_posts.rb` passing:

- [v54 #4](https://github.com/mlresearch/v54/pull/4): 24 posts (23 unedited, 1 on the path)
- [v58 #2](https://github.com/mlresearch/v58/pull/2): 2 posts
- [v77 #4](https://github.com/mlresearch/v77/pull/4): 10 posts
- [v78 #6](https://github.com/mlresearch/v78/pull/6): 6 posts
- [v91 #3](https://github.com/mlresearch/v91/pull/3): 3 posts

Next: review the 80 divergent posts volume by volume, and `v54` `wang17e`
(blocked on `\underline`).

The five automatic-restoration PRs were merged (`v54` 475cb5a, `v58` cef4ff4,
`v77` 989067b, `v78` b10519e, `v91` a95abb5). Spot-checked `v54` `zhou17a`
live: `$\log_{\sqrt{c}}n$` renders.

Started divergent review with the smallest volume, `v74`. Neil approved
restoring `ksieniewicz17a` to the `.bib` text:
[v74 #5](https://github.com/mlresearch/v74/pull/5). The 2017-10-12 edit had
dropped the broken `\emphrandom subspace`; the `.bib` emphasis is restored
as `<em>`.

`v74` #5 was merged. Next, `v60` `norinder17a`: Neil approved restoring
`20%`. A 2017-06-01 YAML escape had left `20\%` on the live page.
[v60 #2](https://github.com/mlresearch/v60/pull/2).


`v60` #2 was merged. Next, `v77` `cai17a`: Neil approved restoring from the
`.bib` with `\NP` mapped to `NeuralPower`, keeping the useful part of the
2017-12-08 edit and restoring the emphasis and percentages.
[v77 #5](https://github.com/mlresearch/v77/pull/5).

`v77` #5 was merged and checked live: `<em>` and `$68.5%$` render. Next,
`v78` `kalweit17a`: Neil approved restoring the `.bib` emphasis and
`$Q$-learning` after the author's 2017-10-20 edit.
[v78 #7](https://github.com/mlresearch/v78/pull/7).

`v78` #7 was merged and checked live. Next, `v91` `kuleshov18a`: Neil
approved restoring the `.bib` text. The 2018 reconstruction had left a
broken quotation, changed `\mathrm{R}` to `\mathbb{R}`, dropped
`\text{MLR}`, and changed estimator to estimators.
[v91 #4](https://github.com/mlresearch/v91/pull/4).

`v91` #4 was merged. `v71`: Neil chose to leave all five divergent posts
unchanged. The intake `.bib` stores fi/ff/ffi ligatures as control
characters (U+000B, U+000C, U+000E), and the 2017 pipeline published them
that way (`e□ectively`, `□financial`). Neil's 2020-07-31 edits expanded
them to the correct words, which is what the live pages show. Restoring
from the `.bib` would put the control characters back. Left unchanged:
`cao18a`, `ki18a`, `ram18a`, `adelsberg18a`, `miller18a`.

`v54`: Neil chose to leave all eight divergent posts unchanged. In each
case the current text is better than the `.bib`: hand edits added math
delimiters (`li17a`, `tang17b`), `\ln` (`hu17a`) and `\text{poly}`
(`zhang17a`), and the 2026-12-24 hyphen repair rejoined `Kruskal-factor`,
`methods`, `non-convex` and `large-scale`. `wang17e` was blocked on
`\underline`. The converter now maps `\underline{x}` to `<u>x</u>`, and
Neil approved restoring the post:
[v54 #5](https://github.com/mlresearch/v54/pull/5).

`v54` #5 was merged (`620546f`) and checked live: `<u>fa</u>st` and
`$n_{tot}$` render. `v62`: Neil approved restoring seven of the eight
divergent posts to the `.bib` text. The 2017-07-02 edits had dropped
broken markup (`\mathbbR`, `\emph...`) rather than restoring it.
`coletti17a` also restores `$\{Bel_B,\sigma\}$`; the 2017 edit had
substituted parentheses. `bueno17a` stays unchanged: the live page
already shows `MDPIPs`, which is the unwrapped form of `\mbox{MDPIPs}`,
and the restorer still treats leftover `\mbox` as blocked.
[v62 #2](https://github.com/mlresearch/v62/pull/2).

`v62` #2 was merged (`26a8866`). `v70`: Neil approved restoring 28 of the 33
divergent posts to the `.bib` text. Iain Murray's 2017-07-23 formatting
pass had repaired many braces, but the live pages still showed literal
`\%`, `\&` and `~`. Five posts stay unchanged because the current text
is better than the `.bib`: `agarwal17a` (`$T^{0.5}$`), `beygelzimer17a`
and `li17c` (reconstructed math), `shen17b` (broken `\bf` dropped), and
`bolukbasi17a` (`$<1\%$` so MathJax does not treat `%` as a comment).
[v70 #5](https://github.com/mlresearch/v70/pull/5).

`v70` #5 was merged (`64959ee`) and checked live: `futoma17a` shows
`19.4%`, `lyu17a` shows `Cho & Saul`, `arpit17a` shows `vs. real` with a
non-breaking space, and `xu17a` shows `<strong>`. The five left posts
are unchanged, including `agarwal17a` `$T^{0.5}$` and `bolukbasi17a`
`$<1\%$`. `v62` spot-checks: `coletti17a` shows `$\{Bel_B,\sigma\}$` and
`bueno17a` still shows `MDPIPs`.

`v76`: Neil approved restoring 14 of the 19 divergent posts to the `.bib`
text. The 2017-10-13/14 edits had left `<i>`, straight quotes, `--` and
`~`, and four abstracts still used `<br><br>` instead of the `.bib`
paragraph breaks. Five posts stay unchanged: `long17a` (restore would
glue `\]bound`), `bayeh17a` (restore would glue `dimensionand`),
`ménard17a` (current `$\text{kl-UCB}^{++}$` repairs the `.bib`
`kl-UC$\text{B}^{++}$`), `maillard17a` (leftover `\texttt`) and `ok17a`
(leftover `\sf`).
[v76 #5](https://github.com/mlresearch/v76/pull/5).

`v76` #5 was merged (`b23f166`) and checked live: `reeve17a` shows
`<em>reach</em>`, `bshouty17a` shows three paragraphs and `$\{0,1\}$`,
`mourtada17a` shows curly quotes and `<em>specialist</em>`. The five
left posts are unchanged, including `long17a` `$$ \ldots $$ bound`,
`bayeh17a` `teaching dimension and`, and `ménard17a`
`$\text{kl-UCB}^{++}$`. That completes the divergent review of every
eligible volume. Remaining apply-task leftovers are Open Graph
`strip_html` and the `v247` list environments.

### 2026-12-26

Open Graph `strip_html` merged in
[jekyll-theme #2](https://github.com/mlresearch/jekyll-theme/pull/2).
BibTeX exports now convert restored HTML back to LaTeX in
[jekyll-theme #3](https://github.com/mlresearch/jekyll-theme/pull/3).
After Pages rebuilds of the restored volumes, live checks passed:
`v65/blum17a` BibTeX has `\emph{weak dependence}` and plain-text OG;
`v65/chen17a` has `\textsc{Best-Set}`; `v65/cherapanamjeri17a` has
`\textbf{OR-PCA}`; `v65/locatelli17a` and `v65/david17a` have
`itemize`/`enumerate`; `v54/wang17e` has `\underline`; `v70/xu17a` has
`\textbf`; `v76/long17a` has `\textit{standard model}`.
[v247 #14](https://github.com/mlresearch/v247/pull/14) converts the
remaining list environments in `cohen24b` and `esposito24a`.

`v247` #14 was merged (`0318504`) and checked live: `cohen24b` shows
`<em>private counter problem</em>` and a `<ul>`; `esposito24a` shows an
`<ol>`; BibTeX has `\emph`, `\begin{itemize}` and `\begin{enumerate}`;
`og:description` is plain text.

Volumes consume `remote_theme: mlresearch/jekyll-theme` with no branch
pin, so the Open Graph and BibTeX theme changes appear only after a
Pages rebuild. Triggered rebuilds for every volume with a legacy Pages
site after `#3` (`6c77f13`), including live volumes missing from
`proceedings.yaml` (`v349`, `v358`, `v359`). Live scans of the restored
volumes, `v80`, `v202`, `v247` and `v349` find LaTeX in BibTeX
(`v80/mhamdi18a` has `\emph`; `v349/seymour26a` has `\emph`) and
plain-text `og:description`. `v1` deploys through GitHub Actions; a
rebuild on 2026-12-26 failed on the workflow Ruby `3.2.2` pin, and live
`v1/archambeau07a` BibTeX still contains `<em>`.
