WITH agg AS (
    SELECT
        jny_id,
        jny_seq_no,
        patient_id,
        MIN(event_start_date) FILTER (WHERE is_encounter = 1) AS first_enc_date,
        MIN_BY(event_type, STRUCT(event_start_date, event_start_time, enc_id))
            FILTER (WHERE is_encounter = 1) AS first_enc_class,
        MAX(event_end_date) FILTER (WHERE is_encounter = 1) AS jny_end_date,
        COUNT_IF(is_encounter = 1) AS total_encounters,
        COUNT_IF(event_type = 'Inpatient') AS total_ip_admissions,
        COUNT_IF(event_type = 'Wellness') AS total_wellness,
        COUNT_IF(event_type = 'Procedure') AS total_procedures,
        MIN(event_start_date) FILTER (WHERE event_type IN ('Procedure', 'Medication')) AS first_treatment_date,
        ARRAY_JOIN(
            TRANSFORM(
                ARRAY_SORT(
                    COLLECT_LIST(STRUCT(event_start_date, event_start_time, event_sort, enc_id, event_type))
                        FILTER (WHERE is_encounter = 1)
                ),
                x -> x.event_type
            ),
            ' > '
        ) AS encounter_path
    FROM {{ ref('int_journey_events') }}
    GROUP BY jny_id, jny_seq_no, patient_id
),

flagged AS (
    SELECT
        *,
        COALESCE(first_treatment_date < first_enc_date, FALSE) AS treatment_before_first_enc
    FROM agg
)

SELECT
    jny_id,
    jny_seq_no,
    patient_id,
    CASE
        WHEN treatment_before_first_enc THEN NULL -- encounter row missing due to poor data quality typical in healthcare
        ELSE first_enc_date
    END AS jny_start_date,
    jny_end_date,
    total_encounters,
    total_ip_admissions,
    total_wellness,
    total_procedures,
    first_treatment_date,
    CASE
        WHEN treatment_before_first_enc THEN 'Not Given' -- encounter row missing due to poor data quality typical in healthcare
        ELSE first_enc_class
    END AS entry_point,
    CASE
        WHEN treatment_before_first_enc THEN CONCAT('Not Given > ', encounter_path)
        ELSE encounter_path
    END AS path_signature
FROM flagged