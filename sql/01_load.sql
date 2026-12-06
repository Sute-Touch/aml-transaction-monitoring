-- 01: загрузка исходного CSV в DuckDB
-- Запуск из корня проекта: duckdb data\raw\hi_small.duckdb < sql\01_load.sql
-- Исходники: data/raw/HI-Small_Trans.csv и data/raw/HI-Small_Patterns.txt
-- Файл базы в репозиторий не входит.

CREATE OR REPLACE TABLE trans AS
SELECT * FROM read_csv('data/raw/HI-Small_Trans.csv');

-- Контроль загрузки
DESCRIBE trans;
SELECT count(*) AS rows FROM trans;
SELECT "Is Laundering", count(*) AS n,
       round(100.0 * count(*) / (SELECT count(*) FROM trans), 4) AS pct
FROM trans GROUP BY 1 ORDER BY 1;
SELECT min("Timestamp") AS t_min, max("Timestamp") AS t_max FROM trans;
