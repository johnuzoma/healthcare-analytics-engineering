{{ config(materialized='ephemeral') }}

SELECT MAX(enc_start_date) AS as_of_date FROM {{ ref('s_encounter_journeys') }}