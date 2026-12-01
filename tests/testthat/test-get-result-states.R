test_that("position and pending-order GETs distinguish empty success from failure", {
  cfg <- list(api_key = "key", secret_key = "secret", passphrase = "pass")
  response <- mock_okx_response(list())
  old_raw <- getOption("okxr.raw_data")
  on.exit(options(okxr.raw_data = old_raw), add = TRUE)
  options(okxr.raw_data = FALSE)
  testthat::local_mocked_bindings(
    GET = function(url, ...) {
      if (inherits(response, "error")) stop(response)
      response
    },
    .package = "httr"
  )

  endpoints <- list(
    positions = list(get = get_account_positions, spec = okxr:::.api_GET_specs$account_positions),
    pending = list(get = get_trade_orders_pending, spec = okxr:::.api_GET_specs$trade_orders_pending)
  )
  for (endpoint in endpoints) {
    expect_null(endpoint$get(cfg))

    empty <- endpoint$get(cfg, tz = "UTC", empty = "table")
    expect_s3_class(empty, "data.table")
    expect_equal(nrow(empty), 0L)
    expect_identical(names(empty), c(endpoint$spec$parser_schema$okx, "extra"))
    expect_s3_class(empty$cTime, "POSIXct")
    expect_type(empty$instId, "character")
    expect_type(empty$extra, "character")
    expect_identical(names(attr(empty, "var_labels")), names(empty))

    options(okxr.raw_data = TRUE)
    expect_identical(endpoint$get(cfg, empty = "table"), list())
    options(okxr.raw_data = FALSE)

    response <- mock_okx_response(list(list(
      cTime = "1000", instId = "BTC-USDT-SWAP", ordId = "123",
      posId = "456", pos = "2", state = "live"
    )))
    populated <- endpoint$get(cfg, tz = "UTC", empty = "table")
    expect_equal(nrow(populated), 1L)
    expect_equal(populated$instId, "BTC-USDT-SWAP")
    expect_equal(as.numeric(populated$cTime), 1)

    response <- mock_http_response(
      status_code = 503L,
      body = list(code = "50000", msg = "unavailable", data = list()),
      headers = list(`x-request-id` = "request-1")
    )
    http_error <- expect_error(endpoint$get(cfg, empty = "table"), class = "okxr_api_error")
    expect_equal(http_error$status_code, 503L)
    expect_equal(http_error$okx_code, "50000")
    expect_equal(http_error$endpoint, endpoint$spec$okx_path)
    expect_equal(http_error$request_id, "request-1")

    response <- mock_okx_response(list(), code = "51000", msg = "bad request")
    api_error <- expect_error(endpoint$get(cfg, empty = "table"), class = "okxr_api_error")
    expect_equal(api_error$status_code, 200L)
    expect_equal(api_error$okx_code, "51000")
    expect_equal(api_error$okx_msg, "bad request")
    expect_equal(api_error$endpoint, endpoint$spec$okx_path)

    response <- simpleError("network unavailable")
    network_error <- expect_error(endpoint$get(cfg, empty = "table"), class = "okxr_api_error")
    expect_equal(network_error$error_type, "network")
    expect_equal(network_error$endpoint, endpoint$spec$okx_path)

    response <- NULL
    no_response <- expect_error(endpoint$get(cfg, empty = "table"), class = "okxr_api_error")
    expect_equal(no_response$error_type, "network")
    expect_match(no_response$okx_msg, "no response")

    response <- mock_okx_response(list())
  }
})

test_that("GET parsing rejects missing responses and missing data fields", {
  spec <- okxr:::.api_GET_specs$account_positions
  parser <- okxr:::.make_parser(spec$parser_schema, mode = spec$parser_mode, endpoint = spec$okx_path)
  missing_response <- expect_error(parser(NULL, tz = "UTC"), class = "okxr_api_error")
  expect_equal(missing_response$error_type, "parsing")
  missing_data <- expect_error(
    parser(mock_http_response(body = list(code = "0", msg = "")), tz = "UTC", empty = "table"),
    class = "okxr_api_error"
  )
  expect_equal(missing_data$error_type, "parsing")
  expect_equal(missing_data$endpoint, spec$okx_path)
  expect_error(parser(mock_okx_response(list()), tz = "UTC", empty = "unknown"), "arg")
})

test_that("empty table construction follows schema types in all parser modes", {
  schema <- data.frame(
    okx = c("ts", "count", "price", "flag", "label"),
    formal = c("Time", "Count", "Price", "Flag", "Label"),
    type = c("time", "integer", "numeric", "logical", "string")
  )
  for (mode in c("named", "positional")) {
    parser <- okxr:::.make_parser(schema, mode = mode)
    result <- parser(mock_okx_response(list()), tz = "UTC", empty = "table")$data_dt
    expect_equal(nrow(result), 0L)
    expect_s3_class(result$ts, "POSIXct")
    expect_type(result$count, "integer")
    expect_type(result$price, "double")
    expect_type(result$flag, "logical")
    expect_type(result$label, "character")
    expect_equal("extra" %in% names(result), mode == "named")
  }
})

test_that("order submission preserves client ID and exposes per-order acceptance", {
  cfg <- list(api_key = "key", secret_key = "secret", passphrase = "pass")
  captured <- new.env(parent = emptyenv())
  captured$body <- NULL
  response <- mock_okx_response(list(list(
    ts = "1000", ordId = "3556007031710728192", clOrdId = "strategy-1",
    sCode = "0", sMsg = "", subCode = ""
  )))
  testthat::local_mocked_bindings(
    POST = function(url, ..., body, encode) {
      captured$body <- jsonlite::fromJSON(as.character(body))
      response
    },
    .package = "httr"
  )

  submit <- function() post_trade_order(
    inst_id = "BTC-USDT-SWAP", td_mode = "cross", side = "buy",
    ord_type = "limit", sz = "1", px = "100", cl_ord_id = "strategy-1",
    config = cfg
  )
  accepted <- submit()
  expect_identical(captured$body$clOrdId, "strategy-1")
  expect_identical(accepted$clOrdId, "strategy-1")
  expect_identical(accepted$ordId, "3556007031710728192")
  expect_identical(accepted$sCode, "0")
  expect_identical(accepted$sMsg, "")
  expect_false("state" %in% names(accepted))

  response <- mock_okx_response(list(list(
    ts = "1000", ordId = "", clOrdId = "strategy-1",
    sCode = "51000", sMsg = "Order rejected", subCode = ""
  )))
  rejected <- submit()
  expect_identical(rejected$ordId, "")
  expect_identical(rejected$sCode, "51000")
  expect_identical(rejected$sMsg, "Order rejected")
})
