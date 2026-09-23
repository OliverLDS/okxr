#---- Affiliate: GET Wrappers ----

#' Get affiliate invitee list
#'
#' Retrieve a page of invitees for an authenticated affiliate account. OKX
#' applies the supplied filters and returns a one-based page of results.
#'
#' @param page One-based page number or `NULL` for the first page.
#' @param limit Rows per page, up to 100, or `NULL` for the OKX default.
#' @param period_type Optional trading statistics window. Use `"custom"` with
#'   both `begin` and `end` (Unix milliseconds, up to 90 days apart).
#' @param begin,end Optional custom statistics window bounds, Unix milliseconds.
#' @param uid Optional exact-match invitee UID or comma-separated UIDs (up to 100).
#' @param join_time_begin,join_time_end Optional inclusive relationship start
#'   bounds, Unix milliseconds. Supply both or neither; maximum span is 90 days.
#' @param config Authenticated affiliate API credentials.
#' @param tz Time zone used for timestamp columns.
#' @return A `data.frame` with invitee UID, country, relationship time, KYC
#'   status, and lifetime trading statistics. Additional fields appear in
#'   `extra` as JSON. The `total_page` attribute contains the total number of
#'   pages. Returns `NULL` for an empty page.
#' @export
get_affiliate_invitee_list <- function(page = NULL, limit = NULL, period_type = NULL,
                                       begin = NULL, end = NULL, uid = NULL,
                                       join_time_begin = NULL, join_time_end = NULL,
                                       config, tz = .okx_default_tz) {
  if (xor(is.null(join_time_begin), is.null(join_time_end))) {
    stop("Supply both `join_time_begin` and `join_time_end`.", call. = FALSE)
  }
  if (identical(period_type, "custom") && (is.null(begin) || is.null(end))) {
    stop("Supply both `begin` and `end` for a custom period.", call. = FALSE)
  }
  query_string <- .okx_build_query(
    page = page, limit = limit, periodType = period_type,
    begin = begin, end = end, uid = uid,
    joinTimeBegin = join_time_begin, joinTimeEnd = join_time_end
  )
  .gets$affiliate_invitee_list(query_string = query_string, config = config, tz = tz)
}

#' Get an affiliate invitee's detail
#'
#' Retrieve statistics for an invitee master account, including a selected
#' trading-volume window when `period_type` is supplied.
#'
#' @param uid Invitee master-account UID.
#' @param period_type Optional statistics window: `"last_7d"`, `"last_30d"`,
#'   `"this_month"`, `"last_month"`, `"total"`, `"today"`, or `"this_week"`.
#' @param config Authenticated affiliate API credentials.
#' @param tz Time zone used for timestamp columns.
#' @return A one-row `data.frame` with invitee statistics, including `volPeriod`
#'   when `period_type` is supplied. Other fields appear in `extra` as JSON.
#'   Returns `NULL` if OKX supplies no data.
#' @export
get_affiliate_invitee_detail <- function(uid, period_type = NULL, config, tz = .okx_default_tz) {
  query_string <- .okx_build_query(uid = uid, periodType = period_type)
  .gets$affiliate_invitee_detail(query_string = query_string, config = config, tz = tz)
}
