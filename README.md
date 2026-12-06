# Rubric Calibration

Offline audit for double-marking a batch of work. Compare each criterion independently so differences on one dimension don't disappear into total scores.

```sh
perl rubric.pl examples/calibration.json
perl rubric.pl --gate examples/calibration.json
prove -v t/cli.t
```

The synthetic demo finds four Evidence disagreements requiring adjudication and a missing Clarity score. In the baseline, the average signed Evidence difference is 0 even though the average absolute difference is 2: the markers disagree, but neither scored consistently higher. The follow-up signed difference rises to +2. That is a signal for discussion, not proof of marker bias; the synthetic works differ between rounds.

## Input contract

- `markers` is an ordered pair. Deltas are second marker minus first marker.
- `rounds` lists round identifiers in chronological order. Round names do not need to sort chronologically.
- `criteria` maps identifiers to integer `max` and a positive `threshold` in rubric points.
- `work` declares expected work IDs and round IDs, including work with no score yet.
- `scores` contains objects with `work`, `marker`, `criterion`, and integer `score` (0 through that criterion's maximum). Every work item is expected to be scored on all criteria by both markers.
- Identifiers use letters, digits, underscores, or hyphens. Unknown identifiers and duplicate score entries are errors, not silently collapsed.

## Reading the report

- **Missing:** one or both scores are absent. Incomplete pairs never enter the denominator.
- **Adjudicate:** a completed pair differs by at least its criterion's threshold.
- **Mean signed delta** measures direction. **Mean absolute delta** measures typical disagreement, regardless of direction. Reported in rubric points, not percentages.
- **Drift** compares the signed means of the first and last rounds that have completed pairs. No completed pairs means a null mean; fewer than two populated rounds means null drift. Always compare sample sizes and work mix before drawing conclusions.

JSON output is deterministic. Default exit code is 0 even when findings are present. `--gate` returns 1 for missing or adjudication findings; malformed input returns 2. Requires Perl with core modules. No network, uploads, or third-party services. Use pseudonymous IDs and keep real marking data out of version control.

MIT licensed.
