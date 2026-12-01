## Release status

Version 0.5.2 is a local release candidate. CRAN published version 0.4.8
when checked on December 1, 2026. Submission timing will follow the
maintainers' request to submit later.

## Validation

* The 0.5.2 source tarball passed `R CMD check --no-manual` on macOS with
  R 4.2.3, including all 469 test assertions.
* A public AAPL corporate-actions request returned a parsed dividend event.
* GitHub Actions R CMD check passed on Ubuntu, macOS, and Windows before
  PR #1 merged. The corporate-actions wrapper was added after those checks.

Before submission, run R-devel CRAN preflight with the PDF manual check
and record the results for the exact source tarball.

## Reverse dependency check

The investdatar maintainer tested the supplied okxr 0.5.2 source tarball
in an isolated R library. Mocked network, HTTP, and OKX API failures at all
three okxr call sites preserved cached data, including a failure on the
second page. Successful empty responses followed the existing no-data
paths. The maintainer found no compatibility patch was needed.

The full investdatar check reported 800 passing assertions, one ERROR
from four failures in a Yahoo cache-age test, and one existing static
analysis NOTE. The same four Yahoo assertions failed with okxr 0.5.1.

## Prior PDF manual diagnostic

The 0.5.0 R-devel/TinyTeX preflight reported a first-pass `rerunfilecheck`
warning for `Rd2.out`; its second LaTeX pass reported the file unchanged.
That diagnostic applies to 0.5.0. The 0.5.2 manual check is pending.

## Recent changes

Since CRAN 0.4.8, okxr has added structured `okxr_api_error` conditions,
opt-in retries, cursor pagination, and retention of new API response fields.
Failed requests now raise a condition where older versions warned and
returned `NULL`. The README documents how to handle this migration.

Version 0.5.2 adds opt-in typed empty results for open positions and pending
orders, a historical market-data file listing, a public corporate-actions
query for stock-backed instruments, and compatibility updates
for RPI orders, security-fund records, and USD/USDC spot instruments.
Package checks use mock responses for private trading operations.
