SELECT
    je.jny_id,
    je.jny_seq_no,
    je.patient_id,
    je.jny_start_date,
    je.jny_end_date,
    DATEDIFF(DAY, je.jny_start_date, je.jny_end_date) AS duration_days,
    je.entry_point,
    je.path_signature,
    jc.primary_diagnosis,
    {{ get_journey_type('jc.condition_course', 'je.total_wellness', 'je.total_encounters', 'je.total_ip_admissions', 'ev.total_procedures') }} AS jny_type,
    {{ get_journey_status('jc.primary_condition_code', 'jc.cond_end_date') }} AS jny_status,
    CASE
        WHEN p.death_date BETWEEN je.jny_start_date AND DATEADD(je.jny_end_date, 30) THEN 'Deceased'
        WHEN jc.cond_end_date IS NOT NULL THEN 'Resolved'
        WHEN jc.primary_condition_code IS NOT NULL THEN 'Ongoing'
        ELSE 'Not applicable'
    END AS outcome_status,
    CASE
        WHEN jc.primary_condition_code IS NOT NULL THEN
            ROW_NUMBER() OVER (
                PARTITION BY je.patient_id, jc.primary_condition_code
                ORDER BY je.jny_start_date
            )
    END AS episode_number,
    CASE
        WHEN jc.primary_condition_code IS NOT NULL THEN
            DATEDIFF(
                DAY,
                LAG(je.jny_start_date) OVER (
                    PARTITION BY je.patient_id, jc.primary_condition_code
                    ORDER BY je.jny_start_date
                ),
                je.jny_start_date
            )
    END AS days_since_last_episode,
    CASE
        WHEN jc.primary_condition_code IS NOT NULL
            AND ev.first_treatment_date IS NOT NULL
        THEN DATEDIFF(DAY, je.jny_start_date, ev.first_treatment_date)
    END AS days_to_first_treatment
FROM {{ ref('int_journey_encounters_agg') }} AS je
LEFT JOIN {{ ref('int_journey_events_agg') }} AS ev
    ON je.jny_id = ev.jny_id
LEFT JOIN {{ ref('int_journey_conditions') }} AS jc
    ON je.jny_id = jc.jny_id
LEFT JOIN {{ ref('s_patients') }} AS p
    ON je.patient_id = p.id