test_that(".make_parser parses named responses with types and labels", {
  schema <- data.frame(
    okx = c("ts", "px", "count", "flag", "name"),
    formal = c("Timestamp", "Price", "Count", "Flag", "Name"),
    type = c("time", "numeric", "integer", "logical", "string"),
    stringsAsFactors = FALSE
  )
  parser <- okxr:::.make_parser(schema, mode = "named")
  res <- mock_okx_response(list(list(
    ts = "1000",
    px = "12.5",
    count = "2",
    flag = "true",
    name = "BTC"
  )))

  parsed <- parser(res, tz = "UTC")
  expect_s3_class(parsed$data_dt, "data.table")
  expect_equal(parsed$data_dt$px, 12.5)
  expect_equal(parsed$data_dt$count, 2L)
  expect_true(parsed$data_dt$flag)
  expect_equal(parsed$data_dt$name, "BTC")
  expect_equal(as.numeric(parsed$data_dt$ts), 1)
  expect_equal(attr(parsed$data_dt, "var_labels")[["px"]], "Price")
})

test_that(".make_parser parses positional responses", {
  schema <- data.frame(
    okx = c("ts", "o", "c"),
    formal = c("Timestamp", "Open", "Close"),
    type = c("time", "numeric", "numeric"),
    stringsAsFactors = FALSE
  )
  parser <- okxr:::.make_parser(schema, mode = "positional")
  res <- mock_okx_response(list(list("1000", "1.2", "1.4")))

  parsed <- parser(res, tz = "UTC")
  expect_equal(parsed$data_dt$o, 1.2)
  expect_equal(parsed$data_dt$c, 1.4)
})

test_that(".make_parser handles API failures, empty data, and list-valued fields", {
  schema <- data.frame(
    okx = "asks",
    formal = "Ask levels",
    type = "string",
    stringsAsFactors = FALSE
  )
  parser <- okxr:::.make_parser(schema, mode = "named")

  error <- expect_error(
    parser(mock_okx_response(list(), code = "51000", msg = "bad", headers = list(`x-request-id` = "req-1")), tz = "UTC"),
    class = "okxr_api_error"
  )
  expect_equal(error$okx_code, "51000")
  expect_equal(error$okx_msg, "bad")
  expect_equal(error$request_id, "req-1")
  expect_null(parser(mock_okx_response(list()), tz = "UTC"))

  parsed <- parser(mock_okx_response(list(list(asks = list(list("1", "2"))))), tz = "UTC")
  decoded <- jsonlite::fromJSON(parsed$data_dt$asks)
  expect_equal(dim(decoded), c(1L, 2L))
  expect_equal(as.vector(decoded), c("1", "2"))
})

test_that(".make_parser raises a structured error for malformed responses", {
  schema <- data.frame(
    okx = "px",
    formal = "Price",
    type = "numeric",
    stringsAsFactors = FALSE
  )
  parser <- okxr:::.make_parser(schema, mode = "named")

  error <- expect_error(parser(mock_text_response("{not-json"), tz = "UTC"), class = "okxr_api_error")
  expect_equal(error$error_type, "parsing")
  expect_match(error$okx_msg, "Response parsing failed")
})

test_that(".make_parser keeps missing fields as typed missing values", {
  schema <- data.frame(
    okx = c("px", "count", "name"),
    formal = c("Price", "Count", "Name"),
    type = c("numeric", "integer", "string"),
    stringsAsFactors = FALSE
  )
  parser <- okxr:::.make_parser(schema, mode = "named")

  parsed <- parser(mock_okx_response(list(list(px = "12.5"))), tz = "UTC")

  expect_equal(parsed$data_dt$px, 12.5)
  expect_true(is.na(parsed$data_dt$count))
  expect_true(is.na(parsed$data_dt$name))
})

test_that(".make_parser retains unknown named fields in extra", {
  schema <- data.frame(okx = "px", formal = "Price", type = "numeric", stringsAsFactors = FALSE)
  parser <- okxr:::.make_parser(schema, mode = "named")
  parsed <- parser(mock_okx_response(list(list(px = "12.5", futureField = "kept"))), tz = "UTC")

  expect_equal(parsed$data_dt$px, 12.5)
  expect_match(parsed$data_dt$extra, "futureField")
  expect_equal(attr(parsed$data_dt, "var_labels")[["extra"]], "Unrecognised OKX response fields (JSON)")
})

test_that("current instrument and fee schemas retain RPI fields", {
  expect_true(all(c("rpi", "rpiMinLevel", "rpiMinPxBand", "preMktSwTime") %in% okxr:::.instrument_schema$okx))
  expect_true("rpiMaker" %in% okxr:::.api_GET_specs$account_trade_fee$parser_schema$okx)
})

test_that("security fund keeps modern record types and signed transfers", {
  response <- mock_text_response(paste0(
    '{"code":"0","msg":"","data":[{"total":"1000","instFamily":"BTC-USD",',
    '"instType":"SWAP","details":[',
    '{"type":"liquidation_balance_deposit","amt":"20","ccy":"BTC","ts":"1796083200000"},',
    '{"type":"bankruptcy_loss","amt":"-5","ccy":"BTC","ts":"1796083200000"},',
    '{"type":"rebalance","amt":"-12.5","balance":"1000","ccy":"BTC","ts":"1796083200000"}',
    ']}]}'
  ))
  spec <- okxr:::.api_GET_specs$public_insurance_fund
  parser <- okxr:::.make_parser(spec$parser_schema, mode = spec$parser_mode)
  result <- parser(response, tz = "UTC")$data_dt
  records <- jsonlite::fromJSON(result$details[[1]])

  expect_identical(result$total, 1000)
  expect_identical(records$type, c("liquidation_balance_deposit", "bankruptcy_loss", "rebalance"))
  expect_identical(records$amt[records$type == "rebalance"], "-12.5")
  expect_false(any(c("maxBal", "maxBalTs", "decRate", "adlType") %in% names(records)))
})

test_that("Delta hedge arrays and Affiliate page metadata survive parsing", {
  delta <- okxr:::.make_parser(
    okxr:::.api_GET_specs$public_delta_hedge_currencies$parser_schema,
    mode = "named"
  )
  parsed <- delta(mock_okx_response(list(list(ccy = "ETH", hedgeCcy = list("BETH", "ETH2")))), tz = "UTC")
  expect_equal(jsonlite::fromJSON(parsed$data_dt$hedgeCcy), c("BETH", "ETH2"))

  affiliate <- okxr:::.make_parser(
    okxr:::.api_GET_specs$affiliate_invitee_list$parser_schema,
    mode = "named"
  )
  response <- mock_http_response(body = list(
    code = "0", msg = "", totalPage = "5",
    data = list(list(uid = "123", joinTime = "1000", futureField = "kept"))
  ))
  result <- affiliate(response, tz = "UTC")$data_dt
  expect_equal(result$uid, "123")
  expect_equal(attr(result, "total_page"), 5L)
  expect_match(result$extra, "futureField")

  instruments <- okxr:::.make_parser(okxr:::.instrument_schema, mode = "named")
  instrument <- instruments(
    mock_okx_response(list(list(instId = "BTC-USDC", tradeQuoteCcyList = list("USD", "USDC")))),
    tz = "UTC"
  )$data_dt
  expect_equal(jsonlite::fromJSON(instrument$tradeQuoteCcyList), c("USD", "USDC"))
})

test_that("historical market data preserves nested file metadata", {
  spec <- okxr:::.api_GET_specs$public_historical_market_data
  expect_identical(spec$okx_path, "/api/v5/public/market-data-history")
  expect_false(spec$auth)
  parser <- okxr:::.make_parser(spec$parser_schema, mode = spec$parser_mode)
  file <- list(dateTs = "1756656000000", filename = "BTC-USDT.zip",
               sizeMB = "10.82", url = "https://static.okx.com/BTC-USDT.zip")
  group <- list(dateRangeStart = "1756569600000", dateRangeEnd = "1756656000000",
                groupDetails = list(file), groupSizeMB = "10.82", instFamily = "BTC-USDT",
                instId = "", instType = "SWAP")
  result <- parser(mock_okx_response(list(list(dateAggrType = "daily",
                                               details = list(group), totalSizeMB = "10.82",
                                               ts = "1756882260390"))), tz = "UTC")$data_dt
  expect_equal(result$totalSizeMB, 10.82)
  expect_s3_class(result$ts, "POSIXct")
  expect_equal(jsonlite::fromJSON(result$details)$groupDetails[[1]]$url, file$url)

  empty <- parser(mock_okx_response(list(list(dateAggrType = "monthly", details = list(),
                                             totalSizeMB = "0", ts = "1756889595507"))), tz = "UTC")$data_dt
  expect_equal(empty$totalSizeMB, 0)
  expect_length(jsonlite::fromJSON(empty$details), 0)
})
