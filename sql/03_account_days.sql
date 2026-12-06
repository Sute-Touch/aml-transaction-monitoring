-- 03: потоки, счёт-день-валюта и нагрузка счёта
-- flows: две строки на транзакцию (вход и выход), суммы в валюте операции.

CREATE OR REPLACE TABLE flows AS
SELECT "Timestamp" AS ts, CAST("Timestamp" AS DATE) AS d,
       "To Bank" AS bank, Account_1 AS acc, "Receiving Currency" AS cur,
       'in' AS dir, "Amount Received" AS amt,
       "From Bank" AS cp_bank, Account AS cp_acc, "Is Laundering" AS lab
FROM trans
UNION ALL
SELECT "Timestamp", CAST("Timestamp" AS DATE),
       "From Bank", Account, "Payment Currency",
       'out', "Amount Paid", "To Bank", Account_1, "Is Laundering"
FROM trans;

CREATE OR REPLACE TABLE ad AS
SELECT bank, acc, cur, d,
  count(DISTINCT CASE WHEN dir='in'  THEN cp_bank||'|'||cp_acc END) AS n_senders,
  count(DISTINCT CASE WHEN dir='out' THEN cp_bank||'|'||cp_acc END) AS n_recipients,
  sum(CASE WHEN dir='in'  THEN amt ELSE 0 END) AS in_sum,
  sum(CASE WHEN dir='out' THEN amt ELSE 0 END) AS out_sum,
  max(lab) AS lab_any
FROM flows
GROUP BY ALL;

-- Нагрузка счёт-дня: сколько рёбер графа проходит через счёт (вход + выход).
-- Валюта у обоих концов — "Payment Currency", как в edges: иначе кросс-валютные
-- транзакции расщепляют счёт-день на два и нагрузка занижается.
CREATE OR REPLACE TABLE vol AS
SELECT bank, acc, cur, d, count(*) AS n_tx FROM (
  SELECT "From Bank" AS bank, Account AS acc, "Payment Currency" AS cur,
         CAST("Timestamp" AS DATE) AS d
  FROM trans WHERE "Timestamp" < TIMESTAMP '2022-09-11'
  UNION ALL
  SELECT "To Bank", Account_1, "Payment Currency", CAST("Timestamp" AS DATE)
  FROM trans WHERE "Timestamp" < TIMESTAMP '2022-09-11') GROUP BY ALL;

SELECT count(*) AS account_days, sum(lab_any) AS positive FROM ad;
