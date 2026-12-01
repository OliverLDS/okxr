#' Build a typed OKX JSON response parser (named or positional) to data.table
#'
#' Constructs and returns a parser function that converts an OKX REST API JSON
#' response into a typed \code{data.table}, using a provided field schema and a
#' parsing \code{mode}. Supports both key-based (\code{"named"}) and index-based
#' (\code{"positional"}) endpoints. For \code{"named"} endpoints returning a
#' single object, the parser wraps it as a one-row table.
#'
#' @param schema A \code{data.frame} with \code{okx}, \code{formal}, and
#'   \code{type} columns. Supported types are time, numeric, integer, string,
#'   and logical.
#' @param mode Parser mode: \code{"named"}, \code{"positional"}, or
#'   \code{"vector"}.
#' @param endpoint Character endpoint path recorded on API error conditions.
#' @param transform_data Optional function returning response rows and metadata
#'   as list elements `rows` and `metadata`. Raw data is preserved.
#'
#' @return A function with signature \code{function(res, tz)} where:
#'   \describe{
#'     \item{\code{res}}{An \code{httr::response}. The body must decode to a list
#'       with \code{$code}, \code{$msg}, and \code{$data}.}
#'     \item{\code{tz}}{Time zone for \code{"time"} fields. Millisecond values
#'       are converted with \code{as.POSIXct()}.}
#'   }
#'   The returned parser yields a \code{data.table} with column names from
#'   \code{schema$okx}, plus an \code{extra} JSON column for unrecognised named
#'   response fields, and attaches variable labels as
#'   \code{attr(DT, "var_labels")} (a named character vector \code{formal} by \code{okx}).
#'   If the response includes \code{totalPage}, the \code{total_page}
#'   attribute contains that page count as an integer.
#'   Returns \code{NULL} if \code{$data} is empty by default, or a schema-typed
#'   zero-row table when \code{empty = "table"}. API and parsing failures
#'   raise an \code{okxr_api_error} condition.
#'
#' @details
#' \itemize{
#'   \item \strong{Typing}: Columns are preallocated per \code{schema$type}. Time fields
#'   are interpreted as UNIX \emph{milliseconds}.
#'   \item \strong{Modes}:
#'     \itemize{
#'       \item \code{"named"} - fields accessed via \code{okx} keys; a single object
#'         in \code{$data} is wrapped to one row.
#'       \item \code{"positional"} - fields accessed by index order of \code{schema}.
#'       \item \code{"vector"} - scalar or vector payloads returned in one column.
#'     }
#'   \item \strong{Attributes}: \code{attr(DT, "var_labels")} maps \code{okx} to \code{formal}.
#' }
#'
#' @section Errors:
#' If \code{parsed$code != "0"}, an \code{okxr_api_error} condition preserves
#' the HTTP status, OKX code and message, endpoint, and request ID.
#' @importFrom httr content
#' @importFrom data.table as.data.table
#' @keywords internal
.make_parser <- function(schema, mode = c("named", "positional", "vector"),
                         endpoint = NA_character_, transform_data = NULL) {
  mode <- match.arg(mode)

  function(res, tz, empty = c("null", "table")) {
    empty <- match.arg(empty)
    if (is.null(res)) {
      .okx_abort_api_error(
        endpoint = endpoint,
        okx_msg = "Response parsing failed: no HTTP response.",
        error_type = "parsing"
      )
    }

    parsed <- tryCatch(httr::content(res, as = "parsed", type = "application/json"), error = identity)
    if (inherits(parsed, "error")) {
      .okx_abort_api_error(
        endpoint = endpoint,
        status_code = httr::status_code(res),
        okx_msg = paste0("Response parsing failed: ", conditionMessage(parsed)),
        request_id = .okx_response_header(res, c("x-request-id", "request-id")),
        error_type = "parsing",
        parent = parsed
      )
    }

    if (!is.list(parsed) || is.null(parsed$code)) {
      .okx_abort_api_error(
        endpoint = endpoint,
        status_code = httr::status_code(res),
        okx_msg = "Response parsing failed: missing OKX response code.",
        request_id = .okx_response_header(res, c("x-request-id", "request-id")),
        error_type = "parsing"
      )
    }

    if (!identical(as.character(parsed$code), "0")) {
      .okx_abort_api_error(
        endpoint = endpoint,
        status_code = httr::status_code(res),
        okx_code = as.character(parsed$code),
        okx_msg = parsed$msg %||% "unknown OKX API error",
        request_id = .okx_response_header(res, c("x-request-id", "request-id"))
      )
    }

    if (is.null(parsed$data)) {
      .okx_abort_api_error(
        endpoint = endpoint,
        status_code = httr::status_code(res),
        okx_msg = "Response parsing failed: missing OKX data field.",
        request_id = .okx_response_header(res, c("x-request-id", "request-id")),
        error_type = "parsing"
      )
    }

    data_list <- parsed$data
    metadata <- NULL
    if (!is.null(transform_data)) {
      transformed <- transform_data(data_list)
      data_list <- transformed$rows
      metadata <- transformed$metadata
    }
    if (length(data_list) == 0L) {
      if (empty == "null") {
        if (length(parsed$data) == 0L) return(NULL)
        return(list(data_raw = parsed$data, data_dt = NULL))
      }
      cols <- lapply(schema$type, function(type) {
        switch(type,
          time = as.POSIXct(numeric(), origin = "1970-01-01", tz = tz),
          numeric = numeric(),
          integer = integer(),
          logical = logical(),
          string = character()
        )
      })
      names(cols) <- schema$okx
      if (mode == "named") cols$extra <- character()
      DT <- data.table::as.data.table(cols)
      if (!is.null(parsed$totalPage)) {
        attr(DT, "total_page") <- suppressWarnings(as.integer(parsed$totalPage))
      }
      labels <- stats::setNames(schema$formal, schema$okx)
      if (mode == "named") labels <- c(labels, extra = "Unrecognised OKX response fields (JSON)")
      attr(DT, "var_labels") <- labels
      if (!is.null(metadata)) attr(DT, "okx_page") <- metadata
      return(list(data_raw = parsed$data, data_dt = DT))
    }

    if (mode == "vector") {
      okx_key <- schema$okx[[1]]
      formal_name <- schema$formal[[1]]
      values <- unlist(data_list, use.names = FALSE)
      DT <- data.table::as.data.table(stats::setNames(list(as.character(values)), okx_key))
      attr(DT, "var_labels") <- stats::setNames(formal_name, okx_key)
      if (!is.null(metadata)) attr(DT, "okx_page") <- metadata
      return(list(data_raw = if (is.null(transform_data)) data_list else parsed$data, data_dt = DT))
    }

    # If it's a named single-entry, wrap in a list
    if (mode == "named" && is.list(data_list) && !is.list(data_list[[1]])) {
      data_list <- list(data_list)
    }

    okx_keys  <- schema$okx
    col_names <- schema$formal
    col_types <- schema$type

    .extract_column <- function(index) {
      raw_vals <- lapply(
        data_list,
        function(entry) {
          if (mode == "named") entry[[okx_keys[[index]]]] else entry[[index]]
        }
      )

      type <- col_types[[index]]
      switch(
        type,
        time = {
          seconds <- vapply(
            raw_vals,
            function(raw_val) {
              if (is.null(raw_val)) {
                return(NA_real_)
              }
              suppressWarnings(as.numeric(raw_val) / 1000)
            },
            numeric(1)
          )
          as.POSIXct(seconds, origin = "1970-01-01", tz = tz)
        },
        numeric = vapply(
          raw_vals,
          function(raw_val) {
            if (is.null(raw_val)) NA_real_ else suppressWarnings(as.numeric(raw_val))
          },
          numeric(1)
        ),
        integer = vapply(
          raw_vals,
          function(raw_val) {
            if (is.null(raw_val)) NA_integer_ else suppressWarnings(as.integer(raw_val))
          },
          integer(1)
        ),
        string = vapply(
          raw_vals,
          function(raw_val) {
            if (is.null(raw_val)) {
              return(NA_character_)
            }

            if (is.list(raw_val)) {
              return(as.character(jsonlite::toJSON(raw_val, auto_unbox = TRUE)))
            }

            if (length(raw_val) != 1L) {
              return(as.character(jsonlite::toJSON(raw_val, auto_unbox = FALSE)))
            }

            as.character(raw_val)
          },
          character(1)
        ),
        logical = vapply(
          raw_vals,
          function(raw_val) {
            if (is.null(raw_val)) {
              return(NA)
            }

            if (is.logical(raw_val)) {
              return(raw_val)
            }

            raw_text <- toupper(as.character(raw_val))
            if (identical(raw_text, "TRUE")) return(TRUE)
            if (identical(raw_text, "FALSE")) return(FALSE)
            NA
          },
          logical(1)
        ),
        raw_vals
      )
    }

    cols <- stats::setNames(lapply(seq_along(okx_keys), .extract_column), okx_keys)
    if (mode == "named") {
      cols$extra <- vapply(
        data_list,
        function(entry) {
          unknown <- entry[setdiff(names(entry), okx_keys)]
          if (length(unknown) == 0L) return(NA_character_)
          as.character(jsonlite::toJSON(unknown, auto_unbox = TRUE, null = "null"))
        },
        character(1)
      )
    }
    DT <- data.table::as.data.table(cols)

    if (!is.null(parsed$totalPage)) {
      attr(DT, "total_page") <- suppressWarnings(as.integer(parsed$totalPage))
    }

    labels <- stats::setNames(col_names, okx_keys)
    if (mode == "named") labels <- c(labels, extra = "Unrecognised OKX response fields (JSON)")
    attr(DT, "var_labels") <- labels
    if (!is.null(metadata)) attr(DT, "okx_page") <- metadata
    list(
      data_raw = if (is.null(transform_data)) data_list else parsed$data,
      data_dt = DT
    )
  }
}
