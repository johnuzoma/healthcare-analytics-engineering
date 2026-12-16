-- It fails if the encounter half of the events model ever stops matching the encounter model.

SELECT 1
FROM (
    SELECT
        (SELECT COUNT(*) FROM {{ ref('int_journey_events') }} WHERE is_encounter = 1) AS event_rows,
        (SELECT COUNT(*) FROM {{ ref('s_encounter_journeys') }}) AS encounter_rows
)
WHERE event_rows <> encounter_rows