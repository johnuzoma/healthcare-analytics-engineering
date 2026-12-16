SELECT
    date AS imm_date_time,
    CAST(date AS DATE) AS imm_date,
    DATE_FORMAT(date, 'HH:mm:ss') AS imm_time,
    patient AS patient_id,
    encounter AS enc_id,
    CAST(code AS STRING) AS code,
    description AS imm_description,
    base_cost AS imm_base_cost,
    loaded_at
FROM {{ source('bronze', 'immunizations') }}