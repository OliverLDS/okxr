## Release status

Version 0.5.1 is a GitHub release, not a CRAN submission. CRAN published
version 0.4.8 when checked on September 24, 2026. Update these notes and run
remote CRAN preflight for the exact source tarball before any future CRAN
submission.

## Local checks for 0.5.1

* `devtools::document()` and `devtools::test()`: 318 passed, 0 failures,
  0 warnings, 0 skipped.
* `R CMD build .`: built `okxr_0.5.1.tar.gz` successfully.
* `LC_ALL=C R CMD check okxr_0.5.1.tar.gz --no-manual`: Status OK on local
  macOS with R 4.2.3.

These are local checks only. No R-devel or PDF-manual preflight has been run
for 0.5.1.

## Prior PDF manual diagnostic

The 0.5.0 R-devel/TinyTeX preflight reported a first-pass `rerunfilecheck`
warning for `Rd2.out`; its second LaTeX pass reported the file unchanged.
That diagnostic does not establish the 0.5.1 manual status.

## Recent changes

Version 0.5.1 adds compatibility for the September 2026 OKX USD spot pair
migration, Delta hedge currency lookup, Affiliate invitee queries, and current
RPI rules. The README and NEWS describe the changed API behavior. Examples and
tests do not require live credentials or perform account side effects.
