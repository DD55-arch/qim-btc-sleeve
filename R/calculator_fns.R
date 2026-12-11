# R/calculator_fns.R: pure function for the historical calculator (Calculator tab; DECISIONS.md).
# Numbers in, numbers out; built only from core.R functions (growth_index, cagr, vol_annual, max_drawdown,
# var_hist). Not used by the rule; R/core.R is unchanged. Tested in tests/testthat/test_calculator_fns.R.
#
# Money values are the amount times a value per 1 unit of money, so 10x the amount gives 10x every money value
# and the same % values.

# r: monthly returns in the chosen currency; amount: money at the start; months: "YYYY-MM" of each return;
# start_month: month-end before the first return (the start value sits there).
calc_summary <- function(r, amount, months, start_month) {
  check_num(r, "r", min_len = 2)
  if (length(amount) != 1 || !is.numeric(amount) || is.na(amount) || amount <= 0) {
    stop("'amount' must be one positive number.", call. = FALSE)
  }
  if (length(months) != length(r)) stop("'months' must have one month per return.", call. = FALSE)
  n    <- length(r)
  unit <- growth_index(r)                               # value of 1 unit: 1, V_1, ..., V_n
  dd   <- max_drawdown(r, months)
  # Money change in month t = value at the start of month t x r_t; the month with the largest loss in money.
  change <- unit[-(n + 1)] * r
  iw     <- which.min(change)
  var5   <- var_hist(r, 0.05)
  list(
    start_value       = amount,
    end_value         = amount * unit[n + 1],
    gain              = amount * (unit[n + 1] - 1),
    gain_pct          = unit[n + 1] - 1,
    cagr              = cagr(r),
    vol_annual        = vol_annual(r),
    mdd_pct           = dd$max_drawdown,
    mdd_money         = amount * (dd$trough_value - dd$peak_value),
    mdd_peak_month    = if (is.na(dd$peak_date)) start_month else dd$peak_date,
    mdd_trough_month  = if (is.na(dd$trough_date)) start_month else dd$trough_date,
    worst_month_money = amount * change[iw],
    worst_month_pct   = r[iw],
    worst_month_month = months[iw],
    var5_pct          = var5,
    var5_money        = amount * var5,                  # on the start amount
    wealth_date       = c(start_month, months),
    wealth_value      = amount * unit
  )
}
