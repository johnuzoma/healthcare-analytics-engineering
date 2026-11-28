-- When a new condition appears in your source data, this fails and tells you to rerun classify.py.

SELECT DISTINCT c.code
FROM {{ source('bronze', 'conditions') }} AS c
LEFT JOIN {{ ref('condition_classification') }} AS s
    ON CAST(c.code AS STRING) = s.condition_code
WHERE s.condition_code IS NULL
    AND LOWER(c.description) NOT LIKE '%acute%'
    AND LOWER(c.description) NOT LIKE '%chronic%'
    AND LOWER(c.description) NOT LIKE '%disorder%'