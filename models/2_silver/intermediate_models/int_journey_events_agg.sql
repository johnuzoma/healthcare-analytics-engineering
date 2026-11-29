SELECT
    jny_id,
    COUNT_IF(event_type = 'Procedure') AS total_procedures,
    MIN(CASE WHEN event_type IN ('Procedure', 'Medication') THEN event_start_date END) AS first_treatment_date
FROM {{ ref('int_journey_events') }}
WHERE is_encounter = 0
GROUP BY jny_id