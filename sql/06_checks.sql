-- 06: контрольные проверки. Любая из них, дающая неожиданное число,
-- означает, что ключ соединения или формат идентификатора разошлись.

-- 1) Дубли по ключу. GROUP BY ALL учитывает ТОЛЬКО столбцы из SELECT,
--    поэтому перечисляем их явно: иначе запрос схлопывается в один агрегат.
SELECT count(*) AS dup_groups, coalesce(sum(c), 0) AS rows_in_dup
FROM (
  SELECT "Timestamp", "From Bank", Account, "To Bank", Account_1,
         "Amount Paid", "Payment Currency", "Payment Format", count(*) AS c
  FROM trans GROUP BY ALL HAVING count(*) > 1);

-- 2) Пересечение R1 и R5 (обучение): ожидается 10 пар и 7 попаданий.
--    UNION со столбцом-меткой правила ломает схлопывание и даёт 0 — так делать нельзя.
SELECT count(*) AS pairs, sum(a.lab_any) AS tp
FROM a1f JOIN r5_ad USING (bank, acc, cur, d)
JOIN ad a USING (bank, acc, cur, d)
WHERE a.d < DATE '2022-09-07';

-- 3) Баланс блоков Patterns: BEGIN = END = 370, транзакций 3 209
WITH p AS (
  SELECT line FROM read_csv('data/raw/HI-Small_Patterns.txt',
    header=false, delim='|', quote='', columns={'line':'VARCHAR'}))
SELECT count(*) FILTER (WHERE line LIKE 'BEGIN%') AS begins,
       count(*) FILTER (WHERE line LIKE 'END%') AS ends,
       count(*) FILTER (WHERE line LIKE '2022/%') AS tx_rows
FROM p;

-- 4) Покрытие Patterns: 3 209 строк, все совпадают с trans, 2 554 в основном периоде
SELECT count(*) AS parsed_rows,
       count(*) FILTER (WHERE ts < TIMESTAMP '2022-09-11') AS main_period_rows,
       (SELECT count(*) FROM edge_typ) AS matched_to_edges
FROM pat_parsed;

-- 5) Проверка знаменателя: положительных счёт-дней по периодам
SELECT CASE WHEN d < DATE '2022-09-07' THEN 'train'
            WHEN d < DATE '2022-09-09' THEN 'val'
            WHEN d < DATE '2022-09-11' THEN 'test' ELSE 'tail' END AS period,
       count(*) AS ad_rows, sum(lab_any) AS positive
FROM ad GROUP BY 1 ORDER BY 1;
