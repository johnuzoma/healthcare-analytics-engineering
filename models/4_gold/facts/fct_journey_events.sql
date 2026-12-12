{{ config(
    materialized='incremental',
    incremental_strategy='delete+insert',
    unique_key='patient_id',
    on_schema_change='fail'
) }}

WITH base AS (
    SELECT
        *,
        LAST_VALUE(
            CASE WHEN event_type = 'Inpatient' THEN event_end_date END,
            TRUE -- skip non-inpatient rows
        ) OVER (
            PARTITION BY patient_id ORDER BY event_start_date, event_sort, event_start_time
            ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING -- current row is excluded
        ) AS prev_ip_end_date
    FROM {{ ref('int_journey_events') }}

    {% if is_incremental() %}
    /*When is_incremental() is true, base loads the full history of every patient 
    who has at least one row with loaded_at at or after the latest loaded_at already 
    in the fact table. It's not just the new rows. That's what lets the window functions 
    recalculate correctly. When it's false, base loads every patient.*/

    WHERE patient_id IN (
        /* no need for DISTINCT as it's redundant.
        IN only checks whether a value is in the list, so duplicates 
        make no difference. Spark runs it as a semi join, which stops 
        at the first match anyway.*/
        
        SELECT patient_id
        FROM {{ ref('int_journey_events') }}
        WHERE loaded_at >= (SELECT COALESCE(MAX(loaded_at), TIMESTAMP '1900-01-01') FROM {{ this }})
    )
    {% endif %}
)

SELECT
    *,
    ROW_NUMBER() OVER (
        PARTITION BY jny_id
        ORDER BY event_start_date, event_sort, event_start_time
    ) AS event_seq_no,
    DATEDIFF(
        DAY, 
        LAG(event_start_date) OVER (PARTITION BY jny_id ORDER BY event_start_date, event_sort, event_start_time),
        event_start_date
    ) AS days_since_previous_event,
    CASE
        WHEN event_type <> 'Inpatient' THEN 'NA'
        WHEN prev_ip_end_date IS NULL THEN 'NA'
        WHEN DATEDIFF(DAY, prev_ip_end_date, event_start_date) BETWEEN 0 AND 30 THEN 'Y'
        ELSE 'N'
    END AS is_readmission_within_30d
FROM base