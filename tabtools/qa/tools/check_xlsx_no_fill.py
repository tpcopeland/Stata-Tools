#!/usr/bin/env python3
# 2026-12-14 | Timothy P Copeland, Karolinska Institutet
"""Run the Excel checker with --cell-no-fill rejecting all visible fill types."""
import check_xlsx


def check_cell_no_fill(ws, ref):
    # The shared checker tests only solid shading. A pattern or gradient
    # also violates tabtools' unshaded-header contract. An inactive color
    # with no pattern has fill_type=None and is still unshaded.
    kind = getattr(ws[ref].fill, "fill_type", None)
    return check_xlsx.CheckResult(
        name=f"Cell {ref} has no fill",
        passed=not kind,
        message=f"unexpected {kind} fill" if kind else "no fill",
    )


if __name__ == "__main__":
    # Limit the override to this CLI process. RGB checks retain the
    # original solid-only semantics of the vendored checker.
    check_xlsx.check_cell_no_fill = check_cell_no_fill
    check_xlsx.main()
