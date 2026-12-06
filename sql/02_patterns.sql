-- 02: разбор файла Patterns и привязка блоков к периодам
-- Формат: блоки BEGIN/END, внутри — строки из 11 полей через запятую.

CREATE OR REPLACE TABLE pat_raw AS
SELECT row_number() OVER () AS rn, line
FROM read_csv('data/raw/HI-Small_Patterns.txt',
  header=false, delim='|', quote='', columns={'line':'VARCHAR'});

CREATE OR REPLACE TABLE pat_tx AS
WITH marked AS (
  SELECT rn, line,
         sum(CASE WHEN line LIKE 'BEGIN LAUNDERING%' THEN 1 ELSE 0 END)
           OVER (ORDER BY rn) AS block_id
  FROM pat_raw),
typed AS (
  SELECT block_id,
         max(regexp_extract(line, 'BEGIN LAUNDERING ATTEMPT - ([A-Z-]+)', 1)) AS typ
  FROM marked GROUP BY block_id)
SELECT m.block_id, t.typ, m.rn, m.line
FROM marked m JOIN typed t USING (block_id)
WHERE m.line IS NOT NULL
  AND m.line NOT LIKE 'BEGIN%' AND m.line NOT LIKE 'END%';

CREATE OR REPLACE TABLE pat_parsed AS
WITH s AS (SELECT block_id, typ, rn, string_split(line, ',') AS f FROM pat_tx)
SELECT block_id, typ, rn,
       strptime(f[1], '%Y/%m/%d %H:%M') AS ts,
       f[2] AS from_bank, f[3] AS from_acc, f[4] AS to_bank, f[5] AS to_acc,
       CAST(f[6] AS DOUBLE) AS amount_received, f[7] AS receiving_currency,
       CAST(f[8] AS DOUBLE) AS amount_paid, f[9] AS payment_currency,
       f[10] AS payment_format, CAST(f[11] AS INTEGER) AS label
FROM s;

-- Периоды: train 01-06.09, val 07-08.09, test 09-10.09, tail с 11.09
CREATE OR REPLACE TABLE blocks AS
WITH b AS (
  SELECT block_id, typ, min(ts) AS first_ts, max(ts) AS last_ts, count(*) AS n_tx
  FROM pat_parsed GROUP BY block_id, typ)
SELECT *,
  CASE WHEN first_ts < TIMESTAMP '2022-09-07' THEN 'train'
       WHEN first_ts < TIMESTAMP '2022-09-09' THEN 'val'
       WHEN first_ts < TIMESTAMP '2022-09-11' THEN 'test'
       ELSE 'tail' END AS split_first,
  CASE WHEN last_ts < TIMESTAMP '2022-09-07' THEN 'train'
       WHEN last_ts < TIMESTAMP '2022-09-09' THEN 'val'
       WHEN last_ts < TIMESTAMP '2022-09-11' THEN 'test'
       ELSE 'tail' END AS split_last
FROM b;

SELECT typ, count(DISTINCT block_id) AS blocks, count(*) AS tx
FROM pat_tx GROUP BY 1 ORDER BY 2 DESC;
