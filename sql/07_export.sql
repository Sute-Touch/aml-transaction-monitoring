-- 07: выгрузка данных для книги aml-cases.xlsx
-- Запускать из корня проекта: папка exports/ должна существовать.
-- Затем: multitool-node aml-cases.build.cjs

COPY (
WITH h AS (SELECT split_part(node,'|',2) AS acc FROM hubs),
t AS (SELECT tr.Account, tr."To Bank"||'|'||tr.Account_1 AS cp, tr."Payment Currency" AS cur,
             tr."Amount Paid" AS amt, tr."Is Laundering" AS lab, CAST(tr."Timestamp" AS DATE) AS d
      FROM trans tr JOIN h ON h.acc = tr.Account WHERE tr."From Bank" = '070'),
daily AS (SELECT Account, d, count(*) AS tx, count(DISTINCT cp) AS recips FROM t GROUP BY 1,2),
agg AS (SELECT Account, count(DISTINCT d) AS days, min(d) AS first_day, max(d) AS last_day,
               count(*) AS tx_out, count(DISTINCT cp) AS recips, sum(lab) AS lab_n FROM t GROUP BY 1),
r4d AS (SELECT acc, count(DISTINCT d) AS r4_days, sum(lab_any) AS r4_tp
        FROM r4 WHERE bank='070' AND n_recip_2d >= 15 GROUP BY 1),
cur AS (SELECT Account, max(cur) AS cur, sum(s) AS total FROM
        (SELECT Account, cur, sum(amt) AS s FROM t GROUP BY 1,2) GROUP BY 1)
SELECT a.Account, a.days, a.first_day, a.last_day, a.tx_out, a.recips,
       (SELECT max(recips) FROM daily WHERE daily.Account=a.Account) AS max_recips,
       c.cur, c.total, a.lab_n, round(100.0*a.lab_n/a.tx_out,2) AS lab_pct,
       r.r4_days, r.r4_tp
FROM agg a JOIN cur c USING (Account) JOIN r4d r ON r.acc = a.Account
ORDER BY a.tx_out DESC
) TO 'exports/hub.csv' (HEADER, DELIMITER ',');

COPY (
WITH e AS (
  SELECT 1 AS step, a.* FROM edges a WHERE a.id=318128
  UNION ALL SELECT 2, b.* FROM edges b WHERE b.id=545062
  UNION ALL SELECT 3, c.* FROM edges c WHERE c.id=1984626)
SELECT step, e.ts, split_part(e.src,'|',1) AS from_bank, split_part(e.src,'|',2) AS from_acc,
       split_part(e.dst,'|',1) AS to_bank, split_part(e.dst,'|',2) AS to_acc,
       e.cur, e.amt, t.block_id, t.typ,
       (COALESCE(a1.n_senders_2d,0) >= 5 AND COALESCE(r1.ratio,0) >= 0.5) AS r1_from,
       (COALESCE(a2.n_senders_2d,0) >= 5 AND COALESCE(r2.ratio,0) >= 0.5) AS r1_to,
       (COALESCE(f1.n_recip_2d,0) >= 15) AS r4_from,
       (COALESCE(f2.n_recip_2d,0) >= 15) AS r4_to,
       e.lab
FROM e
LEFT JOIN edge_typ t ON t.id = e.id
LEFT JOIN ad2 a1 ON a1.bank=split_part(e.src,'|',1) AND a1.acc=split_part(e.src,'|',2) AND a1.cur=e.cur AND a1.d=CAST(e.ts AS DATE)
LEFT JOIN r1 r1 ON r1.bank=split_part(e.src,'|',1) AND r1.acc=split_part(e.src,'|',2) AND r1.cur=e.cur AND r1.d=CAST(e.ts AS DATE)
LEFT JOIN ad2 a2 ON a2.bank=split_part(e.dst,'|',1) AND a2.acc=split_part(e.dst,'|',2) AND a2.cur=e.cur AND a2.d=CAST(e.ts AS DATE)
LEFT JOIN r1 r2 ON r2.bank=split_part(e.dst,'|',1) AND r2.acc=split_part(e.dst,'|',2) AND r2.cur=e.cur AND r2.d=CAST(e.ts AS DATE)
LEFT JOIN r4 f1 ON f1.bank=split_part(e.src,'|',1) AND f1.acc=split_part(e.src,'|',2) AND f1.cur=e.cur AND f1.d=CAST(e.ts AS DATE)
LEFT JOIN r4 f2 ON f2.bank=split_part(e.dst,'|',1) AND f2.acc=split_part(e.dst,'|',2) AND f2.cur=e.cur AND f2.d=CAST(e.ts AS DATE)
ORDER BY step
) TO 'exports/chain.csv' (HEADER, DELIMITER ',');

COPY (
SELECT 1 AS step, a.ts, split_part(a.src,'|',1) AS from_bank, split_part(a.src,'|',2) AS from_acc,
       split_part(a.dst,'|',1) AS to_bank, split_part(a.dst,'|',2) AS to_acc, a.cur, a.amt, a.lab
FROM edges a WHERE a.id=502862
UNION ALL
SELECT 2, b.ts, split_part(b.src,'|',1), split_part(b.src,'|',2), split_part(b.dst,'|',1), split_part(b.dst,'|',2), b.cur, b.amt, b.lab FROM edges b WHERE b.id=904967
UNION ALL
SELECT 3, c.ts, split_part(c.src,'|',1), split_part(c.src,'|',2), split_part(c.dst,'|',1), split_part(c.dst,'|',2), c.cur, c.amt, c.lab FROM edges c WHERE c.id=1708397
ORDER BY step
) TO 'exports/clean.csv' (HEADER, DELIMITER ',');

COPY (
SELECT block_id, typ, ts, from_bank, from_acc, to_bank, to_acc,
       amount_paid, payment_currency, payment_format, label
FROM pat_parsed WHERE block_id IN (3,17,100)
ORDER BY block_id, ts, rn
) TO 'exports/context.csv' (HEADER, DELIMITER ',');
