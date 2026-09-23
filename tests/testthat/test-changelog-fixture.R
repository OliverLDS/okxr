test_that("the reviewed OKX changelog fixture remains covered", {
  fixture <- jsonlite::fromJSON(testthat::test_path("fixtures", "okx-changelog-2026-07.json"), simplifyVector = FALSE)
  changes <- stats::setNames(fixture$changes, vapply(fixture$changes, `[[`, character(1), "identifier"))

  rpi_fields <- changes[["rpi-migration"]]$required_fields
  expect_true(all(rpi_fields[rpi_fields != "rpiMaker"] %in% okxr:::.instrument_schema$okx))
  expect_true("rpiMaker" %in% okxr:::.api_GET_specs$account_trade_fee$parser_schema$okx)
  expect_true(all(vapply(changes[["glp-performance"]]$required_endpoints, function(name) !is.null(okxr:::.api_GET_specs[[name]]), logical(1))))
  expect_true(all(changes[["pre-market-xperp"]]$required_fields %in% okxr:::.instrument_schema$okx))
})

test_that("post-July OKX REST changes are mapped to package specs", {
  fixture <- jsonlite::fromJSON(testthat::test_path("fixtures", "okx-changelog-2026-09.json"), simplifyVector = FALSE)
  expect_equal(fixture$latest_dated_entry, "2026-09-15")
  expect_equal(length(fixture$changes), 8L)
  for (change in fixture$changes) {
    endpoints <- if (is.null(change$required_endpoints)) character() else unlist(change$required_endpoints)
    for (endpoint in endpoints) {
      spec <- okxr:::.api_GET_specs[[endpoint]]
      if (is.null(spec)) spec <- okxr:::.api_POST_specs[[endpoint]]
      expect_false(is.null(spec), info = endpoint)
    }
  }
  expect_true("tradeQuoteCcyList" %in% okxr:::.instrument_schema$okx)
})
