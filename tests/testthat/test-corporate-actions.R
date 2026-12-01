test_that("corporate actions GET sends unsigned filters and preserves event details", {
  requests <- character()
  response <- mock_okx_response(list(
    list(
      caEventId = "event-2", eventVersion = 2L, underlying = "AAPL",
      bbGlobalId = "example-id", exchange = "XNAS", actionType = "CASH_DIVIDEND",
      caClass = "DIVIDEND", dividendSize = "MEDIUM",
      cashDividend = list(gross = "0.25", net = "0.2125", ccy = "USD"),
      status = "UPCOMING", cutoverTime = "1796083200000",
      instruments = list(list(instId = "AAPL-USDT-SWAP", state = "live"))
    ),
    list(
      caEventId = "event-1", eventVersion = 1L, underlying = "AAPL",
      actionType = "STOCK_SPLIT", caClass = "SPLIT", ratioFrom = "1", ratioTo = "4",
      status = "COMPLETED", newField = "preserved"
    )
  ))
  testthat::local_mocked_bindings(
    GET = function(url, ...) {
      requests <<- c(requests, url)
      expect_length(list(...), 1L)
      response
    },
    .package = "httr"
  )
  cfg <- list(base_url = "https://example.test")
  path <- "https://example.test/api/v5/public/corporate-actions"

  events <- get_public_corporate_actions(ticker = "AAPL", after = "event/3", limit = 2, config = cfg, tz = "UTC")
  expect_identical(requests, paste0(path, "?ticker=AAPL&after=event%2F3&limit=2"))
  expect_s3_class(events, "data.table")
  expect_identical(events$caEventId, c("event-2", "event-1"))
  expect_identical(events$eventVersion, c(2L, 1L))
  expect_s3_class(events$cutoverTime, "POSIXct")
  expect_equal(as.numeric(events$cutoverTime[1L]), 1796083200)
  expect_identical(jsonlite::fromJSON(events$cashDividend[1L])$net, "0.2125")
  expect_identical(jsonlite::fromJSON(events$instruments[1L])$instId, "AAPL-USDT-SWAP")
  expect_true(is.na(events$cashDividend[2L]))
  expect_identical(events$ratioTo[2L], "4")
  expect_identical(jsonlite::fromJSON(events$extra[2L])$newField, "preserved")

  response <- mock_okx_response(list())
  expect_null(get_public_corporate_actions(inst_id = "AAPL-USDT-SWAP", before = "event-1", config = cfg))
  expect_null(get_public_corporate_actions(config = cfg))
  expect_identical(requests[-1L], c(paste0(path, "?instId=AAPL-USDT-SWAP&before=event-1"), path))

  expect_error(
    get_public_corporate_actions(ticker = "AAPL", inst_id = "AAPL-USDT-SWAP", config = cfg),
    "Supply at most one"
  )
  expect_length(requests, 3L)
})

test_that("corporate actions handle the deployed event envelope and raw mode", {
  page <- list(
    dataStatus = "SUCCESS", dataAsOf = "2026-12-01T15:56:39.242Z",
    nextAfter = "cursor-1",
    events = list(list(
      caEventId = "event-1", underlying = "AAPL", actionType = "CASH_DIVIDEND",
      status = "SCHEDULED", cashDividend = "USD 0.27 / share",
      plannedCutoverAt = "2026-11-12T01:00:00Z"
    ))
  )
  testthat::local_mocked_bindings(
    GET = function(...) mock_okx_response(list(page)),
    .package = "httr"
  )
  old_options <- options(okxr.raw_data = FALSE)
  on.exit(options(old_options), add = TRUE)

  events <- get_public_corporate_actions(ticker = "AAPL", tz = "Asia/Hong_Kong")
  expect_identical(events$caEventId, "event-1")
  expect_identical(events$cashDividend, "USD 0.27 / share")
  expect_equal(format(events$cutoverTime, "%Y-%m-%d %H:%M:%S"), "2026-11-12 09:00:00")
  expect_identical(attr(events, "okx_page")$nextAfter, "cursor-1")
  expect_identical(attr(events, "okx_page")$dataStatus, "SUCCESS")

  options(okxr.raw_data = TRUE)
  expect_identical(get_public_corporate_actions(), list(page))
  page$events <- list()
  expect_identical(get_public_corporate_actions(), list(page))
  options(okxr.raw_data = FALSE)
  expect_null(get_public_corporate_actions())
})
