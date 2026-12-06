-- 05: оценка правил по периодам и стратифицированный MH RR

CREATE OR REPLACE TABLE a1f AS
SELECT DISTINCT r.bank, r.acc, r.cur, r.d
FROM r1 r JOIN ad2 a USING (bank, acc, cur, d)
WHERE a.n_senders_2d >= 5 AND r.ratio >= 0.5;

CREATE OR REPLACE TABLE a4f AS
SELECT DISTINCT bank, acc, cur, d FROM r4 WHERE n_recip_2d >= 15;

CREATE OR REPLACE TABLE flags AS
SELECT 'R1' AS rule, bank, acc, cur, d FROM a1f
UNION ALL SELECT 'R4', bank, acc, cur, d FROM a4f
UNION ALL SELECT 'R5', bank, acc, cur, d FROM r5_ad;

-- Страты по нагрузке счёт-дня, вне хаба
CREATE OR REPLACE TABLE base AS
SELECT a.bank, a.acc, a.cur, a.d, a.lab_any AS y,
       CAST(floor(log2(v.n_tx)) AS INT) AS b,
       CASE WHEN a.d < DATE '2022-09-07' THEN 'train'
            WHEN a.d < DATE '2022-09-09' THEN 'val' ELSE 'test' END AS period
FROM ad a JOIN vol v ON v.bank=a.bank AND v.acc=a.acc AND v.cur=a.cur AND v.d=a.d
WHERE a.d BETWEEN DATE '2022-09-01' AND DATE '2022-09-10' AND a.bank <> '070';

-- Сводка по правилам и объединению (все положительные счёт-дни)
WITH u AS (
  SELECT bank, acc, cur, d FROM a1f
  UNION
  SELECT bank, acc, cur, d FROM r5_ad)
SELECT CASE WHEN a.d < DATE '2022-09-07' THEN 'train'
            WHEN a.d < DATE '2022-09-09' THEN 'val' ELSE 'test' END AS period,
       count(*) AS r1_r5_alerts, sum(a.lab_any) AS r1_r5_tp,
       round(100.0*sum(a.lab_any)/count(*),2) AS precision
FROM u JOIN ad a USING (bank, acc, cur, d)
WHERE a.bank <> '070' AND a.d BETWEEN DATE '2022-09-01' AND DATE '2022-09-10'
GROUP BY 1 ORDER BY 1;

-- MH RR по каждому правилу и периоду
WITH s AS (
  SELECT b.period, rl.rule, b.b,
    sum(CASE WHEN f.acc IS NOT NULL AND b.y=1 THEN 1 ELSE 0 END)::DOUBLE AS a,
    sum(CASE WHEN f.acc IS NOT NULL AND b.y=0 THEN 1 ELSE 0 END)::DOUBLE AS bb,
    sum(CASE WHEN f.acc IS NULL AND b.y=1 THEN 1 ELSE 0 END)::DOUBLE AS c,
    sum(CASE WHEN f.acc IS NULL AND b.y=0 THEN 1 ELSE 0 END)::DOUBLE AS dd
  FROM base b CROSS JOIN (VALUES ('R1'),('R4'),('R5')) AS rl(rule)
  LEFT JOIN flags f ON f.rule=rl.rule AND f.bank=b.bank AND f.acc=b.acc
                   AND f.cur=b.cur AND f.d=b.d
  GROUP BY 1,2,3),
m AS (SELECT *, a+bb AS n1, c+dd AS n0, a+c AS m1, a+bb+c+dd AS N FROM s),
p AS (SELECT period, rule,
        sum(a*n0/N) AS R, sum(c*n1/N) AS S,
        sum((n1*n0*m1 - a*c*N)/(N*N)) AS V,
        sum(a) AS A, sum(bb) AS B
      FROM m GROUP BY 1,2)
SELECT period, rule, A::BIGINT AS alert_pos, (A+B)::BIGINT AS alert_n,
       round(R/S,2) AS mh_rr,
       round(exp(ln(R/S) - 1.96*sqrt(V/(R*S))),2) AS ci_low,
       round(exp(ln(R/S) + 1.96*sqrt(V/(R*S))),2) AS ci_high
FROM p ORDER BY 1,2;
