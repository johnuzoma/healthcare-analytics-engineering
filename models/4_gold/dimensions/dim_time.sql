WITH slots AS (
    SELECT EXPLODE(SEQUENCE(0, 47)) AS time_key
)

SELECT
    time_key,                                                          -- 0 to 47
    CONCAT(LPAD(CAST(FLOOR(time_key / 2) AS STRING), 2, '0'), ':',
           CASE WHEN time_key % 2 = 0 THEN '00' ELSE '30' END) AS time_slot,   -- '08:30'
    CAST(FLOOR(time_key / 2) AS INT) AS hour,
    CASE WHEN time_key < 24 THEN 'AM' ELSE 'PM' END AS am_pm,
    CASE
        WHEN time_key < 12 THEN 'Night'        -- 00:00 to 05:59
        WHEN time_key < 24 THEN 'Morning'      -- 06:00 to 11:59
        WHEN time_key < 36 THEN 'Afternoon'    -- 12:00 to 17:59
        ELSE 'Evening'
    END AS day_part,
    CASE WHEN time_key BETWEEN 16 AND 35 THEN 1 ELSE 0 END AS is_business_hours   -- 08:00 to 17:59
FROM slots