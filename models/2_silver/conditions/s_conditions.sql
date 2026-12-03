WITH base AS (
    SELECT
        start AS cond_start_date,
        stop AS cond_end_date,
        patient AS patient_id,
        encounter AS enc_id,
        CAST(code AS STRING) AS condition_code,
        description AS condition_name,
        CASE
            WHEN LOWER(description) LIKE '%acute%'
                OR LOWER(description) LIKE '%chronic%'
                OR LOWER(description) LIKE '%disorder%'
                THEN 'Clinical'
            ELSE {{ capitalize_value('cc.condition_category') }}
        END AS condition_category,
        loaded_at
    FROM {{ source('bronze', 'conditions') }} c
    LEFT JOIN {{ ref('condition_classification') }} cc
        ON CAST(c.code AS STRING) = cc.condition_code
)

SELECT
    *,
    CASE
        WHEN condition_category = 'Physiological' THEN 'Time-limited'
        WHEN condition_category = 'Clinical' AND cond_end_date IS NULL THEN 'Chronic'
        WHEN condition_category = 'Clinical' AND cond_end_date IS NOT NULL THEN 'Acute'
    END AS condition_course
FROM base