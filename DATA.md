# Data contract (fill pull dates and cross-check values after the first pull)

| Series | Source / ticker | Currency | Frequency | Adjusted? | Pull date | Official cross-check (2 dates) | Limitations |
|---|---|---|---|---|---|---|---|
| S&P 500 ETF | Yahoo SPY | USD | daily -> month-end | Yes | 2026-10-19 (`yahoo_SPY_2026-10-19.csv`) | | |
| Bond ETF | Yahoo BOND | USD | daily -> month-end | Yes | 2026-10-19 (`yahoo_BOND_2026-10-19.csv`) | | Starts Mar 2012 |
| Risk-free | Yahoo SHV (+ FRED DGS3MO check) | USD | daily -> month-end | Yes | 2026-10-19 (`yahoo_SHV_2026-10-19.csv`) | | |
| Bitcoin | Yahoo BTC-USD | USD | daily -> ETF month-end dates | n/a | 2026-10-19 (`yahoo_BTC-USD_2026-10-19.csv`) | | Yahoo history starts Sep 2014; trades 7 days a week |
| Gold (comparison) | Yahoo GLD | USD | daily -> month-end | Yes | 2026-10-19 (`yahoo_GLD_2026-10-19.csv`) | | |
| USD/KZT (KZT view) | National Bank of Kazakhstan official rate, `https://nationalbank.kz/rss/get_rates.cfm?fdate=DD.MM.YYYY` (one request per month-end date) | KZT per 1 USD | month-end dates only (145 requested) | n/a | 2026-10-19 (`nbk_USDKZT_2026-10-19.csv`, 144 rates) + `nbk_USDKZT_manual_2023-07-31.csv` (1 rate, entered 2026-10-19) | Same NBK rates in the QIM course file `nbk_USDKZT_kzt_lab_2026-09-30.csv`: 30.09.2014 = 181.90, 31.03.2020 = 448.01, 31.08.2026 = 464.77 in both | The NBK rate for date D is set the day before (D - 1). The NBK feed returns no items for 28.07-09.08.2023 (the course file has the same gap), so **2023-07-31 = 445.68** comes from the NBK rate as published by mybuh.kz (https://mybuh.kz/news/kursy-valyut-na-31-iyulya-2023-g/), see DECISIONS row 11. Yahoo KZT=X not used. |

Fallback for USD/KZT: if nationalbank.kz cannot be reached, `data/raw/nbk_USDKZT_kzt_lab_2026-09-30.csv`
(source: NBK, saved 30.09.2026 for the QIM course; daily, 2010-01-01 to 2026-09-29) is used and the page shows an offline banner.
That file ends on 2026-09-29, so with the fallback the month-end 2026-09-30 has no rate, and a KZT window that
includes it gives an error. The hand-entered 2023-07-31 rate is used with either file.
