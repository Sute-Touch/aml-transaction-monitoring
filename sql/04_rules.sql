-- 04: правила R1, R4 и граф для R5
-- Пороги зафиксированы: R1 n_senders_2d >= 5, ratio >= 0.5; R4 n_recip_2d >= 15.

-- R1: транзит. Отток за d и d+1 к притоку дня d, внутри валюты.
CREATE OR REPLACE TABLE r1 AS
SELECT a.bank, a.acc, a.cur, a.d, a.n_senders, a.in_sum, a.out_sum, a.lab_any,
       (a.out_sum + coalesce(b.out_sum, 0)) / nullif(a.in_sum, 0) AS ratio
FROM ad a
LEFT JOIN ad b
  ON b.bank = a.bank AND b.acc = a.acc AND b.cur = a.cur AND b.d = a.d + 1
WHERE a.in_sum > 0;

-- Окно отправителей за два дня
CREATE OR REPLACE TABLE ad2 AS
SELECT r.bank, r.acc, r.cur, r.d,
       count(DISTINCT j.cp_bank || '|' || j.cp_acc) AS n_senders_2d
FROM r1 r
JOIN flows j
  ON j.bank = r.bank AND j.acc = r.acc AND j.cur = r.cur
 AND j.dir = 'in' AND j.d BETWEEN r.d - 1 AND r.d
GROUP BY ALL;

-- R4: много получателей за два дня
CREATE OR REPLACE TABLE r4 AS
SELECT o.bank, o.acc, o.cur, o.d, o.lab_any,
       count(DISTINCT j.cp_bank || '|' || j.cp_acc) AS n_recip_2d
FROM (SELECT bank, acc, cur, d, lab_any FROM ad WHERE out_sum > 0) o
JOIN flows j
  ON j.bank = o.bank AND j.acc = o.acc AND j.cur = o.cur
 AND j.dir = 'out' AND j.d BETWEEN o.d - 1 AND o.d
GROUP BY o.bank, o.acc, o.cur, o.d, o.lab_any;

-- Граф основного периода (хвост исключён)
CREATE OR REPLACE TABLE edges AS
SELECT rowid AS id, "Timestamp" AS ts,
       "From Bank" || '|' || Account AS src,
       "To Bank" || '|' || Account_1 AS dst,
       "Payment Currency" AS cur, "Amount Paid" AS amt,
       "Is Laundering" AS lab
FROM trans
WHERE "Timestamp" < TIMESTAMP '2022-09-11';

-- Хабы: входящая или исходящая степень > 1000
CREATE OR REPLACE TABLE hubs AS
SELECT src AS node FROM edges GROUP BY src HAVING count(*) > 1000
UNION
SELECT dst FROM edges GROUP BY dst HAVING count(*) > 1000;

CREATE OR REPLACE TABLE edges_f AS
SELECT * FROM edges
WHERE src NOT IN (SELECT node FROM hubs)
  AND dst NOT IN (SELECT node FROM hubs);

-- R5: замкнутые трёхреберные цепочки, якорь — первое ребро
CREATE OR REPLACE TABLE cyc3 AS
SELECT e1.id AS id1, e2.id AS id2, e3.id AS id3,
       CAST(e1.ts AS DATE) AS d1, e1.cur
FROM edges_f e1
JOIN edges_f e2
  ON e2.src = e1.dst AND e2.cur = e1.cur
 AND (e2.ts, e2.id) > (e1.ts, e1.id)
 AND e2.ts < e1.ts + INTERVAL 2 DAY
JOIN edges_f e3
  ON e3.src = e2.dst AND e3.dst = e1.src AND e3.cur = e1.cur
 AND (e3.ts, e3.id) > (e2.ts, e2.id)
 AND e3.ts < e1.ts + INTERVAL 2 DAY
WHERE e1.src <> e1.dst
  AND e2.dst <> e1.src
  AND e2.dst <> e1.dst;

-- Алерты R5 в единице счёт-день-валюта
CREATE OR REPLACE TABLE r5_ad AS
WITH ce AS (
  SELECT id1 AS eid FROM cyc3 UNION SELECT id2 FROM cyc3 UNION SELECT id3 FROM cyc3),
u AS (
  SELECT e.ts, e.cur, split_part(e.src,'|',1) AS bank, split_part(e.src,'|',2) AS acc
  FROM edges e JOIN ce ON ce.eid = e.id
  UNION
  SELECT e.ts, e.cur, split_part(e.dst,'|',1), split_part(e.dst,'|',2)
  FROM edges e JOIN ce ON ce.eid = e.id)
SELECT DISTINCT CAST(ts AS DATE) AS d, cur, bank, acc FROM u;

-- Привязка рёбер к блокам Patterns (8 полей: без неё есть неоднозначные совпадения)
CREATE OR REPLACE TABLE edge_typ AS
SELECT e.id, p.block_id, p.typ
FROM edges e
JOIN pat_parsed p
  ON e.ts = p.ts
 AND e.src = p.from_bank || '|' || p.from_acc
 AND e.dst = p.to_bank || '|' || p.to_acc
 AND e.amt = p.amount_paid
 AND e.cur = p.payment_currency;

SELECT (SELECT count(*) FROM cyc3) AS cycles,
       (SELECT count(*) FROM r1) AS r1_rows,
       (SELECT count(*) FROM r4) AS r4_rows,
       (SELECT count(*) FROM hubs) AS hubs;
